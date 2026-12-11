# Security Review Report

**File/Component:** Entire repository (Swift macOS screensaver + shell/Python scripts + static docs)
**Reviewed:** 2026-12-11
**Reviewer:** security-reviewer agent

## Summary

- **Critical Issues:** 0
- **High Issues:** 0
- **Medium Issues:** 1 (dev tooling only)
- **Low Issues:** 2 (functional hygiene)
- **Risk Level:** LOW

---

## Critical Issues (Fix Immediately)

### None

The codebase contains no CRITICAL severity vulnerabilities. No hardcoded secrets, no SQL injection, no command execution surfaces.

---

## High Issues (Fix Soon)

### None

No HIGH severity vulnerabilities found in production code.

---

## Medium Issues

### 1. npm Audit: 3 Critical Vulnerabilities in Dev Tooling

**Severity:** MEDIUM (npm-classified as CRITICAL, but scoped to dev tooling only)

**Location:** `.opencode/plugins/node_modules/cross-spawn@7.0.6`

**Advisory:** [GHSA-w3gc-668g-rf8f](https://github.com/advisories/GHSA-w3gc-668g-rf8f) — Command injection on Windows when the command is not a plain program name or path

**Affected Package:** `cross-spawn` 7.0.6 (transitively through `@opencode-ai/sdk` → `@opencode-ai/plugin` dev dependency)

**Context:** This vulnerability exists only in the OpenCode plugin development tooling (`/.opencode/`), which is:
- Not included in the shipped macOS screensaver product
- Used only during ECC agent development and hook workflows
- Executed on the reviewer's workstation, not end-user systems
- On macOS/Linux, `cross-spawn` is not affected (Windows-only vulnerability via `shell: true` concatenation)

**Remediation:**

```bash
# From the .opencode directory
cd /home/user/repos/quantum-terminal-live/.opencode
npm audit fix --force
```

or update `@opencode-ai/plugin` (may be breaking change per audit output). The `.opencode` plugin's own `spawnCommand` function in `ecc-runtime-support.ts` uses a carefully allowlisted pattern and is NOT vulnerable to this issue.

---

## Low Issues

### 1. `install.sh` — `$(USER)` Command Substitution Bug

**Severity:** LOW (functional, not security)

**Location:** `scripts/install.sh` line ~216

**Issue:** The Homebrew LaunchAgent plist uses `$(USER)` inside an XML heredoc:
```bash
<key>UserName</key><string>$(USER)</string>
```

`$(USER)` attempts to execute a command named `USER`, which does not exist. The command substitution fails, resulting in an empty string for the UserName field in the LaunchAgent plist. This means the plist records `<key>UserName</key><string></string>`.

**Impact:** The LaunchAgent may not properly track the user session, but no privilege escalation or code execution risk. The app still installs and runs correctly.

**Remediation:** Replace `$(USER)` with `$USER` (shell variable) or `$(whoami)`:

```bash
<key>UserName</key><string>$USER</string>
```

or

```bash
<key>UserName</key><string>$(whoami)</string>
```

### 2. `__pycache__` Files On Disk (Untracked, `.gitignore`d)

**Severity:** LOW (hygiene)

**Location:** Various `__pycache__/`.pyc files scattered across the repo

**Issue:** Some `__pycache__` directories with compiled `.pyc` files exist on disk but are listed in `.gitignore` and are NOT tracked in git. Earlier file listings showed these as artifacts from local Python script execution.

**Impact:** None — they are git-ignored and pose no runtime risk. They are local development artifacts.

**Remediation:** Already git-ignored. Clean up with `find . -type d -name __pycache__ -exec rm -rf {} +` if desired.

---

## Security Checklist

| ✅ | Check |
|----|-------|
| No hardcoded secrets (API keys, passwords, tokens, private keys) | Confirmed — no secrets found in any source, config, or script files |
| All user inputs validated at boundaries | N/A — macOS native app; no network request parsing or user content rendering |
| SQL injection prevention — parameterized queries | N/A — project has no database layer, no SQL queries, no ORM |
| XSS prevention — HTML sanitization, CSP headers | N/A — static docs HTML has zero inline scripts; no user content rendering. CSP not applicable for GitHub Pages static hosting |
| CSRF protection tokens on state-changing operations | N/A — no web forms or state-changing HTTP endpoints |
| Authentication/authorization — proper auth checks on all endpoints | N/A — macOS native app with `LSUIElement` (dockless) bundle; no network auth |
| Rate limiting on all public endpoints | N/A — not a web API; no public HTTP endpoints |
| Error handling — no sensitive data leakage in error messages | Confirmed — release builds have no `NSLog` of sensitive data; debug NSLog behind `#if DEBUG` |
| Dependency vulnerabilities — known vulnerable packages | Production Swift deps: none (no Package.swift). Dev `.opencode` deps: 3 medium-severity cross-spawn findings (Windows-only) |
| Insecure configurations — debug modes, default credentials | Confirmed — no debug mode configs shipped; `set -euo pipefail` in all shell scripts; no default credentials |

---

## OWASP Top 10 Applicability Assessment

This project is a **macOS native screensaver**, not a web application. The OWASP Top 10 categories most relevant are annotated below:

| OWASP Category | Applicability | Status |
|---|---|---|
| **A01: Injection** | LOW | No SQL/NoSQL/command injection surfaces; project renders CoreGraphics, no query languages |
| **A02: Broken Authentication** | N/A | macOS native app; no authentication system |
| **A03: Sensitive Data Exposure** | LOW | No network transit (zero network calls per project claim); data stored locally in `~/Applications`, `~/Movies/Quantum Terminal/` |
| **A04: XML External Entities (XXE)** | N/A | No XML parsing in the project |
| **A05: Broken Access Control** | N/A | No per-endpoint authorization; single-user macOS app |
| **A06: Security Misconfiguration** | LOW | No debug modes in release; shell scripts use `set -euo pipefail`; Info.plist has no dangerous keys |
| **A07: Cross-Site Scripting (XSS)** | N/A | No HTML rendering of user input; static docs have zero `<script>` tags |
| **A08: Insecure Deserialization** | N/A | No deserialization of untrusted data |
| **A09: Using Components with Known Vulnerabilities** | MEDIUM | `.opencode` dev dependencies have npm audit findings (Windows-only) |
| **A10: Insufficient Logging & Monitoring** | LOW | Debug logging behind `#if DEBUG`; console output is informational only |

---

## Dependency Scan

```
Production (Swift):
- Package.swift: Not present → no third-party Swift dependencies → no CVE surface
- Only Apple frameworks: AppKit, QuartzCore, ImageIO, IOKit, CoreGraphics, Foundation

Dev / Tooling (.opencode):
- npm audit --audit-level=high: 3 vulnerabilities (all cross-spawn, Windows-only)
  - GHSA-w3gc-668g-rf8f: Command injection on Windows
  - Package chain: cross-spawn → @opencode-ai/sdk → @opencode-ai/plugin
  - NOT present in shipped product; only in development plugin environment
```

## Recommendations

1. **Fix `install.sh`** — Replace `$(USER)` with `$USER` on the LaunchAgent plist line (1-minute fix, prevents potential session-tracking issues)
2. **Clean `__pycache__`** — Remove untracked pycache artifacts if desired (hygiene)
3. **Monitor `.opencode` dependency vulnerabilities** — The 3 cross-spawn findings are Windows-only and affect dev tooling only. When updating the ECC plugin, re-run `npm audit` and update pinned dependencies
4. **Consider adding a CI security scan** — Though this project doesn't have a web surface, a `npm audit` step in the CI workflow would catch future dev-dependency vulnerabilities
5. **Verify notarization credentials rotation** — The `scripts/notarize.sh` uses Apple Developer env vars (`APPLE_ID`, `APPLE_APP_PASSWORD`, `APPLE_TEAM_ID`). If any of these are ever committed to the repo, rotate them immediately via the Apple Developer portal
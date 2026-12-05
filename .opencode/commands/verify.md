---
description: Run verification loop to validate Swift/macOS implementation
agent: build
---

# Verify Command

Run verification loop to validate the Swift/macOS implementation: $ARGUMENTS

## Your Task

Execute comprehensive verification for the Quantum Terminal Live Swift project:

1. **Validate Repository**: `make validate` — checks all required files, shell/Python syntax, plist integrity, asset dimensions, and more
2. **Build**: `make build` — build the project
3. **Unit Tests**: `make test` — run QuantumScene unit tests
4. **Golden Tests**: `make golden` — regression smoke test comparing rendered frames against golden references
5. **Documentation Check**: Verify README.md and CHANGELOG.md are current
6. **Swift Code Quality**: Manual review of code conventions, optional handling, and error patterns

## Verification Checklist

### Repository Health
- [ ] All required files present (README, CHANGELOG, LICENSE, scripts, sources, assets)
- [ ] No legacy/junk files present
- [ ] Shell scripts have valid syntax (`bash -n`)
- [ ] Python scripts have valid syntax
- [ ] Info.plist is valid XML
- [ ] No hardcoded absolute user paths (`/Users/`)
- [ ] No files exceeding 100 MiB
- [ ] README links are valid
- [ ] Asset dimensions correct (8K PNG: 7680x4800, App icon: 1024x1024)
- [ ] Scripts have executable bits

### Code Quality
- [ ] No force unwraps (`!`) in production code
- [ ] Proper error handling with `guard` or `if let`
- [ ] Functions appropriately split (concern separation)
- [ ] Swift conventions followed (camelCase, clear naming)
- [ ] Proper use of optionals
- [ ] No hardcoded secrets or API keys

### Tests
- [ ] `make test` — all unit tests passing
  - rand() determinism and range
  - chrono() UTC/wall-clock determinism
  - chrono() edge cases across loop boundaries
  - overlayScale() bounds
  - textWidth() behavior
  - normalizedTime() wrapping
  - wrapDrift() periodicity
  - swayDrift() seam continuity
  - chrono() normalization
  - render() smoke test
  - render() with base image
  - chrono() large time values
  - chrono() nanosecond precision
  - render() at alert time point
  - negative time values
  - chrono() negative times
  - overlay phases determinism
  - render() at various time points
  - alert cycle timing
  - alert vs idle visual difference
  - alert window periodicity
  - time normalization edge cases
  - energy rings test
  - core pulse rings test
  - alert boundary times
  - threat badge test
  - wall tracers test
  - lens flare test
  - base camera bounds and periodicity
  - alert envelope schedule
  - dash phase seam
- [ ] `make golden` — golden tests pass (idle scene t=8.0, alert window t=15.4)

### Security
- [ ] No hardcoded secrets or credentials
- [ ] Input validation present where user-facing
- [ ] No network calls in the wallpaper code (local-only)

### Build & Distribution
- [ ] `make build` succeeds without errors
- [ ] `make dmg` succeeds (or at least starts)
- [ ] Benchmark runs (`make bench` if available)
- [ ] No compiler warnings (or acceptable ones)

## Verification Report

### Summary
- Status: PASS: PASS / FAIL: FAIL
- Score: X/Y checks passed

### Details
| Check | Status | Notes |
|-------|--------|-------|
| Validate | PASS:/FAIL: | [details] |
| Build | PASS:/FAIL: | [details] |
| Unit Tests | PASS:/FAIL: | [details] |
| Golden Tests | PASS:/FAIL: | [details] |
| Documentation | PASS:/FAIL: | [details] |
| Security | PASS:/FAIL: | [details] |
| Build/Distribution | PASS:/FAIL: | [details] |

### Test Results Summary
```
[Output from make test and make golden]
```

### Action Items
[If FAIL, list what needs to be fixed]

**NOTE**: Verification loop should be run before every commit and PR. This ensures the deterministic renderers stay stable and the repository remains in a clean, documented state.
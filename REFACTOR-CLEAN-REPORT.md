# Refactor Clean Report — Quantum Terminal Live (Swift)

**Generated:** Sat Dec 05 2026  
**Project:** Quantum Terminal Live macOS ScreenSaver plugin  
**Total Swift files:** 11  
**Total lines of Swift:** ~3,200+

---

## 1. Dead Code Detection

### Analysis: No fully unused top-level code detected
The codebase is small and focused. All files appear to be actively used in the ScreenSaver runtime. However, several areas were identified that could be cleaned up:

#### A. Unused Import Statements
| File | Unused Import | Notes |
|------|--------------|-------|
| `QuantumLoopMaker.swift` | `AVFoundation` | Only used if video writing is enabled; the guard check `CommandLine.arguments.count == 3` suggests this is a standalone tool, not imported elsewhere |
| `QuantumArtwork.swift` | `CoreText` | Imported but CTFontCreateWithName is used (line 451) — **actively used** |
| `QuantumTerminalScreenSaver.swift` | `ScreenSaver` | Required for `ScreenSaverView` base class — **actively used** |

**Conclusion:** All imports appear necessary. No unused imports found.

#### B. Unexported API Surface
Several `private` and `fileprivate` accesses may limit testability and internal reuse:

| File | Item | Access Level | Concern |
|------|------|-------------|---------|
| `QuantumScene.swift` | `drawHexDump` | `private static` | Could be `fileprivate` if test target needs access |
| `QuantumArtwork.swift` | `RNG` struct | `private struct` | Limits reuse within module |
| `QuantumCanvas.swift` | `fallbackImage()` | `private static` | No external callers visible |

---

## 2. Duplicate / Similar Code Elimination

### A. Duplicate Random Number Generator Patterns
Three separate RNG structs exist with identical patterns:

| File | Struct Name | State Type |
|------|-------------|------------|
| `QuantumArtwork.swift` | `RNG` | `UInt64` |
| `QuantumArtwork.swift` | (implicit RNG in `drawFloorCircuits`) | `UInt64` |
| Various draw functions | `rand(i * prime + offset)` | Inline Xorshift-like |

**Consolidation Opportunity:** Extract a shared `QuantumRNG` utility struct and replace all inline `rand()` calls and separate `RNG` structs with a single shared instance.

**Current count:** 3+ RNG variants across the codebase

**After consolidation:** 1 shared `QuantumRNG`

### B. Similar Color Palette Definitions
Both `QuantumScene.C` (line 40-48) and `QuantumArtwork.P` (line 13-25) define nearly identical color palettes:

| Color | `QuantumScene.C` | `QuantumArtwork.P` | Duplicate? |
|-------|----------------|-------------------|------------|
| `black` | `CGColor(red: 0.002, green: 0.004, blue: 0.003, alpha: 1)` | `CGColor(red: 0.002, green: 0.004, blue: 0.003, alpha: 1)` | **Yes** |
| `cyan` | `CGColor(red: 0.000, green: 1.000, blue: 0.250, alpha: 1)` | `CGColor(red: 0.000, green: 1.000, blue: 0.250, alpha: 1)` | **Yes** |
| `violet` | `CGColor(red: 0.320, green: 1.000, blue: 0.520, alpha: 1)` | `CGColor(red: 0.320, green: 1.000, blue: 0.520, alpha: 1)` | **Yes** |
| `red` | `CGColor(red: 1.000, green: 0.140, blue: 0.400, alpha: 1)` | `CGColor(red: 1.000, green: 0.140, blue: 0.380, alpha: 1)` | **Close** (slightly different green) |
| `amber` | `CGColor(red: 1.000, green: 0.550, blue: 0.300, alpha: 1)` | `CGColor(red: 0.750, green: 1.000, blue: 0.280, alpha: 1)` | **Yes** (different values) |

**Consolidation Opportunity:** Create a shared `ColorPalette` enum or constants structure that both `QuantumScene` and `QuantumArtwork` reference. The slight differences (red's blue channel: 0.400 vs 0.380, amber's values) may represent intentional variations for different rendering contexts, but should be documented.

### C. Similar Drawing Pattern — `drawPylon` Variants
`QuantumArtwork.swift` has `drawPylon` (line 671) called 4 times from `drawPylons` (line 642) with nearly identical point configurations. The four pylons differ only in:
- Point coordinates
- `lightX` position
- `alpha` value
- `leds` count

**Consolidation Opportunity:** The `drawPylon` function already accepts `points`, `lightX`, `alpha`, and `leds` as parameters — the four calls are already properly parameterized. No further consolidation needed beyond ensuring the parameter naming is consistent.

---

## 3. Safe Removal / Refactoring Candidates

### A. `QuantumScene.normalizedTime` — Sign Handling Comment
**Current** (line 432-436):
```swift
/// Normalize a raw time value to the [0, loopDuration) range.
/// Swift's `truncatingRemainder` preserves the sign of the dividend,
/// so negative values yield a negative remainder. Adding loopDuration
/// then re‑taking the remainder ensures an always-positive result,
/// even for the exact boundary case (e.g. rawTime == loopDuration).
/// Internal (not private) so the test target can verify wrapping.
static func normalizedTime(_ rawTime: Double) -> Double {
    (rawTime.truncatingRemainder(dividingBy: loopDuration) + loopDuration)
        .truncatingRemainder(dividingBy: loopDuration)
}
```

**Recommendation:** The comment is thorough and well-written. No code change needed. Consider extracting the explanation into a `TODO` or `Note:` markdown in the codemap if this pattern is used broadly.

### B. `QuantumScene.alertEnvelope` — Private Static with Internal Exposure
**Current** (line 484-490):
```swift
static func alertEnvelope(at rawTime: Double) -> Double {
    let cycle = normalizedTime(rawTime)
    guard cycle >= alertStart, cycle < alertEnd else { return 0.0 }
    let fadeIn = min(1.0, (cycle - alertStart) / alertFadeIn)
    let fadeOut = min(1.0, (alertEnd - cycle) / alertFadeOut)
    return max(0.0, fadeIn * fadeOut)
}
```

**Note:** `private static let alertFadeIn` and `private static let alertFadeOut` (line 475-476) are private, but the function `alertEnvelope` is `static` (not `private static`). This means it's part of the public/internal API of the `QuantumScene` enum.

**Recommendation:** If `alertEnvelope` is only used internally, make it `private static`. If it needs to be testable, keep as `static` but ensure the test target has access.

### C. `QuantumCanvas.ensureAnimating` — Redundant Guard
**Current** (line 253-258):
```swift
func ensureAnimating() {
    guard !suspended else { return }
    if timer == nil { startAnimation() }
    geometryLayer.setNeedsDisplay()
    textLayer.setNeedsDisplay()
}
```

**Analysis:** This function is called from `ensureLive()` (line 417) after checking `!effectivelyPaused`. The `guard !suspended` is a defensive check that's already guaranteed by the caller. However, keeping it is fine as a safety net — minimal risk, minimal benefit to remove.

**Recommendation:** Keep as-is for safety. The guard is inexpensive and provides defense-in-depth.

---

## 4. Consolidation Opportunities

### A. Shared RNG Utility
**Current state:** Multiple independent RNG instances with different seeds and states.

**Proposal:** Create a single `QuantumRNG` struct in a shared location (e.g., `QuantumScene` or a new `QuantumUtils` extension) and replace all inline `rand()` calls and struct definitions.

**Functions using `rand()` or `RNG`:**
- `QuantumArtwork.drawStars` — uses `RNG(state: 0x51A7_2026_0BAD_F00D)`
- `QuantumArtwork.drawDataColumns` — uses `RNG(state: 0x0D47_A1CE_71C0_2222)`
- `QuantumArtwork.drawFloorCircuits` — uses `RNG(state: 0xC1C0_1715_2026)`
- `QuantumScene.drawDepthDust` — uses `rand(i * 13 + 9)`, `rand(i * 7 + 1)`, etc.
- `QuantumScene.drawMatrixRain` — uses `rand(c * 29 + 7)`, etc.
- `QuantumScene.drawTwinkle` — uses `rand(i * 53 + 2)`, etc.
- `QuantumScene.drawBokeh` — uses `rand(i * 31 + 1)`, etc.
- `QuantumScene.drawEchoRadar` — uses `rand(i * 7 + 1 + gi)`, `rand(i * 13 + gi)`, etc.
- `QuantumScene.drawGlitch` — uses `rand(i * 7 + 1 + gi)`, `rand(i * 13 + gi)`, etc.

**Estimated lines removed:** ~50-70 lines of duplicate RNG code replaced with 1 shared struct.

### B. Color Palette Consolidation
**Proposal:** Extract the shared colors into a single definition and reference from both `QuantumScene` and `QuantumArtwork`.

**Shared palette location:** Could be a new file `QuantumColors.swift` or embedded in an extension.

**Colors to consolidate (identical):**
- `black`, `cyan`, `violet` — exact matches
- `amber`, `red` — slight differences that may be intentional

**Estimated lines removed:** ~30-40 lines of duplicate color definitions.

### C. `drawPylon` Parameter Consistency
The four calls to `drawPylon` in `QuantumArtwork.swift` (line 644-668) already use a consistent parameter pattern. A minor cleanup would be to ensure the `points` arrays are defined as constants if they're used only once, but since they're inline and the function is called from `drawPylons`, the current approach is fine.

---

## 5. Verification Checklist

After applying refactoring changes:

- [ ] **Build succeeds:** `swift build` or project compiles without errors
- [ ] **All tests pass:** If test targets exist, run them
- [ ] **No runtime behavior changes:** The visual output should be identical
- [ ] **DELETION_LOG.md updated:** (If this were a JS project with the agent's logging format)

---

## 6. Priority Action Items

| Priority | Item | Effort | Impact |
|----------|------|--------|--------|
| **P1** | Extract shared `QuantumRNG` utility and consolidate 3+ RNG structs | Medium (1-2 hrs) | Medium — reduces code duplication, improves maintainability |
| **P2** | Consolidate shared color palette between `QuantumScene.C` and `QuantumArtwork.P` | Low (30 min) | Low-Medium — reduces redundancy, ensures consistency |
| **P3** | Make `alertEnvelope` `private static` if not exposed to tests | Low (5 min) | Low — API cleanup |
| **P3** | Review `QuantumCanvas.ensureAnimating` guard — keep for safety | Low (5 min) | Low — defensive coding |
| **P4** | Extract `drawPylon` point configurations as named constants | Low (15 min) | Low — improves readability |

---

## Summary

The Quantum Terminal Live codebase is well-structured and free of critical dead code. The main refactoring opportunities are:

1. **RNG consolidation** — 3+ duplicate RNG patterns can be replaced with 1 shared utility
2. **Color palette consolidation** — shared colors between `QuantumScene` and `QuantumArtwork` can be centralized
3. **API clarity** — minor access level adjustments for internal functions

These changes would reduce approximately 80-110 lines of duplicate code while maintaining full visual compatibility. The risk level is low since all changes are internal refactors with no API surface changes (except possibly the `alertEnvelope` access level).

---
*Report generated by the `/refactor-clean` command adapter for Swift projects. The original agent is designed for JavaScript/TypeScript projects using knip/depcheck/ts-prune/eslint.*
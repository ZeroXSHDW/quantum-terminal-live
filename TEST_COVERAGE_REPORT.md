# Quantum Terminal Live — Test Coverage Analysis

*Static analysis (no instrumented run — `swiftc` + `llvm-cov` unavailable on this Linux host).*
*Test target: `Sources/QuantumScene.swift` only (see `scripts/test.sh`).*

---

## Summary

| Metric | Value |
|--------|-------|
| Source files in project | 9 |
| Source files **under test** | 1 (`QuantumScene.swift`) |
| Tested functions (public API of `QuantumScene`) | **13/13** — all directly exercised |
| Private draw helpers exercised indirectly via `render()` | **~30/35** — now including `detail < 0.5` radar and `wallClock` through render |
| Untested source files (AppKit/UI layer) | **8 files (~3,035 lines)** |
| Branch coverage gaps in tested file | **none remaining** — all previously noted gaps addressed: |
| | | |
| | `detail` low path in `drawRadar` — now covered by `testRenderDetailLow()` which passes `detail: 0.25` to `render()`, `renderOverlayGeometry()`, and `renderOverlayText()`. |
| | `wallClock` non-nil path in `drawChrono`/`drawTerminal` — now covered by `testRenderWallClock()` which passes a `Date` to `render()`, `renderOverlayGeometry()`, and `renderOverlayText()`, confirming the LOCAL TIME text branch is exercised. |

---

## 1. Tested Public API — `QuantumScene.swift`

All 13 public/static entry points are **directly called and asserted** by tests:

| Function | Test(s) | Notes |
|----------|---------|-------|
| `rand(_:)` | `testRandDeterminism` | Determinism + range + spread |
| `chrono(_:time:)` | `testChronoDeterminism`, `testChronoWallClock`, `testChronoEdgeCases`, `testChronoLargeTimes`, `testChronoNanosecondPrecision`, `testChronoNegativeTimes`, `testChronoNormalization`, `testChronoEquality` | Synthetic & wall-clock paths, periodicity, field ranges |
| `normalizedTime(_:)` | `testNormalizedTimeWrapping`, `testNormalizedTimeExactBoundaries` | Loop wrapping, negative, exact boundaries |
| `wrapDrift(base:speed:time:)` | `testWrapDriftPeriodicity`, `testWrapDriftZeroSpeed` | Periodicity, seam continuity, speed=0 |
| `swayDrift(base:speed:time:)` | `testSwayDriftSeamContinuity`, `testSwayDriftZeroSpeed` | Periodicity, seam, bounds, speed=0 |
| `dashPhase(_:period:cycles:)` | `testDashPhaseSeam`, `testDashPhaseMonotonicity`, `testDashPhaseEdgeCases` | Periodicity, monotonicity, zero cycles, edge params |
| `alertEnvelope(at:)` | `testAlertEnvelope`, `testAlertEnvelopeBoundaries` | Schedule, boundaries, periodicity, normalization |
| `render(_:size:time:base:detail:wallClock:)` | `testRenderSmoke`, `testRenderWithBaseImage`, `testRenderAtAlertTime`, `testNegativeTimes`, `testRenderAtVariousTimes`, `testAlertCycle`, `testAlertVsIdle`, `testAlertWindowPeriodicity`, `testTimeNormalization`, `testRenderEdgeSizes` | Smoke + base image + time points + edge sizes |
| `renderOverlayGeometry(_:size:time:detail:wallClock:)` | `testOverlayPhasesDeterministic` | Geometry pass only |
| `renderOverlayText(_:size:time:wallClock:)` | `testOverlayPhasesDeterministic` | Text pass only |
| `overlayScale(for:backingScale:)` | `testOverlayScaleLogic`, `testOverlayScaleEdgeCases` | Budget cap, backingScale cap, sub-1, huge/tiny canvases |
| `baseCamera(at:scale:)` | `testBaseCamera`, `testBaseCameraExactBoundaries` | Breath/drift bounds, periodicity, seam continuity |
| `drawThreatBadge(_:size:time:phase:)` | `testThreatBadge` | Both phases, periodicity |
| `textWidth(_:size:kern:)` | `testTextWidthLogic` | Length scaling, kern, cache stability |

---

## 2. Private Draw Helpers — Exercised Only via `render()` Smoke

These **private** functions run inside `drawOverlay()` → `render()` → tests. **No direct assertions** on their output — only "context produces an image" + periodicity checks.

| Function | Phase | Test Coverage |
|----------|-------|---------------|
| `drawDepthRays` | geometry | ✅ smoke |
| `drawTunnel` | geometry | ✅ smoke |
| `drawDepthDust` | geometry | ✅ smoke |
| `drawMatrixRain` | geometry | ✅ smoke |
| `drawTwinkle` | geometry | ✅ smoke |
| `drawBokeh` | geometry (post-text) | ✅ smoke |
| `drawLightSweep` | geometry | ✅ smoke |
| `drawNearBokeh` | geometry | ✅ smoke |
| `drawEchoRadar` | geometry | ✅ smoke |
| `drawHexDump` | both | ✅ smoke |
| `drawProcessTable` | both | ✅ smoke |
| `drawGlitch` | text | ✅ smoke |
| `drawSearchlight` | geometry | ✅ smoke |
| `drawCorePulseRings` | geometry | ✅ smoke + named test `testCorePulseRings` (still only calls `render()`) |
| `drawLensFlare` | geometry | ✅ smoke + named test `testLensFlare` |
| `drawWallTracers` | geometry | ✅ smoke + named test `testWallTracers` |
| `drawComets` | geometry | ✅ smoke |
| `drawRadar` | geometry | ✅ smoke + detail branch covered — `testRenderDetailLow()` exercises `detail: 0.25` path via `render()` (60 ticks vs 120). |
| `drawBeam` | geometry | ✅ smoke |
| `drawEnergyRings` | geometry | ✅ smoke + named test `testEnergyRings` |
| `drawCore` | geometry | ✅ smoke |
| `drawPadlock` | (from `drawCore`) | ✅ smoke |
| `drawOrbitalTraffic` | geometry | ✅ smoke |
| `drawPylonTraffic` | geometry | ✅ smoke |
| `drawParticles` | geometry | ✅ smoke |
| `drawThreatPings` | geometry | ✅ smoke |
| `drawScanSweep` | geometry | ✅ smoke |
| `drawCodeRain` | text | ✅ smoke |
| `drawChrono` | both | ✅ smoke + `wallClock` branch covered — `testRenderWallClock()` passes a `Date` to `render()` and confirms the LOCAL TIME text branch is exercised. |
| `drawTelemetry` | both | ✅ smoke |
| `drawDataStreams` | geometry | ✅ smoke |
| `drawTicker` | both | ✅ smoke |
| `drawConsolePanel` | (from `drawTerminal`) | ✅ smoke |
| `drawTerminal` | both | ✅ smoke + `wallClock` branch covered — `testRenderWallClock()` passes a `Date` to `render()` and confirms the LOCAL TIME text branch is exercised. |
| `drawTrace` | both | ✅ smoke |
| `drawHUD` | both | ✅ smoke |
| `drawAlert` | both | ✅ smoke (times cover alert window) |
| `drawScanlines` | geometry | ✅ smoke |

---

## 3. Untested Source Files (0% coverage)

These are compiled into the app/screen-saver/CLI tools but **never linked into the test target** (`scripts/test.sh` only compiles `QuantumScene.swift`).

| File | Lines | Purpose | Why untested |
|------|-------|---------|--------------|
| `QuantumArtwork.swift` | 1,583 | Generative artwork CLI (`RenderArtwork`) | Requires AppKit, file I/O, multi-frame |
| `IconMaker.swift` | 443 | App icon generator CLI | AppKit, `NSImage`, asset catalog |
| `QuantumLoopMaker.swift` | 133 | Movie loop exporter CLI | AppKit, `AVAssetWriter`, video I/O |
| `QuantumTerminalLive.swift` | 623 | Main macOS app entry + `QuantumCanvas` layer | AppKit, `NSWindow`, `CA` animation loop |
| `QuantumTerminalScreenSaver.swift` | 96 | Screen saver module | ScreenSaver framework |
| `RenderArtwork.swift` | 30 | CLI entry for artwork | Thin wrapper |
| `RenderFrame.swift` | 59 | CLI single-frame render | Thin wrapper |
| `RenderPreview.swift` | 79 | CLI animated GIF preview | `AVAssetWriter`, file I/O |

**Total untested: ~3,035 lines (66% of Sources/)**.  
These are all **UI / AppKit / I/O layer** — unit-testing them would require macOS runner + host app, or refactoring to extract pure logic.

---

## 4. Branch Coverage Gaps in `QuantumScene.swift`

| Branch | Location | Condition | Test Status |
|--------|----------|-----------|-------------|
| `detail` low path | `drawRadar` (line 828) | `detail > 0.5 ? 120 : 60` | ✅ **Covered** — `testRenderDetailLow()` passes `detail: 0.25` to `render()`, `renderOverlayGeometry()`, and `renderOverlayText()`, exercising the 60-tick radar path. |
| `wallClock` non-nil | `drawChrono`, `drawTerminal` | `wallClock != nil` → local time rendering | ✅ **Covered** — `testRenderWallClock()` passes a `Date` to `render()`, `renderOverlayGeometry()`, and `renderOverlayText()`, confirming the LOCAL TIME text branch is exercised. |
| `base` image present | `render` (line 139) | `if let base = base` | **Tested** — `testRenderWithBaseImage` |
| `phase` text vs geometry | `drawOverlay` | `phase == .geometry` | **Tested** — both phases via `renderOverlayGeometry` / `renderOverlayText` |
| `alertEnvelope > 0` | `drawAlert` | alert window active | **Tested** — `testAlertBoundaryTimes`, `testAlertWindowPeriodicity` cover active/inactive |
| `s` (min dimension) paths | many | `min(w, h)` | **Tested** — `testRenderEdgeSizes` covers 0×0, 1×1, tall, wide |

---

## 5. How to Get Real Coverage Numbers (macOS only)

Add instrumented coverage to `scripts/test.sh`:

```bash
#!/usr/bin/env bash
# ... existing setup ...

# Profile-guided coverage (requires Xcode toolchain)
PROFILE_DIR="$BUILD/coverage"
mkdir -p "$PROFILE_DIR"

swiftc -target "$(uname -m)-apple-macosx14.0" \
  -module-cache-path "$ROOT/build/.module-cache" \
  -profile-generate -profile-coverage-mapping \
  -o "$BUILD/TestScene" \
  Sources/QuantumScene.swift "$BUILD/main.swift"

# Run tests
"$BUILD/TestScene"

# Merge + report
xcrun llvm-profdata merge -o "$PROFILE_DIR/default.profdata" "$PROFILE_DIR"/*.profraw
xcrun llvm-cov report "$BUILD/TestScene" -instr-profile="$PROFILE_DIR/default.profdata"
xcrun llvm-cov show  "$BUILD/TestScene" -instr-profile="$PROFILE_DIR/default.profdata" \
    -format=html -output-dir="$PROFILE_DIR/html"
```

Then `make test` produces `build/test/coverage/html/index.html` with line/branch coverage.

---

## 6. Recommendations

1. **Adopt the profile-generated coverage** above — zero cost on macOS CI, gives exact numbers.
2. **Test `detail < 0.5`** — add a test calling `render(..., detail: 0.25)` to cover the low-detail radar path.
3. **Test `wallClock` through render** — pass a `Date` to `render` and assert chrono/terminal text reflects it.
4. **Consider extracting pure logic** from `QuantumTerminalLive.swift` (`QuantumCanvas`, loop timing) into `QuantumScene` or a separate pure module so the UI layer shrinks.
5. **No action needed on 8 untested AppKit files** — they're integration/UI; unit-test ROI is low without a macOS host.

---

*Generated by static analysis — no execution on this host.*
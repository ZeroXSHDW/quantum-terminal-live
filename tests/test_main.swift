// Unit tests for the deterministic functions in QuantumScene.
//
// The scene renderer is deliberately pure (seeded hash, fixed synthetic clock),
// so the test target compiles Sources/QuantumScene.swift alone — no AppKit.
//
// Run: make test   (wraps scripts/test.sh)
//
// Checks use check(_:_) instead of assert() so failures are reported (and exit
// non-zero) even in optimized builds, where assert is compiled out.

import Foundation
import CoreGraphics

var failures = 0
var checks = 0

func check(_ condition: Bool, _ message: String) {
    checks += 1
    if !condition {
        failures += 1
        print("  FAIL: \(message)")
    }
}

func section(_ name: String) {
    print("Testing \(name)...")
}

// MARK: - rand() determinism and range

func testRandDeterminism() {
    section("rand() determinism and range")

    for seed in [0, 1, 2, 42, 12345, -7] {
        let a = QuantumScene.rand(seed)
        let b = QuantumScene.rand(seed)
        check(a == b, "rand(\(seed)) should be deterministic (got \(a) vs \(b))")
        check(a >= 0.0 && a < 1.0, "rand(\(seed)) should be in [0, 1), got \(a)")
    }

    // Spread sanity: a run of seeds should cover a reasonable fraction of the
    // unit interval rather than collapsing onto one value.
    var lo = 1.0, hi = 0.0
    for i in 0..<256 {
        let v = QuantumScene.rand(i)
        lo = min(lo, v)
        hi = max(hi, v)
    }
    check(hi - lo > 0.5, "rand() values over 256 seeds should spread (range \(lo)...\(hi))")

    print("  PASSED")
}

// MARK: - chrono() UTC determinism

let testEpochs = [0.0, 7.5, 15.0, 22.5, 30.0]

func testChronoDeterminism() {
    section("chrono() UTC determinism")

    for t in testEpochs {
        let chrono = QuantumScene.chrono(nil, time: t)  // synthetic time
        check(!chrono.hash.isEmpty, "hash should not be empty for t=\(t)")
        check(chrono.zone == "UTC", "zone should be UTC for t=\(t), got '\(chrono.zone)'")

        let again = QuantumScene.chrono(nil, time: t)
        check(chrono == again, "chrono(t=\(t)) should be deterministic")
    }

    // Fixed wall clock must yield the identical reading as synthetic time at
    // the same instant (chrono always renders in UTC).
    let date = Date(timeIntervalSince1970: 1_792_471_020 + 7.5)
    let fromClock = QuantumScene.chrono(date, time: 0)
    let fromSynthetic = QuantumScene.chrono(nil, time: 7.5)
    check(fromClock == fromSynthetic,
          "fixed wallClock should match synthetic time at the same instant")

    print("  PASSED")
}

// MARK: - chrono() field ranges across loop boundaries

func testChronoEdgeCases() {
    section("chrono() edge cases across loop boundaries")

    let testTimes: [Double] = [
        0.0, 0.001, 14.998, 15.0, 15.001, 29.998, 29.999,
        30.0, 30.001, 44.999, 45.0, 45.001, 90.0, 90.001
    ]

    for t in testTimes {
        let chrono = QuantumScene.chrono(nil, time: t)
        check(!chrono.hash.isEmpty, "hash should not be empty for t=\(t)")
        check(chrono.zone == "UTC", "zone should be UTC for t=\(t), got '\(chrono.zone)'")
        check(chrono.second >= 0 && chrono.second < 60,
              "second out of range for t=\(t): \(chrono.second)")
        check(chrono.minute >= 0 && chrono.minute < 60,
              "minute out of range for t=\(t): \(chrono.minute)")
        check(chrono.hour >= 0 && chrono.hour < 24,
              "hour out of range for t=\(t): \(chrono.hour)")
        check(chrono.secondsOfDay >= 0 && chrono.secondsOfDay < 86_400,
              "secondsOfDay out of range for t=\(t): \(chrono.secondsOfDay)")
        check(chrono.fraction >= 0.0 && chrono.fraction < 1.0,
              "fraction should be in [0, 1) for t=\(t), got \(chrono.fraction)")
        check(chrono.colonAlpha == 1.0 || chrono.colonAlpha == 0.18,
              "colonAlpha should be 1.0 or 0.18 for t=\(t), got \(chrono.colonAlpha)")
    }

    // The loop must wrap exactly: t and t + loopDuration render the same clock
    // reading for synthetic time.
    let atZero = QuantumScene.chrono(nil, time: 0)
    let atLoop = QuantumScene.chrono(nil, time: QuantumScene.loopDuration)
    check(atZero == atLoop, "chrono should be periodic over loopDuration")

    print("  PASSED")
}

// MARK: - overlayScale() bounds

func testOverlayScaleLogic() {
    section("overlayScale() bounds")

    let testCases: [(size: CGSize, backingScale: CGFloat)] = [
        (CGSize(width: 100, height: 100), 2.0),
        (CGSize(width: 2000, height: 2000), 1.0),
        (CGSize(width: 1440, height: 900), 2.0),
        (CGSize(width: 4000, height: 3000), 1.0),
        (CGSize(width: 50, height: 50), 3.0),
        (CGSize(width: 5120, height: 2880), 2.0)
    ]

    for (size, backingScale) in testCases {
        let scale = QuantumScene.overlayScale(for: size, backingScale: backingScale)
        check(scale >= 1.0,
              "overlayScale should be >= 1.0, got \(scale) for \(size.width)x\(size.height)")
        check(scale <= backingScale,
              "overlayScale should be <= backingScale, got \(scale) for \(size.width)x\(size.height)")

        // The cap this function exists for: geometry backing store should stay
        // near the 3.3 MP budget.
        let megapixels = Double(size.width * size.height) * pow(Double(scale), 2) / 1_000_000
        check(megapixels <= 3.4,
              "overlay backing store too large: \(megapixels) MP for \(size.width)x\(size.height)@\(scale)x")
    }

    print("  PASSED")
}

// MARK: - textWidth() behaviour

func testTextWidthLogic() {
    section("textWidth() behaviour")

    let width1 = QuantumScene.textWidth("Hello", size: 12, kern: 0)
    let width2 = QuantumScene.textWidth("", size: 12, kern: 0)
    let width3 = QuantumScene.textWidth("X", size: 12, kern: 0)

    check(width1 > 0, "textWidth('Hello') should be positive, got \(width1)")
    check(width2 == 0, "textWidth('') should be zero, got \(width2)")
    check(width3 > 0, "textWidth('X') should be positive, got \(width3)")

    // Wider glyph runs must be at least as wide as shorter ones (monospace font).
    let wide = QuantumScene.textWidth("XXXXXXXXXX", size: 12, kern: 0)
    check(wide >= width3 * 10 * 0.9,
          "textWidth should scale with length: 'X'=\(width3), 10x'X'=\(wide)")

    // Deterministic across calls (cache round-trip).
    check(QuantumScene.textWidth("Hello", size: 12, kern: 0) == width1,
          "textWidth should be stable across calls")

    print("  PASSED")
}

// MARK: - Renderer smoke test (both overlay phases)

func testRenderSmoke() {
    section("render() smoke test")

    let size = CGSize(width: 480, height: 300)
    guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                              bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        failures += 1
        print("  FAIL: could not create bitmap context")
        return
    }

    // A full render at the alert window must not crash and must leave the
    // context in a reusable state.
    for t in [0.0, 8.0, 15.3, 30.0] {
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.render(ctx, size: size, time: t)
        QuantumScene.renderOverlayGeometry(ctx, size: size, time: t)
        QuantumScene.renderOverlayText(ctx, size: size, time: t)
        guard ctx.makeImage() != nil else {
            failures += 1
            print("  FAIL: makeImage() returned nil at t=\(t)")
            return
        }
    }

    print("  PASSED")
}

// MARK: - Main test runner

print("=== QuantumScene Unit Tests ===\n")

testRandDeterminism()
testChronoDeterminism()
testChronoEdgeCases()
testOverlayScaleLogic()
testTextWidthLogic()
testRenderSmoke()

print("\n=== \(checks - failures)/\(checks) checks passed ===")

if failures > 0 {
    print("tests FAILED (\(failures) failure(s))")
    exit(1)
}
print("All tests passed!")

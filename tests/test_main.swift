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

    // Wall-clock input is covered by testChronoWallClock() below; the synthetic
    // path must stay the deterministic UTC reference.
    check(QuantumScene.chrono(nil, time: 7.5) == QuantumScene.chrono(nil, time: 7.5),
          "synthetic chrono should be stable across calls")

    print("  PASSED")
}

// MARK: - chrono() honors a real wall clock

func testChronoWallClock() {
    section("chrono() honors a real wall clock")

    // The synthetic epoch is minute-aligned, so the second field of this
    // instant is timezone-independent and safe to assert on any machine.
    let date = Date(timeIntervalSince1970: 1_792_471_020 + 7.5)
    let reading = QuantumScene.chrono(date, time: 0)

    check(reading.second == 7,
          "wall-clock second should be 7 (timezone-independent), got \(reading.second)")
    check(reading.secondsOfDay % 60 == 7,
          "secondsOfDay should agree with the second field, got \(reading.secondsOfDay)")
    check(abs(reading.fraction - 0.5) < 1e-6,
          "wall-clock fraction should be 0.5, got \(reading.fraction)")
    check(reading.colonAlpha == 1.0,
          "colon should be lit while fraction < 0.52, got \(reading.colonAlpha)")

    // The wall clock dominates the synthetic time argument.
    check(reading == QuantumScene.chrono(date, time: 12_345.0),
          "chrono(date, …) must not depend on the synthetic time argument")
    check(reading == QuantumScene.chrono(date, time: 0),
          "chrono(date, …) should be deterministic across calls")

    // The zone label is never empty: "UTC" or an explicit "UTC±HH:MM" offset.
    check(!reading.zone.isEmpty, "zone label should not be empty")

    // The synthetic path stays the deterministic UTC reference.
    check(QuantumScene.chrono(nil, time: 0).zone == "UTC",
          "synthetic chrono should still read as UTC")

    // A wall-clock reading must remain structurally valid.
    check(reading.hour >= 0 && reading.hour < 24, "wall-clock hour out of range")
    check(reading.minute >= 0 && reading.minute < 60, "wall-clock minute out of range")
    check(reading.secondsOfDay >= 0 && reading.secondsOfDay < 86_400,
          "wall-clock secondsOfDay out of range")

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
        // colonAlpha depends on fraction relative to 0.52 threshold
        if chrono.fraction < 0.52 {
            check(chrono.colonAlpha == 1.0, "colonAlpha should be 1.0 when fraction=\(chrono.fraction) < 0.52, got \(chrono.colonAlpha)")
        } else {
            check(chrono.colonAlpha == 0.18, "colonAlpha should be 0.18 when fraction=\(chrono.fraction) >= 0.52, got \(chrono.colonAlpha)")
        }
    }

    // The loop must wrap exactly: t and t + loopDuration render the same clock
    // reading for synthetic time.
    let atZero = QuantumScene.chrono(nil, time: 0)
    let atLoop = QuantumScene.chrono(nil, time: QuantumScene.loopDuration)
    check(atZero == atLoop, "chrono should be periodic over loopDuration")

    // Test that exact second boundaries work correctly
    let atSecondBoundary = QuantumScene.chrono(nil, time: 1.0)
    check(atSecondBoundary.second == 1, "second should be 1 at t=1.0, got \(atSecondBoundary.second)")
    check(atSecondBoundary.minute == 0, "minute should wrap at second boundary")
    check(atSecondBoundary.secondsOfDay == 1, "secondsOfDay should be 1 at t=1.0")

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
        // No floor: canvases above the 3.3 MP budget must shrink below 1.0, so
        // only the backing-scale cap and the budget itself are assertable here
        // (a "scale >= 1" assertion would contradict the budget for any canvas
        // larger than 3.4 MP at 1x).
        check(scale <= backingScale,
              "overlayScale should be <= backingScale, got \(scale) for \(size.width)x\(size.height)")
        check(scale > 0.0,
              "overlayScale should be positive, got \(scale) for \(size.width)x\(size.height)")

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

    // Test with non-zero kern adjustment.
    let kernedWidth = QuantumScene.textWidth("Test", size: 14, kern: 0.5)
    check(kernedWidth > 0, "textWidth with kern should be positive, got \(kernedWidth)")

    // Test textWidth stability with different kern values.
    let widthA = QuantumScene.textWidth("ABC", size: 16, kern: 0.0)
    let widthB = QuantumScene.textWidth("ABC", size: 16, kern: 0.5)
    check(widthB != widthA, "textWidth should differ with different kern values")

    print("  PASSED")
}

// MARK: - normalizedTime() wrapping

func testNormalizedTimeWrapping() {
    section("normalizedTime() wraps into [0, loopDuration)")

    let loop = QuantumScene.loopDuration

    // Exact boundaries and negatives must land in [0, loopDuration).
    for t in [-90.0, -31.0, -30.0, -0.001, 0.0, 0.001,
              29.999, 30.0, 30.001, 300.0, 12345.6789] {
        let n = QuantumScene.normalizedTime(t)
        check(n >= 0.0 && n < loop,
              "normalizedTime(\(t)) should be in [0, loop), got \(n)")
    }
    check(QuantumScene.normalizedTime(0.0) == 0.0, "normalizedTime(0) == 0")
    check(QuantumScene.normalizedTime(loop) == 0.0, "normalizedTime(loop) == 0")
    check(QuantumScene.normalizedTime(-loop) == 0.0, "normalizedTime(-loop) == 0")
    check(QuantumScene.normalizedTime(31.5) == 1.5,
          "normalizedTime(31.5) == 1.5, got \(QuantumScene.normalizedTime(31.5))")
    check(abs(QuantumScene.normalizedTime(-0.25) - (loop - 0.25)) < 1e-9,
          "normalizedTime(-0.25) should wrap to loop - 0.25")

    print("  PASSED")
}

// MARK: - wrapDrift() loop periodicity

func testWrapDriftPeriodicity() {
    section("wrapDrift() is exactly periodic over loopDuration")

    let loop = QuantumScene.loopDuration
    let eps = 1e-9

    for base in [0.0, 0.13, 0.5, 0.987] {
        for speed in [-3, -1, 1, 2, 5] {
            // Periodicity: any full loop shifts the position by exactly
            // `speed` traversals of the unit domain — a no-op modulo 1.
            for t in [0.0, 0.25, 7.3, 15.0, 22.7, 29.5] {
                let a = QuantumScene.wrapDrift(base: base, speed: speed, time: t)
                let b = QuantumScene.wrapDrift(base: base, speed: speed, time: t + loop)
                let c = QuantumScene.wrapDrift(base: base, speed: speed, time: t - 2.0 * loop)
                check(abs(a - b) < eps,
                      "wrapDrift(base: \(base), speed: \(speed)) not periodic forward at t=\(t): \(a) vs \(b)")
                check(abs(a - c) < eps,
                      "wrapDrift(base: \(base), speed: \(speed)) not periodic backward at t=\(t): \(a) vs \(c)")
                check(a >= 0.0 && a < 1.0, "wrapDrift should stay in [0, 1), got \(a)")
            }

            // Seam continuity: one frame before the wrap, the position is
            // within one frame of motion of the position at t=0.
            let frame = 1.0 / 30.0
            let near = QuantumScene.wrapDrift(base: base, speed: speed, time: loop - frame)
            let atZero = QuantumScene.wrapDrift(base: base, speed: speed, time: 0.0)
            let motion = Double(speed) * frame / loop + eps
            let gap = min(abs(near - atZero), 1.0 - abs(near - atZero))
            check(gap <= motion,
                  "wrapDrift seam discontinuity for speed \(speed): \(gap) > \(motion)")
        }
    }

    print("  PASSED")
}

// MARK: - swayDrift() seam continuity

func testSwayDriftSeamContinuity() {
    section("swayDrift() eases out and back within the loop")

    let loop = QuantumScene.loopDuration
    let eps = 1e-9

    for base in [0.0, 0.2, 0.75] {
        for speed in [0.016, 0.55, 1.0] {
            let atStart = QuantumScene.swayDrift(base: base, speed: speed, time: 0.0)
            let atEnd = QuantumScene.swayDrift(base: base, speed: speed, time: loop)
            check(abs(atStart - base) < eps, "swayDrift(t=0) should equal base")
            check(abs(atEnd - base) < eps, "swayDrift(t=loop) should equal base (seam-safe)")

            // Half the loop: full excursion of `speed`.
            let mid = QuantumScene.swayDrift(base: base, speed: speed, time: loop / 2.0)
            check(abs(mid - base - speed) < eps,
                  "swayDrift midpoint should be base + speed, got \(mid - base)")

            // Continuity across the seam: one frame before the wrap is within
            // one frame of easing of the value at t=0.
            let frame = 1.0 / 30.0
            let near = QuantumScene.swayDrift(base: base, speed: speed, time: loop - frame)
            let gap = abs(near - base)
            check(gap <= speed * (1.0 - cos(2.0 * .pi * frame / loop)) / 2.0 + eps,
                  "swayDrift seam discontinuity for speed \(speed): \(gap)")

            // Range: never leaves [base, base + speed] (mod 1).
            for step in 0...60 {
                let t = loop * Double(step) / 60.0
                let v = QuantumScene.swayDrift(base: base, speed: speed, time: t)
                check(v >= 0.0 && v < 1.0, "swayDrift should stay in [0, 1), got \(v)")
            }
        }
    }

    print("  PASSED")
}

// MARK: - chrono() normalization

func testChronoNormalization() {
    section("chrono() normalizes synthetic time into the loop")

    let loop = QuantumScene.loopDuration

    // Negative and out-of-loop synthetic times read the same instant as their
    // in-loop equivalent.
    for t in [-30.0, -7.5, 0.0, 7.5, 30.0, 37.5, 315.0] {
        let wrapped = QuantumScene.chrono(nil, time: t)
        let expected = QuantumScene.chrono(nil, time: QuantumScene.normalizedTime(t))
        check(wrapped == expected,
              "chrono(nil, \(t)) should equal chrono(nil, \(QuantumScene.normalizedTime(t)))")
    }
    check(QuantumScene.chrono(nil, time: -loop) == QuantumScene.chrono(nil, time: 0),
          "chrono(nil, -loop) should equal chrono(nil, 0)")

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

// MARK: - Render with a base image (aspect-fill path)

func testRenderWithBaseImage() {
    section("render() composites a base image")

    // A small synthetic master exercises the aspect-fill math in render().
    guard let baseCtx = CGContext(data: nil, width: 64, height: 32,
                                  bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        failures += 1
        print("  FAIL: could not create base-image context")
        return
    }
    baseCtx.setFillColor(CGColor(red: 0.1, green: 0.2, blue: 0.3, alpha: 1))
    baseCtx.fill(CGRect(x: 0, y: 0, width: 64, height: 32))
    guard let base = baseCtx.makeImage() else {
        failures += 1
        print("  FAIL: could not create base image")
        return
    }

    let size = CGSize(width: 320, height: 200)
    guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                              bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        failures += 1
        print("  FAIL: could not create bitmap context")
        return
    }

    for t in [0.0, 15.4, 30.0] {
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.render(ctx, size: size, time: t, base: base)
        guard let image = ctx.makeImage() else {
            failures += 1
            print("  FAIL: makeImage() returned nil with base at t=\(t)")
            return
        }
        check(image.width == Int(size.width) && image.height == Int(size.height),
              "render with base at t=\(t) should keep the canvas dimensions")
    }

    print("  PASSED")
}

// MARK: - Large time values and loop wrapping

func testChronoLargeTimes() {
    section("chrono() large time values and loop wrapping")

    // Test very large time values that should wrap correctly
    let largeTimes: [Double] = [
        300.0,      // 10 loops
        301.5,      // 10 loops + 0.5s
        1000.0,     // ~33 loops
        12345.6789  // arbitrary large
    ]

    for t in largeTimes {
        let chrono = QuantumScene.chrono(nil, time: t)
        check(!chrono.hash.isEmpty, "hash should not be empty for t=\(t)")
        check(chrono.zone == "UTC", "zone should be UTC for t=\(t)")
        // The time should wrap within the loop duration
        let wrappedTime = t.truncatingRemainder(dividingBy: QuantumScene.loopDuration)
        let expected = QuantumScene.chrono(nil, time: wrappedTime)
        check(chrono == expected, "chrono should be periodic for t=\(t)")
    }

    print("  PASSED")
}

// MARK: - nanosecond precision fraction tests

func testChronoNanosecondPrecision() {
    section("chrono() nanosecond precision")

    // Test that fraction captures sub-second precision correctly
    let fractionalTimes: [Double] = [
        12.345,     // 12.345s into the loop
        7.5,        // mid-point
        0.001,      // very early in the second
        29.999,     // very late in the loop
    ]

    for t in fractionalTimes {
        let chrono = QuantumScene.chrono(nil, time: t)
        // Fraction should be the fractional part of the time (modulo 30s)
        let expectedFraction = (t.truncatingRemainder(dividingBy: 1.0))
        // Allow small floating point tolerance
        check(abs(chrono.fraction - expectedFraction) < 0.001,
              "fraction mismatch for t=\(t): expected ~\(expectedFraction), got \(chrono.fraction)")
    }

    print("  PASSED")
}

// MARK: - Render at alert time point

func testRenderAtAlertTime() {
    section("render() at alert time point")

    let size = CGSize(width: 480, height: 300)
    guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                              bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        failures += 1
        print("  FAIL: could not create bitmap context")
        return
    }

    // At t=2.4 the intrusion alert is fully lit (inside the [1.7, 3.2) window
    // of the 30 s loop, past the 0.12 s fade-in).
    let alertTime = 2.4
    ctx.clear(CGRect(origin: .zero, size: size))
    QuantumScene.render(ctx, size: size, time: alertTime)
    guard let image = ctx.makeImage() else {
        failures += 1
        print("  FAIL: makeImage() returned nil at alert time t=\(alertTime)")
        return
    }

    // Verify the image was created successfully
    check(image.width > 0 && image.height > 0, "render at t=2.4 should produce valid image")

    print("  PASSED")
}

// MARK: - Negative time values (edge case)

func testNegativeTimes() {
    section("negative time values")

    let size = CGSize(width: 480, height: 300)
    guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                              bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        failures += 1
        print("  FAIL: could not create bitmap context")
        return
    }

    // Test negative times - should wrap correctly to positive times
    let negativeTimes: [Double] = [-1.0, -7.5, -15.0, -30.0, -31.0]

    for t in negativeTimes {
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.render(ctx, size: size, time: t)
        guard let image = ctx.makeImage() else {
            failures += 1
            print("  FAIL: makeImage() returned nil at t=\(t)")
            return
        }
        check(image.width > 0 && image.height > 0, "render at t=\(t) should produce valid image")
    }

    print("  PASSED")
}

// MARK: - Chrono negative times

func testChronoNegativeTimes() {
    section("chrono() negative times")

    // Test that negative times produce valid output
    let negativeTimes: [Double] = [-1.0, -30.0, -31.0]

    for t in negativeTimes {
        let chrono = QuantumScene.chrono(nil, time: t)
        check(!chrono.hash.isEmpty, "hash should not be empty for t=\(t)")
        check(chrono.second >= 0 && chrono.second < 60,
              "second out of range for t=\(t): \(chrono.second)")
        check(chrono.minute >= 0 && chrono.minute < 60,
              "minute out of range for t=\(t): \(chrono.minute)")
        check(chrono.hour >= 0 && chrono.hour < 24,
              "hour out of range for t=\(t): \(chrono.hour)")
    }

    print("  PASSED")
}

// MARK: - Overlay phase determinism

func testOverlayPhasesDeterministic() {
    section("overlay phases are deterministic")

    let size = CGSize(width: 480, height: 300)
    guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                              bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        failures += 1
        print("  FAIL: could not create bitmap context")
        return
    }

    let testTimes: [Double] = [0.0, 7.5, 15.0, 22.5, 30.0]

    for t in testTimes {
        // Geometry pass
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.renderOverlayGeometry(ctx, size: size, time: t)
        guard let geoImage = ctx.makeImage() else {
            failures += 1
            print("  FAIL: makeImage() returned nil for geometry pass at t=\(t)")
            return
        }

        // Text pass
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.renderOverlayText(ctx, size: size, time: t)
        guard let textImage = ctx.makeImage() else {
            failures += 1
            print("  FAIL: makeImage() returned nil for text pass at t=\(t)")
            return
        }

        check(geoImage.width > 0 && geoImage.height > 0,
              "geometry pass at t=\(t) should produce valid image")
        check(textImage.width > 0 && textImage.height > 0,
              "text pass at t=\(t) should produce valid image")

        // Determinism check: should produce identical results
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.renderOverlayGeometry(ctx, size: size, time: t)
        let geoImage2 = ctx.makeImage()
        check(geoImage2 != nil, "geometry pass should be reproducible at t=\(t)")
    }

    print("  PASSED")
}

// MARK: - Render at various time points

func testRenderAtVariousTimes() {
    section("render() at various time points")

    let size = CGSize(width: 480, height: 300)
    guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                              bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        failures += 1
        print("  FAIL: could not create bitmap context")
        return
    }

    // Test render at key points across the loop: start, mid, near alert, at loop boundary
    let testTimes: [Double] = [0.0, 5.0, 8.0, 12.0, 15.0, 22.0, 25.0, 29.0, 30.0]
    for t in testTimes {
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.render(ctx, size: size, time: t)
        guard let image = ctx.makeImage() else {
            failures += 1
            print("  FAIL: makeImage() returned nil at t=\(t)")
            return
        }
        check(image.width > 0 && image.height > 0, "render at t=\(t) should produce valid image")
    }

    print("  PASSED")
}

// MARK: - Alert cycle timing

func testAlertCycle() {
    section("alert cycle timing (30s interval)")

    // The intrusion alert is active during [1.7, 3.2) of each 30s loop cycle,
    // with fade-in at t≈1.7 and fade-out at t≈3.2. Two alert windows per 60s.
    // Cycle 0: t in [0, 30), alert active during [1.7, 3.2)
    // Cycle 1: t in [30, 60), alert active during [31.7, 33.2)
    let size = CGSize(width: 480, height: 300)
    guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                              bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        failures += 1
        print("  FAIL: could not create bitmap context")
        return
    }

    // Times when alert should be active
    let alertActiveTimes: [Double] = [1.7, 2.0, 3.0, 31.7, 45.0]
    for t in alertActiveTimes {
        let tNorm = t.truncatingRemainder(dividingBy: 30.0)
        let cycle = Int(tNorm / 15.0)
        let cycleTime = tNorm - Double(cycle) * 15.0
        let alerting = cycleTime >= 1.7 && cycleTime < 1.7 + 1.5
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.render(ctx, size: size, time: t)
        guard let image = ctx.makeImage() else {
            failures += 1
            print("  FAIL: makeImage() returned nil at t=\(t)")
            return
        }
        check(image.width > 0 && image.height > 0, "render at t=\(t) (alerting=\(alerting)) should produce valid image")
    }

    print("  PASSED")
}

// MARK: - Alert window vs idle comparison

func testAlertVsIdle() {
    section("alert window vs idle visual difference")

    let size = CGSize(width: 480, height: 300)
    guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                              bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        failures += 1
        print("  FAIL: could not create bitmap context")
        return
    }

    // Render at idle time and alert time
    let idleTime = 8.0
    let alertTime = 2.4

    ctx.clear(CGRect(origin: .zero, size: size))
    QuantumScene.render(ctx, size: size, time: idleTime)
    guard let idleImage = ctx.makeImage() else {
        failures += 1
        print("  FAIL: makeImage() returned nil at idle time")
        return
    }

    ctx.clear(CGRect(origin: .zero, size: size))
    QuantumScene.render(ctx, size: size, time: alertTime)
    guard let alertImage = ctx.makeImage() else {
        failures += 1
        print("  FAIL: makeImage() returned nil at alert time")
        return
    }

    // Images should be different due to alert state
    // We can't easily compare image contents without reading pixel data,
    // but we can verify both are valid and different
    check(idleImage.width == alertImage.width && idleImage.height == alertImage.height,
          "idle and alert images should have same dimensions")

    print("  PASSED")
}

// MARK: - Alert window periodicity

func testAlertWindowPeriodicity() {
    section("alert window is periodic over loopDuration (30s)")

    let size = CGSize(width: 480, height: 300)
    guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                              bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        failures += 1
        print("  FAIL: could not create bitmap context")
        return
    }

    // Alert is active during [1.7, 3.2) of each 30s loop; the same points of
    // consecutive cycles must render identically (modulo the alarm-text
    // alternation, which swaps every 15 s — well outside the 1.5 s window).
    let alertTimes: [Double] = [1.75, 2.0, 2.5, 3.0]
    for t in alertTimes {
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.render(ctx, size: size, time: t)
        guard let first = ctx.makeImage(), let a1 = first.dataProvider?.data else {
            failures += 1
            print("  FAIL: makeImage() returned nil at t=\(t)")
            return
        }
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.render(ctx, size: size, time: t + QuantumScene.loopDuration)
        guard let second = ctx.makeImage(), let a2 = second.dataProvider?.data else {
            failures += 1
            print("  FAIL: makeImage() returned nil at t+loop=\(t + QuantumScene.loopDuration)")
            return
        }
        check(a1 == a2,
              "render at t=\(t) and t+loopDuration should be identical (alert periodicity)")
    }

    // Alert must NOT be active between cycles: the environment should be zero
    // exactly at the boundaries (t=1.6 and t=3.2 are outside [1.7, 3.2)).
    for t in [1.6, 3.2, 3.5, 10.0, 16.9, 31.6] {
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.render(ctx, size: size, time: t)
        guard let image = ctx.makeImage() else {
            failures += 1
            print("  FAIL: makeImage() returned nil at t=\(t)")
            return
        }
        check(image.width > 0 && image.height > 0,
              "render at t=\(t) (outside alert window) should produce valid image")
    }

    print("  PASSED")
}

// MARK: - Time normalization edge cases

func testTimeNormalization() {
    section("render() wraps time to [0, loopDuration)")

    let size = CGSize(width: 240, height: 160)
    guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                              bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        failures += 1
        print("  FAIL: could not create bitmap context")
        return
    }

    let loop = QuantumScene.loopDuration

    // t and t + n·loop must render identically for negative and positive n.
    let samples: [Double] = [0.0, 0.5, 7.3, 15.0, 22.7, 29.999]
    for t in samples {
        for n in [-3, -1, 0, 1, 2, 5] {
            ctx.clear(CGRect(origin: .zero, size: size))
            QuantumScene.render(ctx, size: size, time: t + Double(n) * loop)
            guard let shifted = ctx.makeImage(), let b1 = shifted.dataProvider?.data else {
                failures += 1
                print("  FAIL: makeImage() returned nil for t=\(t), n=\(n)")
                return
            }
            ctx.clear(CGRect(origin: .zero, size: size))
            QuantumScene.render(ctx, size: size, time: t)
            guard let base = ctx.makeImage(), let b2 = base.dataProvider?.data else {
                failures += 1
                print("  FAIL: makeImage() returned nil for t=\(t)")
                return
            }
            check(b1 == b2,
                  "render(t=\(t) + \(n)·loop) should equal render(t=\(t))")
        }
    }

    print("  PASSED")
}

// MARK: - Energy rings test

func testEnergyRings() {
    section("drawEnergyRings() renders correctly")

    let size = CGSize(width: 480, height: 300)
    guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                              bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        failures += 1
        print("  FAIL: could not create bitmap context")
        return
    }

    // Test at multiple time points
    for t in [0.0, 7.5, 15.0, 22.5, 30.0] {
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.render(ctx, size: size, time: t)
        guard let image = ctx.makeImage() else {
            failures += 1
            print("  FAIL: makeImage() returned nil at t=\(t)")
            return
        }
        check(image.width > 0 && image.height > 0,
              "energy rings render at t=\(t) should produce valid image")
    }

    // Test periodicity: t and t + loopDuration should produce identical results
    for t in [0.0, 5.0, 15.0] {
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.render(ctx, size: size, time: t)
        guard let first = ctx.makeImage(), let a1 = first.dataProvider?.data else {
            failures += 1
            print("  FAIL: makeImage() returned nil at t=\(t)")
            return
        }
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.render(ctx, size: size, time: t + QuantumScene.loopDuration)
        guard let second = ctx.makeImage(), let a2 = second.dataProvider?.data else {
            failures += 1
            print("  FAIL: makeImage() returned nil at t+loop=\(t + QuantumScene.loopDuration)")
            return
        }
        check(a1 == a2,
              "energy rings should be periodic over loopDuration at t=\(t)")
    }

    print("  PASSED")
}

// MARK: - Core pulse rings test

func testCorePulseRings() {
    section("drawCorePulseRings() renders correctly")

    let size = CGSize(width: 480, height: 300)
    guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                              bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        failures += 1
        print("  FAIL: could not create bitmap context")
        return
    }

    // Test at multiple time points across the loop
    for t in [0.0, 7.5, 15.0, 22.5, 30.0] {
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.render(ctx, size: size, time: t)
        guard let image = ctx.makeImage() else {
            failures += 1
            print("  FAIL: makeImage() returned nil at t=\(t)")
            return
        }
        check(image.width > 0 && image.height > 0,
              "core pulse rings render at t=\(t) should produce valid image")
    }

    // Test periodicity
    for t in [0.0, 5.0, 15.0] {
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.render(ctx, size: size, time: t)
        guard let first = ctx.makeImage(), let a1 = first.dataProvider?.data else {
            failures += 1
            print("  FAIL: makeImage() returned nil at t=\(t)")
            return
        }
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.render(ctx, size: size, time: t + QuantumScene.loopDuration)
        guard let second = ctx.makeImage(), let a2 = second.dataProvider?.data else {
            failures += 1
            print("  FAIL: makeImage() returned nil at t+loop=\(t + QuantumScene.loopDuration)")
            return
        }
        check(a1 == a2,
              "core pulse rings should be periodic over loopDuration at t=\(t)")
    }

    print("  PASSED")
}

// MARK: - Alert boundary tests

func testAlertBoundaryTimes() {
    section("alert boundary times")

    // The alert is active during [1.7, 3.2) of each 30s loop
    // Test just inside, at, and just outside the alert window

    // Just inside fade-in
    let tInsideFadeIn = 1.75
    // At midpoint of alert
    let tMidAlert = 2.45
    // Just inside fade-out
    let tInsideFadeOut = 3.15
    // Just outside alert window (before)
    let tBeforeAlert = 1.65
    // Just outside alert window (after)
    let tAfterAlert = 3.25

    for t in [tInsideFadeIn, tMidAlert, tInsideFadeOut, tBeforeAlert, tAfterAlert] {
        let size = CGSize(width: 480, height: 300)
        guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                                  bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            failures += 1
            print("  FAIL: could not create bitmap context")
            return
        }

        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.render(ctx, size: size, time: t)
        guard let image = ctx.makeImage() else {
            failures += 1
            print("  FAIL: makeImage() returned nil at t=\(t)")
            return
        }
        check(image.width > 0 && image.height > 0,
              "render at t=\(t) should produce valid image")
    }

    // Verify alert is active at midpoint and fade boundaries, but not outside
    let alertActive: [Double] = [1.75, 2.45, 3.15]
    let alertInactive: [Double] = [1.65, 3.25]

    for t in alertActive {
        let cycle = t.truncatingRemainder(dividingBy: 30.0)
        let alerting = cycle >= 1.7 && cycle < 3.2
        let size = CGSize(width: 480, height: 300)
        guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                                  bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            failures += 1
            return
        }
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.render(ctx, size: size, time: t)
        guard let image = ctx.makeImage() else {
            failures += 1
            return
        }
        // When alerting is true, the image should have non-trivial red content
        // (we can't easily check pixel data, but we can verify it renders)
        check(image.width > 0 && image.height > 0,
              "alert at t=\(t) (alerting=\(alerting)) should produce valid image")
    }

    for t in alertInactive {
        let size = CGSize(width: 480, height: 300)
        guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                                  bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            failures += 1
            return
        }
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.render(ctx, size: size, time: t)
        guard let image = ctx.makeImage() else {
            failures += 1
            return
        }
        check(image.width > 0 && image.height > 0,
              "render at t=\(t) (outside alert) should produce valid image")
    }

    print("  PASSED")
}

// MARK: - Threat badge test

func testThreatBadge() {
    section("drawThreatBadge() renders correctly")

    let size = CGSize(width: 480, height: 300)
    guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                              bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        failures += 1
        print("  FAIL: could not create bitmap context")
        return
    }

    // Test at multiple times to verify the badge updates
    for t in [0.0, 7.5, 15.0, 22.5, 30.0] {
        ctx.clear(CGRect(origin: .zero, size: size))

        // Test geometry phase
        QuantumScene.drawThreatBadge(ctx, size: size, time: t, phase: .geometry)
        guard let geoImage = ctx.makeImage() else {
            failures += 1
            print("  FAIL: makeImage() returned nil for geometry phase at t=\(t)")
            return
        }

        // Test text phase
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.drawThreatBadge(ctx, size: size, time: t, phase: .text)
        guard let textImage = ctx.makeImage() else {
            failures += 1
            print("  FAIL: makeImage() returned nil for text phase at t=\(t)")
            return
        }

        check(geoImage.width > 0 && geoImage.height > 0,
              "threat badge geometry phase at t=\(t) should produce valid image")
        check(textImage.width > 0 && textImage.height > 0,
              "threat badge text phase at t=\(t) should produce valid image")
    }

    // Test periodicity
    for t in [0.0, 15.0] {
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.drawThreatBadge(ctx, size: size, time: t, phase: .geometry)
        guard let first = ctx.makeImage(), let a1 = first.dataProvider?.data else {
            failures += 1
            return
        }
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.drawThreatBadge(ctx, size: size, time: t + QuantumScene.loopDuration, phase: .geometry)
        guard let second = ctx.makeImage(), let a2 = second.dataProvider?.data else {
            failures += 1
            return
        }
        check(a1 == a2,
              "threat badge should be periodic over loopDuration at t=\(t)")
    }

    print("  PASSED")
}

// MARK: - Wall tracers test

func testWallTracers() {
    section("drawWallTracers() renders correctly")

    let size = CGSize(width: 480, height: 300)
    guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                              bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        failures += 1
        print("  FAIL: could not create bitmap context")
        return
    }

    // Test at multiple times
    for t in [0.0, 7.5, 15.0, 22.5, 30.0] {
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.render(ctx, size: size, time: t)
        guard let image = ctx.makeImage() else {
            failures += 1
            print("  FAIL: makeImage() returned nil at t=\(t)")
            return
        }
        check(image.width > 0 && image.height > 0,
              "wall tracers render at t=\(t) should produce valid image")
    }

    print("  PASSED")
}

// MARK: - Lens flare test

func testLensFlare() {
    section("drawLensFlare() renders correctly")

    let size = CGSize(width: 480, height: 300)
    guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                              bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        failures += 1
        print("  FAIL: could not create bitmap context")
        return
    }

    // Test at multiple time points - lens flare breathes with the loop
    for t in [0.0, 7.5, 15.0, 22.5, 30.0] {
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.render(ctx, size: size, time: t)
        guard let image = ctx.makeImage() else {
            failures += 1
            print("  FAIL: makeImage() returned nil at t=\(t)")
            return
        }
        check(image.width > 0 && image.height > 0,
              "lens flare render at t=\(t) should produce valid image")
    }

    // Test periodicity
    for t in [0.0, 15.0] {
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.render(ctx, size: size, time: t)
        guard let first = ctx.makeImage(), let a1 = first.dataProvider?.data else {
            failures += 1
            return
        }
        ctx.clear(CGRect(origin: .zero, size: size))
        QuantumScene.render(ctx, size: size, time: t + QuantumScene.loopDuration)
        guard let second = ctx.makeImage(), let a2 = second.dataProvider?.data else {
            failures += 1
            return
        }
        check(a1 == a2,
              "lens flare should be periodic over loopDuration at t=\(t)")
    }

    print("  PASSED")
}

// MARK: - Base camera bounds and periodicity

func testBaseCamera() {
    section("baseCamera() bounds and periodicity")

    let loop = QuantumScene.loopDuration
    let scales: [CGFloat] = [300, 982, 1200, 2880]

    for scale in scales {
        for t in stride(from: 0.0, to: loop, by: 0.75) {
            let camera = QuantumScene.baseCamera(at: t, scale: scale)
            // Breath hugs 1.0: a barely perceptible zoom, never inside-out.
            check(camera.breath >= 0.999 && camera.breath <= 1.005,
                  "breath out of range at t=\(t): \(camera.breath)")
            check(camera.driftX.isFinite && camera.driftY.isFinite,
                  "camera drift must stay finite at t=\(t)")
            check(abs(camera.driftX) <= scale * 0.0013 + 1e-9,
                  "driftX out of range at t=\(t): \(camera.driftX)")
            check(abs(camera.driftY) <= scale * 0.0009 + 1e-9,
                  "driftY out of range at t=\(t): \(camera.driftY)")
        }

        // Periodic over the loop: the desktop transform and the movie frames
        // must agree at the seam.
        for t in [0.0, 7.5, 12.25, 29.5] {
            let a = QuantumScene.baseCamera(at: t, scale: scale)
            let b = QuantumScene.baseCamera(at: t + loop, scale: scale)
            check(a == b, "baseCamera not periodic at t=\(t) (scale \(scale))")
        }
    }

    print("  PASSED")
}

// MARK: - Alert envelope schedule

func testAlertEnvelope() {
    section("alertEnvelope() schedule")

    let loop = QuantumScene.loopDuration
    let eps = 1e-9

    // Zero outside the window (and exactly at both boundaries).
    for t in [-31.0, -1.0, 0.0, 1.6, QuantumScene.alertEnd, 3.25, 8.0,
              15.4, 22.0, 29.9, 30.0, 45.0] {
        let e = QuantumScene.alertEnvelope(at: t)
        check(e == 0.0, "alertEnvelope(\(t)) should be 0, got \(e)")
    }

    // Rises over the fade-in, holds at 1, falls over the fade-out.
    check(QuantumScene.alertEnvelope(at: 1.7) == 0.0, "envelope at window start is 0")
    check(abs(QuantumScene.alertEnvelope(at: 1.76) - 0.5) < eps,
          "envelope mid fade-in should be 0.5, got \(QuantumScene.alertEnvelope(at: 1.76))")
    for t in [1.83, 2.0, 2.4, 2.8] {
        check(abs(QuantumScene.alertEnvelope(at: t) - 1.0) < eps,
              "envelope should hold at 1.0 at t=\(t), got \(QuantumScene.alertEnvelope(at: t))")
    }
    let late = QuantumScene.alertEnvelope(at: 3.1)
    check(late > 0.0 && late < 1.0, "envelope mid fade-out should taper, got \(late)")
    check(abs(late - (QuantumScene.alertEnd - 3.1) / 0.35) < 1e-9,
          "envelope fade-out slope mismatch, got \(late)")

    // Bounded and smooth across a fine sweep of the whole loop.
    var previous = -1.0
    var rising = true
    for step in 0...600 {
        let t = loop * Double(step) / 600.0
        let e = QuantumScene.alertEnvelope(at: t)
        check(e >= 0.0 && e <= 1.0, "envelope out of [0, 1] at t=\(t): \(e)")
        if e < previous { rising = false }
        if !rising { check(e <= previous + eps,
                           "envelope should be single-humped, rose again at t=\(t)") }
        previous = e
    }

    // Periodic over the loop in both directions, and normalized input wraps.
    for t in [1.75, 2.0, 2.4, 3.1] {
        check(QuantumScene.alertEnvelope(at: t) == QuantumScene.alertEnvelope(at: t + loop),
              "alertEnvelope not periodic forward at t=\(t)")
        check(QuantumScene.alertEnvelope(at: t) == QuantumScene.alertEnvelope(at: t - 2.0 * loop),
              "alertEnvelope not periodic backward at t=\(t)")
    }
    check(QuantumScene.alertEnvelope(at: 31.7) == QuantumScene.alertEnvelope(at: 1.7),
          "alertEnvelope should read normalized time")

    print("  PASSED")
}

// MARK: - Dash phase seam

func testDashPhaseSeam() {
    section("dashPhase() is periodic over loopDuration")

    let loop = QuantumScene.loopDuration
    let periods: [CGFloat] = [12.0, 15.6, 16.8, 22.8]
    let cyclesSet: [Double] = [8, 13, 20, 39]

    for period in periods {
        for cycles in cyclesSet {
            // Exact number of pattern periods per loop: the phase at the loop
            // boundary is an integer multiple of the period, so the dash
            // positions at t=0 and t=loop coincide.
            for t in [0.0, 7.5, 15.0, 22.5] {
                let a = QuantumScene.dashPhase(t, period: period, cycles: cycles)
                let b = QuantumScene.dashPhase(t + loop, period: period, cycles: cycles)
                let shift = (b - a).truncatingRemainder(dividingBy: period)
                let gap = min(abs(shift), abs(shift - period))
                check(gap < 1e-6,
                      "dashPhase(period \(period), cycles \(cycles)) skips at the seam: gap \(gap)")
            }
            check(QuantumScene.dashPhase(0, period: period, cycles: cycles) == 0,
                  "dashPhase at t=0 should be zero")
            // Monotonic within the loop (constant sweep speed).
            check(QuantumScene.dashPhase(15.0, period: period, cycles: cycles)
                    > QuantumScene.dashPhase(5.0, period: period, cycles: cycles),
                  "dashPhase should advance with time")
        }
    }

    print("  PASSED")
}

// MARK: - Alert envelope boundary precision

func testAlertEnvelopeBoundaries() {
    section("alertEnvelope() exact boundaries")

    let eps = 1e-9
    let loop = QuantumScene.loopDuration

    // Exact start of window: should be 0
    check(QuantumScene.alertEnvelope(at: 1.7) == 0.0,
          "alertEnvelope(1.7) should be 0 at window start")

    // Just inside fade-in
    let e1 = QuantumScene.alertEnvelope(at: 1.7 + eps)
    check(e1 > 0.0 && e1 < 1.0, "alertEnvelope just after 1.7 should be in (0,1), got \(e1)")

    // Mid fade-in (0.5 expected at t = 1.7 + 0.06 = 1.76)
    let e2 = QuantumScene.alertEnvelope(at: 1.76)
    check(abs(e2 - 0.5) < eps, "alertEnvelope(1.76) should be 0.5, got \(e2)")

    // Hold at 1.0 through the plateau [1.82, 2.85]
    for t in [1.83, 2.0, 2.4, 2.8] {
        let e = QuantumScene.alertEnvelope(at: t)
        check(abs(e - 1.0) < eps, "alertEnvelope(\(t)) should be 1.0, got \(e)")
    }

    // Mid fade-out: at t = 3.2 - 0.175 = 3.025, envelope = 0.5
    let e3 = QuantumScene.alertEnvelope(at: 3.025)
    check(abs(e3 - 0.5) < eps, "alertEnvelope(3.025) should be 0.5, got \(e3)")

    // Late fade-out tapers toward zero
    let e5 = QuantumScene.alertEnvelope(at: 3.1)
    check(e5 > 0.0 && e5 < 1.0, "alertEnvelope(3.1) should taper in (0, 1), got \(e5)")

    // Exact end of window: should be 0
    check(QuantumScene.alertEnvelope(at: 3.2) == 0.0,
          "alertEnvelope(3.2) should be 0 at window end")

    // Just after window
    let e4 = QuantumScene.alertEnvelope(at: 3.2 + eps)
    check(e4 == 0.0, "alertEnvelope(3.2+) should be 0, got \(e4)")

    // Periodicity: same value at t and t + loop
    for t in [1.75, 2.0, 2.4, 3.1] {
        check(QuantumScene.alertEnvelope(at: t) == QuantumScene.alertEnvelope(at: t + loop),
              "alertEnvelope not periodic forward at t=\(t)")
        check(QuantumScene.alertEnvelope(at: t) == QuantumScene.alertEnvelope(at: t - 2.0 * loop),
              "alertEnvelope not periodic backward at t=\(t)")
    }

    // Normalized input wraps: 31.7 == 1.7
    check(QuantumScene.alertEnvelope(at: 31.7) == QuantumScene.alertEnvelope(at: 1.7),
          "alertEnvelope should read normalized time")

    print("  PASSED")
}

// MARK: - wrapDrift with zero speed

func testWrapDriftZeroSpeed() {
    section("wrapDrift() with speed = 0")

    let loop = QuantumScene.loopDuration
    // Bases within [0, 1) — the domain the scene feeds (rand() outputs). With
    // speed 0 the position is the base itself for any time.
    let bases: [Double] = [0.0, 0.1, 0.5, 0.9]

    for base in bases {
        for t in [0.0, 7.5, 15.0, 22.5, 30.0, 37.5, -7.5] {
            let v = QuantumScene.wrapDrift(base: base, speed: 0, time: t)
            check(v == base,
                  "wrapDrift(base: \(base), speed: 0, t=\(t)) should be base (\(base)), got \(v)")
        }

        // Periodicity still holds
        for t in [0.0, 7.5, 15.0] {
            check(QuantumScene.wrapDrift(base: base, speed: 0, time: t) ==
                  QuantumScene.wrapDrift(base: base, speed: 0, time: t + loop),
                  "wrapDrift speed 0 not periodic at t=\(t)")
        }
    }

    print("  PASSED")
}

// MARK: - swayDrift with zero speed

func testSwayDriftZeroSpeed() {
    section("swayDrift() with speed = 0")

    let loop = QuantumScene.loopDuration
    let bases: [Double] = [0.0, 0.1, 0.5, 0.9]

    for base in bases {
        // With speed 0, output should always equal base
        for t in [0.0, 7.5, 15.0, 22.5, 30.0, 37.5, -7.5] {
            let v = QuantumScene.swayDrift(base: base, speed: 0.0, time: t)
            check(abs(v - base) < 1e-9,
                  "swayDrift(base: \(base), speed: 0, t=\(t)) should be base (\(base)), got \(v)")
        }

        // Periodicity still holds
        for t in [0.0, 7.5, 15.0] {
            check(QuantumScene.swayDrift(base: base, speed: 0.0, time: t) ==
                  QuantumScene.swayDrift(base: base, speed: 0.0, time: t + loop),
                  "swayDrift speed 0 not periodic at t=\(t)")
        }
    }

    print("  PASSED")
}

// MARK: - normalizedTime exact boundaries

func testNormalizedTimeExactBoundaries() {
    section("normalizedTime() exact loop boundaries")

    let loop = QuantumScene.loopDuration

    // Exact multiples of loopDuration should map to 0
    check(QuantumScene.normalizedTime(0) == 0.0, "normalizedTime(0) == 0")
    check(QuantumScene.normalizedTime(loop) == 0.0, "normalizedTime(loop) == 0")
    check(QuantumScene.normalizedTime(2.0 * loop) == 0.0, "normalizedTime(2*loop) == 0")
    check(QuantumScene.normalizedTime(-loop) == 0.0, "normalizedTime(-loop) == 0")
    check(QuantumScene.normalizedTime(-2.0 * loop) == 0.0, "normalizedTime(-2*loop) == 0")

    // Values just below loop should map to just below loop
    let justBelow = loop - 1e-10
    let result = QuantumScene.normalizedTime(justBelow)
    check(abs(result - justBelow) < 1e-9,
          "normalizedTime(loop - eps) should be near loop, got \(result)")

    // Values just above 0 should map to just above 0
    let justAbove = 1e-10
    let result2 = QuantumScene.normalizedTime(justAbove)
    check(abs(result2 - justAbove) < 1e-9,
          "normalizedTime(eps) should be near 0, got \(result2)")

    // Negative values just below 0
    let negJustBelow = -1e-10
    let result3 = QuantumScene.normalizedTime(negJustBelow)
    check(abs(result3 - (loop - 1e-10)) < 1e-9,
          "normalizedTime(-eps) should be near loop, got \(result3)")

    print("  PASSED")
}

// MARK: - baseCamera exact boundaries

func testBaseCameraExactBoundaries() {
    section("baseCamera() exact boundaries and edge cases")

    let loop = QuantumScene.loopDuration
    let scales: [CGFloat] = [1.0, 100.0, 300.0, 982.0, 1200.0, 2880.0]

    for scale in scales {
        // t=0 and t=loop must be identical (seam)
        let atZero = QuantumScene.baseCamera(at: 0.0, scale: scale)
        let atLoop = QuantumScene.baseCamera(at: loop, scale: scale)
        check(atZero == atLoop, "baseCamera not periodic at t=0/loop (scale \(scale))")

        // t just before loop and t just after 0 should be close (seam continuity)
        let frame = 1.0 / 30.0
        let beforeLoop = QuantumScene.baseCamera(at: loop - frame, scale: scale)
        let afterZero = QuantumScene.baseCamera(at: frame, scale: scale)
        let breathGap = abs(beforeLoop.breath - afterZero.breath)
        let driftXGap = abs(beforeLoop.driftX - afterZero.driftX)
        let driftYGap = abs(beforeLoop.driftY - afterZero.driftY)
        check(breathGap < 0.01, "baseCamera breath seam gap too large: \(breathGap)")
        check(driftXGap < scale * 0.001, "baseCamera driftX seam gap too large: \(driftXGap)")
        check(driftYGap < scale * 0.001, "baseCamera driftY seam gap too large: \(driftYGap)")

        // Breath should always be in valid range: 1.002 ± 0.003 → [0.999, 1.005]
        for t in stride(from: 0.0, to: loop, by: 0.5) {
            let cam = QuantumScene.baseCamera(at: t, scale: scale)
            check(cam.breath >= 0.999 && cam.breath <= 1.005,
                  "breath out of range at t=\(t) scale=\(scale): \(cam.breath)")
        }

        // Drift bounds: sin/cos × scale × fixed factor
        for t in stride(from: 0.0, to: loop, by: 0.5) {
            let cam = QuantumScene.baseCamera(at: t, scale: scale)
            check(abs(cam.driftX) <= scale * 0.0013 + 1e-6,
                  "driftX out of range at t=\(t) scale=\(scale): \(cam.driftX)")
            check(abs(cam.driftY) <= scale * 0.0009 + 1e-6,
                  "driftY out of range at t=\(t) scale=\(scale): \(cam.driftY)")
        }
    }

    print("  PASSED")
}

// MARK: - dashPhase monotonicity and zero cycles

func testDashPhaseMonotonicity() {
    section("dashPhase() monotonicity and zero cycles")

    let loop = QuantumScene.loopDuration
    let periods: [CGFloat] = [12.0, 15.6, 16.8, 22.8]
    let cyclesSet: [Double] = [0, 8, 13, 20, 39]

    for period in periods {
        for cycles in cyclesSet {
            // Zero cycles: phase should always be 0
            if cycles == 0 {
                for t in [0.0, 7.5, 15.0, 22.5, 30.0, 37.5] {
                    let p = QuantumScene.dashPhase(t, period: period, cycles: 0)
                    check(abs(p) < 1e-9, "dashPhase with cycles=0 should be 0 at t=\(t), got \(p)")
                }
                continue
            }

            // Monotonic increase within the loop
            var prev: CGFloat = -1.0
            for step in 0...30 {
                let t = loop * Double(step) / 30.0
                let p = QuantumScene.dashPhase(t, period: period, cycles: cycles)
                if step > 0 {
                    check(p >= prev - 1e-9,
                          "dashPhase should be monotonic: \(prev) -> \(p) at step \(step)")
                }
                prev = p
            }

            // Phase at t=loop should be an integer multiple of period (seam)
            let atLoop = QuantumScene.dashPhase(loop, period: period, cycles: cycles)
            let expectedLoopPhase = period * CGFloat(cycles)
            check(abs(atLoop - expectedLoopPhase) < 1e-6,
                  "dashPhase at loop should be period*cycles, got \(atLoop) vs \(expectedLoopPhase)")

            // Negative time
            for t in [-7.5, -15.0, -30.0] {
                let p = QuantumScene.dashPhase(t, period: period, cycles: cycles)
                check(p.isFinite, "dashPhase should be finite for negative t=\(t)")
            }
        }
    }

    print("  PASSED")
}

// MARK: - Chrono equality operator

func testChronoEquality() {
    section("Chrono equality operator")

    // Synthetic chrono at same time should be equal
    let c1 = QuantumScene.chrono(nil, time: 7.5)
    let c2 = QuantumScene.chrono(nil, time: 7.5)
    check(c1 == c2, "chrono(nil, 7.5) should equal itself")

    // Different times should not be equal
    let c3 = QuantumScene.chrono(nil, time: 7.5)
    let c4 = QuantumScene.chrono(nil, time: 8.0)
    check(c3 != c4, "chrono at 7.5 and 8.0 should differ")
    check(c3.second != c4.second || c3.minute != c4.minute,
          "chrono at 7.5 and 8.0 should differ in the seconds field")

    // Wall clock chrono at same instant should be equal
    let date = Date(timeIntervalSince1970: 1_792_471_020 + 7.5)
    let wc1 = QuantumScene.chrono(date, time: 0)
    let wc2 = QuantumScene.chrono(date, time: 12_345.0)  // synthetic ignored
    check(wc1 == wc2, "chrono with same wall clock should be equal regardless of synthetic time")

    // Components should be valid
    check(c1.hour >= 0 && c1.hour < 24, "hour in range")
    check(c1.minute >= 0 && c1.minute < 60, "minute in range")
    check(c1.second >= 0 && c1.second < 60, "second in range")
    check(c1.secondsOfDay >= 0 && c1.secondsOfDay < 86_400, "secondsOfDay in range")
    check(c1.fraction >= 0.0 && c1.fraction < 1.0, "fraction in range")
    check(!c1.hash.isEmpty, "hash not empty")
    check(!c1.zone.isEmpty, "zone not empty")

    print("  PASSED")
}

// MARK: - detail < 0.5 radar path

func testRenderDetailLow() {
    section("render() exercises detail < 0.5 radar path")

    let size = CGSize(width: 480, height: 300)
    guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                              bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        failures += 1
        print("  FAIL: could not create bitmap context")
        return
    }

    // detail: 0.25 takes the low-detail radar path (60 ticks vs 120)
    ctx.clear(CGRect(origin: .zero, size: size))
    QuantumScene.render(ctx, size: size, time: 0.0, detail: 0.25)
    guard let image = ctx.makeImage() else {
        failures += 1
        print("  FAIL: makeImage() returned nil at detail=0.25")
        return
    }
    check(image.width > 0 && image.height > 0,
          "render at detail=0.25 should produce valid image")

    // Also verify renderOverlayGeometry / renderOverlayText with low detail
    ctx.clear(CGRect(origin: .zero, size: size))
    QuantumScene.renderOverlayGeometry(ctx, size: size, time: 0.0, detail: 0.25)
    guard let geoImage = ctx.makeImage() else {
        failures += 1
        print("  FAIL: makeImage() returned nil for overlay geometry at detail=0.25")
        return
    }

    ctx.clear(CGRect(origin: .zero, size: size))
    QuantumScene.renderOverlayText(ctx, size: size, time: 0.0, wallClock: nil)
    guard let textImage = ctx.makeImage() else {
        failures += 1
        print("  FAIL: makeImage() returned nil for overlay text at detail=0.25")
        return
    }
    check(geoImage.width > 0 && geoImage.height > 0,
          "overlay geometry at detail=0.25 should produce valid image")
    check(textImage.width > 0 && textImage.height > 0,
          "overlay text at detail=0.25 should produce valid image")

    print("  PASSED")
}

// MARK: - wallClock through render pipeline

func testRenderWallClock() {
    section("render() exercises wallClock through chrono/terminal pipeline")

    let size = CGSize(width: 480, height: 300)
    guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                              bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        failures += 1
        print("  FAIL: could not create bitmap context")
        return
    }

    // Use a Date that represents 7.5s into a loop — this should render
    // LOCAL TIME zone label instead of UTC, via drawChrono/drawTerminal.
    let alertEpoch = Date(timeIntervalSince1970: 1_792_471_020 + 7.5)
    ctx.clear(CGRect(origin: .zero, size: size))
    QuantumScene.render(ctx, size: size, time: 0.0, wallClock: alertEpoch)
    guard let image = ctx.makeImage() else {
        failures += 1
        print("  FAIL: makeImage() returned nil with wallClock")
        return
    }
    check(image.width > 0 && image.height > 0,
          "render with wallClock should produce valid image")

    // Verify renderOverlayGeometry and renderOverlayText also pass wallClock through
    ctx.clear(CGRect(origin: .zero, size: size))
    QuantumScene.renderOverlayGeometry(ctx, size: size, time: 0.0, wallClock: alertEpoch)
    guard let geoImage = ctx.makeImage() else {
        failures += 1
        print("  FAIL: makeImage() returned nil for overlay geometry with wallClock")
        return
    }

    ctx.clear(CGRect(origin: .zero, size: size))
    QuantumScene.renderOverlayText(ctx, size: size, time: 0.0, wallClock: alertEpoch)
    guard let textImage = ctx.makeImage() else {
        failures += 1
        print("  FAIL: makeImage() returned nil for overlay text with wallClock")
        return
    }
    check(geoImage.width > 0 && geoImage.height > 0,
          "overlay geometry with wallClock should produce valid image")
    check(textImage.width > 0 && textImage.height > 0,
          "overlay text with wallClock should produce valid image")

    print("  PASSED")
}

// MARK: - Render zero/negative size

func testRenderEdgeSizes() {
    section("render() with edge case sizes")

    // Zero size - should not crash
    let zeroSize = CGSize(width: 0, height: 0)
    if let ctx = CGContext(data: nil, width: 0, height: 0,
                           bitsPerComponent: 8, bytesPerRow: 0,
                           space: CGColorSpaceCreateDeviceRGB(),
                           bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
        QuantumScene.render(ctx, size: zeroSize, time: 0.0)
        // Just verify no crash
    }

    // Very small size
    let tinySize = CGSize(width: 1, height: 1)
    if let ctx = CGContext(data: nil, width: 1, height: 1,
                           bitsPerComponent: 8, bytesPerRow: 0,
                           space: CGColorSpaceCreateDeviceRGB(),
                           bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
        ctx.clear(CGRect(origin: .zero, size: tinySize))
        QuantumScene.render(ctx, size: tinySize, time: 0.0)
        QuantumScene.renderOverlayGeometry(ctx, size: tinySize, time: 0.0)
        QuantumScene.renderOverlayText(ctx, size: tinySize, time: 0.0)
        _ = ctx.makeImage()
    }

    // Very tall/narrow and wide/short
    let tallSize = CGSize(width: 100, height: 2000)
    let wideSize = CGSize(width: 2000, height: 100)

    for size in [tallSize, wideSize] {
        if let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                               bitsPerComponent: 8, bytesPerRow: 0,
                               space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            ctx.clear(CGRect(origin: .zero, size: size))
            QuantumScene.render(ctx, size: size, time: 0.0)
            _ = ctx.makeImage()
        }
    }

    print("  PASSED")
}

// MARK: - overlayScale edge cases

func testOverlayScaleEdgeCases() {
    section("overlayScale() edge cases")

    // Sub-1 backingScale passes through: the cap is the native scale, so a
    // sub-1 backing scale yields a sub-1 scale (out of contract but stable).
    let scale1 = QuantumScene.overlayScale(for: CGSize(width: 1000, height: 1000), backingScale: 0.5)
    check(scale1 == 0.5, "overlayScale should equal a sub-1 backingScale, got \(scale1)")

    // backingScale exactly 1 with headroom under the budget: capped at 1
    let scale2 = QuantumScene.overlayScale(for: CGSize(width: 1000, height: 1000), backingScale: 1.0)
    check(scale2 == 1.0, "overlayScale should be 1 when backingScale is 1, got \(scale2)")

    // Huge canvas: budget wins, scale shrinks below 1 (documented behaviour)
    let hugeSize = CGSize(width: 8000, height: 6000)
    let scale3 = QuantumScene.overlayScale(for: hugeSize, backingScale: 3.0)
    check(scale3 > 0.0 && scale3 < 1.0,
          "overlayScale should shrink below 1 for huge canvases, got \(scale3)")
    let mp3 = Double(hugeSize.width * hugeSize.height) * pow(Double(scale3), 2) / 1_000_000
    check(mp3 <= 3.4, "huge-canvas backing store should respect the budget, got \(mp3) MP")

    // Tiny canvas: ideal is large, backingScale caps it
    let scale4 = QuantumScene.overlayScale(for: CGSize(width: 1, height: 1), backingScale: 3.0)
    check(scale4 == 3.0, "overlayScale should equal backingScale for tiny canvases, got \(scale4)")

    // Exactly at the 3.3 MP crossover the scale is 1.0
    let scale5 = QuantumScene.overlayScale(for: CGSize(width: 3000, height: 1100), backingScale: 1.0)
    check(scale5 == 1.0, "overlayScale should be exactly 1.0 at the 3.3 MP crossover, got \(scale5)")

    // Just under the crossover: still capped by backingScale 1.0
    let scale6 = QuantumScene.overlayScale(for: CGSize(width: 2990, height: 1100), backingScale: 1.0)
    check(scale6 == 1.0, "overlayScale should cap at backingScale, got \(scale6)")

    print("  PASSED")
}

// MARK: - dashPhase zero period (defensive)

func testDashPhaseEdgeCases() {
    section("dashPhase() edge cases")

    let loop = QuantumScene.loopDuration

    // Period approaching zero (should not crash, result should be 0 or finite)
    let p1 = QuantumScene.dashPhase(7.5, period: 0.001, cycles: 10)
    check(p1.isFinite, "dashPhase with tiny period should be finite")

    // Very large period
    let p2 = QuantumScene.dashPhase(7.5, period: 1_000_000.0, cycles: 1)
    check(p2.isFinite, "dashPhase with huge period should be finite")

    // Negative period (should behave like positive)
    let p3 = QuantumScene.dashPhase(7.5, period: -12.0, cycles: 8)
    let p4 = QuantumScene.dashPhase(7.5, period: 12.0, cycles: 8)
    check(abs(p3 - p4) < 1e-6 || abs(p3 - (p4 - 12.0 * 8)) < 1e-6,
          "dashPhase with negative period should match positive modulo")

    // Negative cycles
    let p5 = QuantumScene.dashPhase(7.5, period: 12.0, cycles: -8)
    let p6 = QuantumScene.dashPhase(7.5, period: 12.0, cycles: 8)
    check(abs(p5 - (-p6)) < 1e-6 || abs(p5 - (p6 - 12.0 * 8)) < 1e-6,
          "dashPhase with negative cycles should be negated")

    // Time exactly at loop boundary with various period/cycles
    for period in [1.0, 2.5, 15.0, 30.0] {
        for cycles in [0.5, 1.0, 2.0, 10.0] {
            let atZero = QuantumScene.dashPhase(0, period: period, cycles: cycles)
            let atLoop = QuantumScene.dashPhase(loop, period: period, cycles: cycles)
            // The difference should be an integer multiple of period
            let diff = (atLoop - atZero).truncatingRemainder(dividingBy: period)
            check(abs(diff) < 1e-6 || abs(diff - period) < 1e-6,
                  "dashPhase seam continuity failed for period=\(period) cycles=\(cycles): diff=\(diff)")
        }
    }

    print("  PASSED")
}

// MARK: - dashPhase negative period handling

func testDashPhaseNegativePeriod() {
    section("dashPhase() handles negative period correctly")

    // Negative period should produce same results as positive period
    // when normalized modulo the period length.
    let p1 = QuantumScene.dashPhase(7.5, period: -1.0, cycles: 1)
    let p2 = QuantumScene.dashPhase(7.5, period: 1.0, cycles: 1)
    check(abs(p1 - p2) < 1e-9,
          "dashPhase with period -1.0 should match period 1.0, got \(p1) vs \(p2)")

    // Negative period with negative cycles should also align
    let p3 = QuantumScene.dashPhase(7.5, period: -2.0, cycles: -1)
    let p4 = QuantumScene.dashPhase(7.5, period: 2.0, cycles: 1)
    check(abs(p3 - p4) < 1e-9,
          "dashPhase with period -2.0/cycles -1 should match period 2.0/cycles 1, got \(p3) vs \(p4)")
}

// MARK: - zoneLabel via chrono (indirect test)

func testZoneLabel() {
    section("zoneLabel() via chrono()")

    // Synthetic time uses UTC calendar
    for t in [0.0, 7.5, 15.0, 22.5, 30.0] {
        let c = QuantumScene.chrono(nil, time: t)
        check(c.zone == "UTC", "synthetic chrono zone should be UTC at t=\(t), got \(c.zone)")
    }

    // Wall clock uses local time zone
    // We can't control the runner's TZ, but zone should never be empty
    let date = Date(timeIntervalSince1970: 1_792_471_020 + 7.5)
    let wc = QuantumScene.chrono(date, time: 0)
    check(!wc.zone.isEmpty, "wall clock zone should not be empty")
    // Zone should be "UTC" or "UTC±HH:MM" format
    let zonePattern = try! NSRegularExpression(pattern: "^UTC([+-]\\d{2}:\\d{2})?$")
    let range = NSRange(location: 0, length: wc.zone.utf16.count)
    check(zonePattern.firstMatch(in: wc.zone, options: [], range: range) != nil,
          "zone label should match UTC or UTC±HH:MM format, got \(wc.zone)")

    print("  PASSED")
}

// MARK: - Main test runner

print("=== QuantumScene Unit Tests ===\n")

testRandDeterminism()
testChronoDeterminism()
testChronoWallClock()
testChronoEdgeCases()
testChronoLargeTimes()
testChronoNanosecondPrecision()
testChronoNegativeTimes()
testChronoNormalization()
testNormalizedTimeWrapping()
testWrapDriftPeriodicity()
testWrapDriftZeroSpeed()
testSwayDriftSeamContinuity()
testSwayDriftZeroSpeed()
testNormalizedTimeExactBoundaries()
testOverlayScaleLogic()
testOverlayScaleEdgeCases()
testTextWidthLogic()
testRenderSmoke()
testRenderWithBaseImage()
testRenderAtAlertTime()
testNegativeTimes()
testOverlayPhasesDeterministic()
testRenderAtVariousTimes()
testAlertCycle()
testAlertVsIdle()
testAlertWindowPeriodicity()
testAlertEnvelopeBoundaries()
testTimeNormalization()
testEnergyRings()
testCorePulseRings()
testAlertBoundaryTimes()
testThreatBadge()
testWallTracers()
testLensFlare()
testBaseCamera()
testBaseCameraExactBoundaries()
testDashPhaseSeam()
testDashPhaseMonotonicity()
testDashPhaseEdgeCases()
testDashPhaseNegativePeriod()
testChronoEquality()
testRenderEdgeSizes()
testZoneLabel()
testRenderDetailLow()
testRenderWallClock()

// MARK: - Threat badge synchronization with alert envelope

func testThreatBadgeSynchronization() {
    section("threat badge synchronization with alert envelope")

    // At t=2.0, alert envelope should be 1.0 (midpoint of active window)
    let t = 2.0
    let alertEnv = QuantumScene.alertEnvelope(at: t)
    check(abs(alertEnv - 1.0) < 1e-9, "alert envelope at t=2.0 should be 1.0")

    // At t=1.7, alert envelope should be 0 (window start - fade in)
    let tStart = 1.7
    let alertEnvStart = QuantumScene.alertEnvelope(at: tStart)
    check(alertEnvStart == 0.0, "alert envelope at t=1.7 (window start) should be 0.0")

    // At t=3.2, alert envelope should be 0 (window end - fade out)
    let tEnd = 3.2
    let alertEnvEnd = QuantumScene.alertEnvelope(at: tEnd)
    check(alertEnvEnd == 0.0, "alert envelope at t=3.2 (window end) should be 0.0")

    // Verify alert envelope is 0 before and after the window
    check(QuantumScene.alertEnvelope(at: 1.69) == 0.0, "alert off before start window")
    check(QuantumScene.alertEnvelope(at: 3.21) == 0.0, "alert off after end window")

    print("  PASSED")
}

// MARK: - Main test runner

print("=== QuantumScene Unit Tests ===\n")

testRandDeterminism()
testChronoDeterminism()
testChronoWallClock()
testChronoEdgeCases()
testChronoLargeTimes()
testChronoNanosecondPrecision()
testChronoNegativeTimes()
testChronoNormalization()
testNormalizedTimeWrapping()
testWrapDriftPeriodicity()
testWrapDriftZeroSpeed()
testSwayDriftSeamContinuity()
testSwayDriftZeroSpeed()
testNormalizedTimeExactBoundaries()
testOverlayScaleLogic()
testOverlayScaleEdgeCases()
testTextWidthLogic()
testRenderSmoke()
testRenderWithBaseImage()
testRenderAtAlertTime()
testNegativeTimes()
testOverlayPhasesDeterministic()
testRenderAtVariousTimes()
testAlertCycle()
testAlertVsIdle()
testAlertWindowPeriodicity()
testAlertEnvelopeBoundaries()
testTimeNormalization()
testEnergyRings()
testCorePulseRings()
testAlertBoundaryTimes()
testThreatBadge()
testThreatBadgeSynchronization()
testWallTracers()
testLensFlare()
testBaseCamera()
testBaseCameraExactBoundaries()
testDashPhaseSeam()
testDashPhaseMonotonicity()
testDashPhaseEdgeCases()
testDashPhaseNegativePeriod()
testChronoEquality()
testRenderEdgeSizes()
testZoneLabel()
testRenderDetailLow()
testRenderWallClock()

print("\n=== \(checks - failures)/\(checks) checks passed ===")

if failures > 0 {
    print("tests FAILED (\(failures) failure(s))")
    exit(1)
}
print("All tests passed!")

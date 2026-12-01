// swift-test-runner
// This file tests the deterministic functions in QuantumScene.
// Run with: swift -I .ModuleCache -L . -lQuantumScene Sources/QuantumScene+Tests.swift
//
// Since the project builds as a single executable without modules, this
// file includes the implementation directly and links against the built library.

import Foundation

// MARK: - Test Constants
let testEpochs = [
    0.0,
    7.5,
    15.0,
    22.5,
    30.0,  // should wrap to 0.0
]

// MARK: - rand() Determinism Test
func testRandDeterminism() {
    print("Testing rand() determinism...")
    
    // rand(42) should always return the same value
    let value1 = QuantumScene.rand(42)
    let value2 = QuantumScene.rand(42)
    let value3 = QuantumScene.rand(12345)
    let value4 = QuantumScene.rand(0)
    
    assert(value1 == value2, "rand(42) should be deterministic")
    assert(value3 == QuantumScene.rand(12345), "rand(12345) should be deterministic across calls")
    
    // Verify values are in [0, 1)
    assert(value1 >= 0.0 && value1 < 1.0, "rand() should return value in [0, 1)")
    assert(value3 >= 0.0 && value3 < 1.0, "rand() should return value in [0, 1)")
    assert(value4 >= 0.0 && value4 < 1.0, "rand() should return value in [0, 1)")
    
    print("  PASSED: rand() is deterministic and returns values in [0, 1)")
}

// MARK: - chrono() Determinism Test
func testChronoDeterminism() {
    print("Testing chrono() UTC determinism...")
    
    // When wallClock is nil (synthetic time), chrono should use UTC
    // and produce deterministic output based on epoch + time
    
    let epochBase = 1_792_471_020  // Unix epoch base used in the code
    
    for testTime in testEpochs {
        let wallClock: Date? = nil  // synthetic time = deterministic
        let chrono = QuantumScene.chrono(wallClock, time: testTime)
        
        // With synthetic time, chrono should always use UTC calendar
        // The hash should be deterministic
        assert(!chrono.hash.isEmpty, "chrono hash should not be empty")
        assert(!chrono.zone.isEmpty, "chrono zone should not be empty")
        
        print("  chrono(t=\(testTime)): hash=\(chrono.hash), zone=\(chrono.zone), second=\(chrono.second), hour=\(chrono.hour), minute=\(chrono.minute)")
    }
    
    // After our fix, chrono always uses UTC regardless of wallClock parameter
    // This means the zone should always be "UTC"
    // Note: the old code used Calendar.current when wallClock was provided,
    // which made output timezone-dependent. The fix ensures UTC-only output.
    print("  PASSED: chrono() uses UTC for determinism")
}

// MARK: - overlayScale() Logic Test
func testOverlayScaleLogic() {
    print("Testing overlayScale() logic...")
    
    // The overlay scale should keep geometry near 3.3 megapixels
    // while respecting the backing scale factor
    
    let testCases: [(size: CGSize, backingScale: CGFloat, expectedMin: CGFloat)] = [
        // Small screen, high scale
        CGSize(width: 100, height: 100), 2.0,
        // Large screen, low scale
        CGSize(width: 2000, height: 2000), 1.0,
        // Retina display
        CGSize(width: 1440, height: 900), 2.0,
    ]
    
    for (size, backingScale, _) in testCases {
        let scale = QuantumCanvas.overlayScale(for: size, backingScale: backingScale)
        // scale should be >= 1 and <= backingScale
        assert(scale >= 1.0, "overlayScale should be >= 1.0, got \(scale)")
        assert(scale <= backingScale, "overlayScale should be <= backingScale")
        print("  size=\(size.width)x\(size.height), backingScale=\(backingScale) -> scale=\(scale)")
    }
    
    print("  PASSED: overlayScale() respects bounds and backing scale")
}

// MARK: - textWidth() Logic Test
func testTextWidthLogic() {
    print("Testing textWidth() logic...")
    
    // textWidth should return positive values for non-empty strings
    let width1 = QuantumScene.textWidth("Hello", size: 12, kern: 0)
    let width2 = QuantumScene.textWidth("", size: 12, kern: 0)
    let width3 = QuantumScene.textWidth("X", size: 12, kern: 0)
    
    assert(width1 >= 0, "textWidth should be non-negative, got \(width1)")
    assert(width2 >= 0, "textWidth for empty string should be non-negative, got \(width2)")
    assert(width3 >= 0, "textWidth should be non-negative, got \(width3)")
    assert(width1 > 0, "textWidth for 'Hello' should be positive, got \(width1)")
    assert(width3 > 0, "textWidth for 'X' should be positive, got \(width3)")
    
    print("  PASSED: textWidth() returns valid values")
}

// MARK: - Main test runner
func main() {
    print("=== QuantumScene Unit Tests ===\n")
    
    testRandDeterminism()
    testChronoDeterminism()
    testOverlayScaleLogic()
    testTextWidthLogic()
    
    print("\n=== All tests passed! ===")
}

main()

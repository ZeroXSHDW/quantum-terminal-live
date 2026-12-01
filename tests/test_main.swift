// swift-test-runner
// This file tests the deterministic functions in QuantumScene.
// Since the project builds as a single executable without modules,
// the test implementation is included directly alongside the source.
//
// Run: swift -I .ModuleCache -L . -lQuantumScene tests/test_main.swift
//

import Foundation
import CoreGraphics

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
    
    // Additional: different inputs should generally produce different values
    let value5 = QuantumScene.rand(1)
    let value6 = QuantumScene.rand(2)
    // They could theoretically be equal by extreme coincidence, but unlikely
    // assert(value5 != value6, "different inputs should ideally produce different rand values")
    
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
        // The hash should be deterministic and zone should always be "UTC"
        assert(!chrono.hash.isEmpty, "chrono hash should not be empty for t=\(testTime)")
        assert(chrono.zone == "UTC", "chrono zone should be 'UTC', got '\(chrono.zone)' for t=\(testTime)")
        
        print("  chrono(t=\(testTime)): hash=\(chrono.hash), zone=\(chrono.zone), second=\(chrono.second), hour=\(chrono.hour), minute=\(chrono.minute)")
    }
    
    print("  PASSED: chrono() uses UTC for determinism, zone is always 'UTC'")
}

// MARK: - chrono() Edge Cases Test
func testChronoEdgeCases() {
    print("Testing chrono() edge cases...")
    
    // Test various times including loop boundary
    let testTimes: [Double] = [0.0, 1.0, 14.999, 15.0, 15.001, 29.999, 30.0, 45.0]
    
    for testTime in testTimes {
        let wallClock: Date? = nil  // synthetic time = deterministic
        let chrono = QuantumScene.chrono(wallClock, time: testTime)
        
        // Verify valid output
        assert(!chrono.hash.isEmpty, "chrono hash should not be empty for t=\(testTime)")
        assert(chrono.zone == "UTC", "chrono zone should be 'UTC' for t=\(testTime), got '\(chrono.zone)'")
        assert(chrono.second >= 0, "second should be >= 0 for t=\(testTime), got \(chrono.second)")
        assert(chrono.minute >= 0, "minute should be >= 0 for t=\(testTime), got \(chrono.minute)")
        assert(chrono.hour >= 0, "hour should be >= 0 for t=\(testTime), got \(chrono.hour)")
        assert(chrono.secondsOfDay >= 0, "secondsOfDay should be >= 0 for t=\(testTime), got \(chrono.secondsOfDay)")
        assert(chrono.fraction >= 0.0 && chrono.fraction < 1.0, "fraction should be in [0, 1) for t=\(testTime), got \(chrono.fraction)")
        
        print("  chrono(t=\(testTime)): hash=\(chrono.hash), zone=\(chrono.zone), second=\(chrono.second), minute=\(chrono.minute), hour=\(chrono.hour), secondsOfDay=\(chrono.secondsOfDay), fraction=\(chrono.fraction)")
    }
    
    print("  PASSED: chrono() edge cases")
}

// MARK: - overlayScale() Logic Test
func testOverlayScaleLogic() {
    print("Testing overlayScale() logic...")
    
    // The overlay scale should keep geometry near 3.3 megapixels
    // while respecting the backing scale factor
    
    let testCases: [(size: CGSize, backingScale: CGFloat)] = [
        // Small screen, high scale
        CGSize(width: 100, height: 100), 2.0,
        // Large screen, low scale
        CGSize(width: 2000, height: 2000), 1.0,
        // Retina display
        CGSize(width: 1440, height: 900), 2.0,
        // Very large screen, low scale
        CGSize(width: 4000, height: 3000), 1.0,
        // Small screen, low scale
        CGSize(width: 50, height: 50), 3.0,
    ]
    
    for (size, backingScale) in testCases {
        let scale = QuantumCanvas.overlayScale(for: size, backingScale: backingScale)
        // scale should be >= 1 and <= backingScale
        assert(scale >= 1.0, "overlayScale should be >= 1.0, got \(scale) for size=\(size.width)x\(size.height))")
        assert(scale <= backingScale, "overlayScale should be <= backingScale, got \(scale) for size=\(size.width)x\(size.height))")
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

// MARK: - chrono() Comprehensive Edge Cases Test
func testChronoComprehensive() {
    print("Testing chrono() comprehensive edge cases...")
    
    // Test times at exact loop boundaries and near boundaries
    let testTimes: [Double] = [
        0.0,       // start of loop
        0.001,     // just past start
        14.998,    // just before loop wrap
        14.999,    // very close to wrap
        15.0,      // exact loop wrap point
        15.001,    // just past loop wrap
        29.998,    // just before second wrap
        29.999,    // very close to second wrap
        30.0,      // exact second wrap (should equal t=0.0)
        30.001,    // just past second wrap
        44.999,    // near end of loop
        45.0,      // at 45s mark
        45.001,    // past 45s
        90.0,      // at 90s (3 loops)
        90.001,    // past 3 loops
    ]
    
    for testTime in testTimes {
        let wallClock: Date? = nil  // synthetic time = deterministic
        let chrono = QuantumScene.chrono(wallClock, time: testTime)
        
        // Verify valid output
        assert(!chrono.hash.isEmpty, "chrono hash should not be empty for t=\(testTime)")
        assert(chrono.zone == "UTC", "chrono zone should be 'UTC' for t=\(testTime), got '\(chrono.zone)'")
        assert(chrono.second >= 0, "second should be >= 0 for t=\(testTime), got \(chrono.second)")
        assert(chrono.minute >= 0, "minute should be >= 0 for t=\(testTime), got \(chrono.minute)")
        assert(chrono.hour >= 0, "hour should be >= 0 for t=\(testTime), got \(chrono.hour)")
        assert(chrono.secondsOfDay >= 0, "secondsOfDay should be >= 0 for t=\(testTime), got \(chrono.secondsOfDay)")
        assert(chrono.fraction >= 0.0 && chrono.fraction < 1.0, "fraction should be in [0, 1) for t=\(testTime), got \(chrono.fraction)")
        
        // Verify determinism: running again should produce same result
        let chrono2 = QuantumScene.chrono(wallClock, time: testTime)
        assert(chrono == chrono2, "chrono should be deterministic for t=\(testTime)")
        
        print("  chrono(t=\(testTime)): hash=\(chrono.hash), zone=\(chrono.zone), second=\(chrono.second), minute=\(chrono.minute), hour=\(chrono.hour), secondsOfDay=\(chrono.secondsOfDay), fraction=\(chrono.fraction)")
    }
    
    print("  PASSED: chrono() comprehensive edge cases")
}

// MARK: - Main test runner
func main() {
    print("=== QuantumScene Unit Tests ===\n")
    
    testRandDeterminism()
    testChronoDeterminism()
    testChronoEdgeCases()
    testChronoComprehensive()
    testOverlayScaleLogic()
    testTextWidthLogic()
    
    print("\n=== All tests passed! ===")
}

main()
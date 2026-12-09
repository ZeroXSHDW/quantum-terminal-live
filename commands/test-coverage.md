---
description: Analyze and improve Swift test coverage for Quantum Terminal Live
agent: tdd-guide
subtask: true
---

# Test Coverage Command

Analyze test coverage and identify gaps for Quantum Terminal Live (Swift): $ARGUMENTS

## Your Task

1. **Run coverage report**: `make test` (uses `scripts/test.sh` to compile and run `QuantumScene.swift` tests)
2. **Analyze results** - Review `TEST_COVERAGE_REPORT.md` for current coverage status
3. **Prioritize gaps** - Critical public API first, then private draw helpers
4. **Generate missing tests** - For uncovered code paths in `Sources/QuantumScene.swift`

## Coverage Targets

| Code Type | Target |
|-----------|--------|
| Public API functions | 100% (all 13 functions) |
| Standard code | 80%+ |
| Private draw helpers | 70%+ (smoke coverage via render) |
| UI/AppKit layer | N/A (untestable without macOS host) |

## Current Coverage Status

See `TEST_COVERAGE_REPORT.md` for the detailed analysis:

- **Public API**: 13/13 functions fully covered
- **Private draw helpers**: ~30/35 functions exercised via render tests
- **Untested**: 8 AppKit/UI files (~3,035 lines) - intentionally excluded
- **Branch gaps**: None remaining in tested file

## Key Test Files

| Test File | Purpose |
|-----------|---------|
| `tests/test_main.swift` | Test entry point |
| `tests/QuantumSceneTests.swift` | Unit tests for public API |
| `TEST_COVERAGE_REPORT.md` | Coverage analysis with specific line numbers |

## Test Generation Workflow

### For uncovered public API functions:

```bash
# Add new test to tests/QuantumSceneTests.swift
func testFunctionName() {
    // Test the specific behavior
    let result = functionUnderTest()
    XCTAssertEqual(expected, result)
}
```

### For branch coverage gaps:

1. **Identify the branch** in source code (e.g., `detail < 0.5` path in `drawRadar`)
2. **Create a test** that exercises that path:
   ```swift
   func testDetailLowPath() {
       render(..., detail: 0.25)  // Triggers 60-tick radar path
   }
   ```

### For private draw helpers (smoke tests):

These are exercised via `render()` calls - add named tests if needed:

```swift
func testDrawRadar() {
    render(..., detail: 0.25)  // Exercises low detail path
}

func testDrawChronoWithWallClock() {
    let clock = Date()
    render(..., wallClock: clock)  // Exercises wallClock branch
}
```

## Coverage Improvement Checklist

- [ ] Verify all 13 public API functions have dedicated tests
- [ ] Add tests for `detail < 0.5` branches in draw functions
- [ ] Add tests for `wallClock != nil` branches
- [ ] Add edge case tests for boundary conditions
- [ ] Review `TEST_COVERAGE_REPORT.md` for remaining gaps

## How to Get Real Coverage Numbers (macOS)

For instrumented coverage, modify `scripts/test.sh`:

```bash
# Add profiling flags
swiftc -target "$(uname -m)-apple-macosx14.0" \
  -profile-generate -profile-coverage-mapping \
  -o build/TestScene Sources/QuantumScene.swift tests/test_main.swift

# Run tests
./build/TestScene

# Generate report
xcrun llvm-profdata merge -o build/coverage.profdata build/*.profraw
xcrun llvm-cov report ./build/TestScene -instr-profile=build/coverage.profdata
```

## Related

- [TEST_COVERAGE_REPORT.md](TEST_COVERAGE_REPORT.md) - Detailed coverage analysis
- [scripts/test.sh](scripts/test.sh) - Test runner script
- [TDD Command](tdd.md) - General TDD workflow

**IMPORTANT**: Coverage is a metric, not a goal. Focus on meaningful tests, not just hitting numbers.
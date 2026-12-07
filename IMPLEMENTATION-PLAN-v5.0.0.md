# Implementation Plan: Quantum Terminal Live v5.0.0

## Current Status (as of Dec 2026)

**Version**: 3.2.0  
**Progress**: Phase 0 partially complete, Phase 1 partially implemented

### What's Already Done (Found in Codebase)

1. **Timer drift compensation** ✅ (in `QuantumCanvas.startAnimation()`)
   - Timer tolerance set to `frameInterval * 0.1`
   - Stats telemetry via `QTL_STATS` environment variable
   - Timer stored in `userInfo` for drift tracking

2. **Enhanced idle detection** ✅ (in `QuantumTerminalLive.swift`)
   - Tracks `.keyDown, .keyUp, .mouseMoved, .mouseDragged, .tabletPoint, .tabletProximity`
   - Takes minimum across all event types

3. **RenderQuality enum** ✅ (in `QuantumScene.swift`)
   - `ultraHigh, high, medium, low, minimal` cases already defined
   - Used in `overlayScale()` function

4. **Test suite** ✅ (2400+ lines)
   - Comprehensive coverage of core functions
   - Tests for: `normalizedTime`, `wrapDrift`, `swayDrift`, `chrono`, `render`, `alertEnvelope`, `dashPhase`, etc.

---

## Phase 1: Critical Fixes and Improvements (v3.2.1) - 30-Day Horizon

### 1.1 IMPLEMENT: Complete Timer Drift Compensation

**Problem**: Timer drift compensation is partially implemented but needs refinement.

**Current Code** (lines 232-239 in QuantumTerminalLive.swift):
```swift
animationTimer.tolerance = frameInterval * 0.1
animationTimer.userInfo = ["lastTick": CACurrentMediaTime()] as [String: Any]
```

**Missing**: Actual drift compensation logic in the timer callback.

**Solution**:
```swift
// Add after timer creation in startAnimation():
var lastTick = CACurrentMediaTime()
let animationTimer = Timer(timeInterval: frameInterval, repeats: true) { [weak self] _ in
    let now = CACurrentMediaTime()
    let elapsed = now - lastTick
    let target = self?.frameInterval ?? 1.0/20.0
    let adjusted = target - (elapsed - target)
    
    if let timer = self?.timer {
        timer.fireDate = now + max(0, adjusted)
    }
    lastTick = now
    // ... rest of timer callback
}
```

**Effort**: 2 hours | **Test**: Run `make test` after changes

### 1.2 VERIFY: Idle Detection Coverage

**Problem**: Need to verify mouse/tablet event detection works correctly.

**Solution**: Add debug output to verify event tracking:
```swift
// Add to idleSeconds() for debugging (remove in production)
#if DEBUG
print("Idle check: \(minSeconds)s since last input")
#endif
```

**Effort**: 1 hour | **Risk**: Low

### 1.3 COMPLETE: Memory Optimization UI

**Problem**: `RenderQuality` enum exists but no UI to change it.

**Solution**: Add menu item in `rebuildMenu()`:
```swift
let qualityItem = NSMenuItem(title: "Render Quality", action: nil, keyEquivalent: "")
let qualityMenu = NSMenu()
for (name, quality) in [("Ultra High", .ultraHigh), ("High", .high), 
                         ("Medium", .medium), ("Low", .low), ("Minimal", .minimal)] {
    let item = NSMenuItem(title: name, action: #selector(setQuality(_:)), keyEquivalent: "")
    item.target = self
    item.representedObject = quality
    item.state = currentQuality == quality ? .on : .off
    qualityMenu.addItem(item)
}
qualityItem.submenu = qualityMenu
menu.addItem(qualityItem)
```

Add to AppDelegate:
```swift
@objc private func setQuality(_ sender: Any?) {
    guard let item = sender as? NSMenuItem,
          let quality = item.representedObject as? QuantumScene.RenderQuality else { return }
    currentQuality = quality
    UserDefaults.standard.set(quality.rawValue, forKey: "RenderQuality")
    for window in windows {
        (window.contentView as? QuantumCanvas)?.renderQuality = quality
    }
    rebuildMenu()
}
```

**Effort**: 3 hours | **Test**: Build and verify menu appears

### 1.4 VERIFY: Threat Badge Periodicity

**Problem**: Need to verify threat badge uses same normalized time as alert envelope.

**Solution**: Add test case in `tests/test_main.swift`:
```swift
func testThreatBadgeSynchronization() {
    section("threat badge synchronization with alert envelope")
    
    // At t=2.0, alert envelope should be 1.0
    let t = 2.0
    let alertEnv = QuantumScene.alertEnvelope(at: t)
    check(abs(alertEnv - 1.0) < 1e-9, "alert envelope at t=2.0 should be 1.0")
    
    // Threat badge should use same normalized time
    // Add verification that badge state matches alert state
    
    print("  PASSED")
}
```

**Effort**: 1 hour | **Test**: Add to test suite, run `make test`

### 1.5 COMPLETE: ScreenSaver Stability

**Problem**: Screen saver needs proper cleanup and frame rate monitoring.

**Solution**: Add to `QuantumTerminalScreenSaver.swift`:
```swift
private var frameCount = 0
private var lastFPSUpdate = CACurrentMediaTime()

override func draw(_ rect: NSRect) {
    frameCount += 1
    let now = CACurrentMediaTime()
    if now - lastFPSUpdate >= 1.0 {
        #if DEBUG
        print("Screensaver FPS: \(frameCount)")
        #endif
        frameCount = 0
        lastFPSUpdate = now
    }
    // ... existing draw code
}

deinit {
    // Cleanup observers if any
}
```

**Effort**: 2 hours | **Risk**: Low

### 1.6 MISSING: Status Menu Accessibility

**Problem**: Status menu items may not be fully accessible.

**Solution**: Add accessibility attributes:
```swift
// In setupStatusItem() and rebuildMenu()
button.accessibilityLabel = "Quantum Terminal Live status bar button"

let aboutItem = NSMenuItem(title: "About Quantum Terminal Live", ...)
aboutItem.accessibilityLabel = "About Quantum Terminal Live"
aboutItem.accessibilityHelp = "Show information about the application"
```

**Effort**: 1 hour | **Test**: Test with VoiceOver

---

## Phase 2: Feature Enhancements (v3.3.0) - 60-Day Horizon

### 2.1 IMPLEMENT: Customizable Color Palette

**Status**: `ColorPalette` struct defined in plan, not in codebase.

**Solution**: Create in `QuantumScene.swift`:
```swift
enum ColorPalette: String, CaseIterable {
    case default, matrix, cyberpunk, ocean, aurora, random
    
    var colors: (background: CGColor, core: CGColor, matrix: CGColor, 
                 cyan: CGColor, violet: CGColor, amber: CGColor, 
                 ice: CGColor, red: CGColor) {
        switch self {
        case .default:
            return (CGColor(red: 0.002, green: 0.004, blue: 0.003, alpha: 1),
                    CGColor(red: 0.820, green: 1.000, blue: 0.900, alpha: 1),
                    CGColor(red: 0.000, green: 1.000, blue: 0.250, alpha: 1),
                    CGColor(red: 0.000, green: 1.000, blue: 0.250, alpha: 1),
                    CGColor(red: 0.320, green: 1.000, blue: 0.520, alpha: 1),
                    CGColor(red: 0.800, green: 1.000, blue: 0.300, alpha: 1),
                    CGColor(red: 0.820, green: 1.000, blue: 0.900, alpha: 1),
                    CGColor(red: 1.000, green: 0.140, blue: 0.400, alpha: 1))
        case .matrix:
            return (CGColor(blackInt: 0, alpha: 1),
                    CGColor(red: 0.0, green: 0.5, blue: 0.3, alpha: 1),
                    CGColor(red: 0.0, green: 1.0, blue: 0.8, alpha: 1),
                    // ... other colors
                    CGColor(red: 1.0, green: 0.2, blue: 0.4, alpha: 1))
        // ... other cases
        }
    }
}
```

**Effort**: 6 hours | **Dependencies**: 1.3 | **Risk**: Medium

### 2.2 IMPLEMENT: Enhanced Code Rain Customization

**Status**: Constants defined, needs user configuration.

**Solution**: Create `CodeRainConfig` struct and UserDefaults integration:
```swift
struct CodeRainConfig {
    var density: CGFloat = 1.0
    var speed: Double = 1.0
    var glyphSet: [Character] = QuantumScene.codeRainGlyphs
    var trailCount: Int = 3
}

extension UserDefaults {
    var codeRainConfig: CodeRainConfig {
        get {
            // Read from defaults, use defaults if missing
            return CodeRainConfig(/* ... */)
        }
        set {
            set(newValue.density, forKey: "CodeRainDensity")
            // ... other keys
        }
    }
}
```

**Effort**: 4 hours | **Risk**: Low

### 2.3 IMPLEMENT: Threat Alert Visual Upgrade

**Status**: Basic threat alert exists, needs enhancement.

**Solution**: Add pulsing effect to `drawAlert()`:
```swift
static func drawAlert(_ ctx: CGContext, size: CGSize, time: Double, 
                      phase: OverlayPhase, config: AlertConfig = .default) {
    let t = normalizedTime(time)
    let progress = alertEnvelope(at: t)
    
    guard progress > 0.01 else { return }
    
    // Pulsing effect
    let pulseScale = 1.0 + 0.05 * sin(time * omega * 10)
    let alertAlpha = min(0.3, progress * 0.3)
    
    // Apply visual enhancements
    ctx.saveGState()
    ctx.setBlendMode(.screen)
    // ... draw enhanced alert
    ctx.restoreGState()
}
```

**Effort**: 3 hours | **Dependencies**: 1.4 | **Risk**: Low

### 2.4 IMPLEMENT: Aerial Screen Saver Integration Enhancement

**Status**: Basic integration exists, needs expansion.

**Solution**: Add `AerialMode` enum and menu:
```swift
enum AerialMode: String, CaseIterable {
    case automatic = "Automatic"
    case day = "Day"
    case night = "Night"
    case satellite = "Satellite"
    case cities = "Cities"
    case mountains = "Mountains"
}

// In AppDelegate
private var aerialMode: AerialMode = .automatic

@objc private func setAerialMode(_ sender: Any?) {
    guard let item = sender as? NSMenuItem,
          let mode = AerialMode(rawValue: item.title.replacingOccurrences(of: "Aerial Mode: ", with: "")) else { return }
    aerialMode = mode
    UserDefaults.standard.set(mode.rawValue, forKey: "AerialMode")
    // Reconfigure Aerial integration
}
```

**Effort**: 2 hours | **Risk**: Low

### 2.5 IMPLEMENT: Performance Profiler and Monitoring

**Status**: Partial telemetry exists (`QTL_STATS=1`).

**Solution**: Enhance with actual FPS display:
```swift
// Add to QuantumCanvas
private let statsEnabled = ProcessInfo.processInfo.environment["QTL_STATS"] == "1"
private var frameCount = 0
private var frameStart = CACurrentMediaTime()

// In timer callback:
if statsEnabled {
    frameCount += 1
    let now = CACurrentMediaTime()
    let elapsed = now - frameStart
    if elapsed >= 1.0 {
        let fps = Double(frameCount) / elapsed
        FileHandle.standardError.write(Data("FPS: \(fps)\n".utf8))
        frameCount = 0
        frameStart = now
    }
}
```

**Effort**: 2 hours | **Dependencies**: 1.1 | **Risk**: Low

### 2.6 IMPLEMENT: Drag-and-Drop Wallpaper Configuration

**Status**: Not implemented.

**Solution**: Add drag-and-drop support to `QuantumCanvas`:
```swift
// Add to QuantumCanvas
func updateImage(_ newImage: CGImage) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    baseLayer.contents = newImage
    CATransaction.commit()
}

// Add to AppDelegate
@objc private func replaceMasterImage(_ sender: Any?) {
    // Open file panel or handle drag-drop
}
```

**Effort**: 5 hours | **Risk**: Medium

---

## Phase 3: Advanced Features and Polish (v3.4.0) - 90-Day Horizon

### 3.1 PLAN: Real-Time Parameter Control via MIDI/OSC

**Status**: Not started. Requires external dependencies.

**Dependencies Needed**:
- MIDI: Native macOS framework
- OSC: Would need CocoaAsyncSocket or similar

**Effort**: 16 hours | **Risk**: High (external dependencies)

### 3.2 PLANNED: Dynamic Resolution Scaling

**Status**: Not implemented.

**Effort**: 6 hours | **Dependencies**: 1.1, 2.6 | **Risk**: Medium

### 3.3 NOT STARTED: Multi-Monitor Synchronization

**Status**: Not implemented.

**Effort**: 4 hours | **Risk**: Low

### 3.4 NOT STARTED: Advanced Threat Intelligence Integration

**Status**: Not implemented.

**Effort**: 6 hours | **Risk**: Low

### 3.5 NOT STARTED: Procedural Asset Generation Pipeline

**Status**: Scripts may exist, need verification.

**Effort**: 4 hours | **Risk**: Low

### 3.6 NOT STARTED: Experimental Ray Marching Renderer

**Status**: Not implemented.

**Effort**: 16 hours | **Risk**: High (experimental)

---

## Summary Table: Implementation Priority

| Priority | Phase | Feature | Effort | Risk | Status |
|----------|-------|---------|--------|------|--------|
| P0 | 1 | Timer drift compensation | 2 hrs | Low | ⚠️ Partial |
| P0 | 1 | Memory optimization UI | 3 hrs | Medium | ❌ Missing |
| P1 | 1 | ScreenSaver stability | 2 hrs | Low | ❌ Missing |
| P1 | 1 | Accessibility fixes | 1 hr | Low | ❌ Missing |
| P2 | 2 | Color palette | 6 hrs | Medium | ❌ Missing |
| P2 | 2 | Code rain customization | 4 hrs | Low | ❌ Missing |
| P2 | 2 | Alert visual upgrade | 3 hrs | Low | ❌ Missing |
| P2 | 2 | Aerial enhancement | 2 hrs | Low | ❌ Missing |
| P2 | 2 | Performance profiler | 2 hrs | Low | ⚠️ Partial |
| P2 | 2 | Drag-drop config | 5 hrs | Medium | ❌ Missing |
| P3 | 3 | MIDI/OSC control | 16 hrs | High | ❌ Not planned |
| P3 | 3 | Dynamic resolution | 6 hrs | Medium | ❌ Not started |
| P3 | 3 | Multi-monitor sync | 4 hrs | Low | ❌ Not started |

**Total Estimated Effort for v3.3.0**: ~40 hours (Phase 1 + Phase 2 items)

---

## Next Steps (Immediate Actions)

### Week 1: Stabilize Foundation
1. Complete timer drift compensation implementation
2. Add render quality menu
3. Add ScreenSaver frame rate monitoring
4. Add accessibility labels

### Week 2-3: Feature Implementation
5. Implement color palette system
6. Add code rain configuration
7. Upgrade alert visuals
8. Enhance Aerial integration

### Week 4: Testing & Polish
9. Update test suite with new tests
10. Run `make test` to verify 80%+ coverage
11. Manual testing on physical macOS hardware

---

## Testing Strategy

1. **Unit Tests**: Add tests for new functionality in `tests/test_main.swift`
2. **Build Verification**: Run `make build` after each change
3. **Loop Integrity**: Verify 30-second loop remains seamless
4. **Performance**: Test on 6K+ displays to verify memory budget

## Version Timeline

- **3.2.1**: Timer drift fix, memory optimization UI, ScreenSaver stability
- **3.3.0**: Color palette, code rain customization, alert upgrade, drag-drop
- **3.4.0**: MIDI/OSC (deferred, high complexity)
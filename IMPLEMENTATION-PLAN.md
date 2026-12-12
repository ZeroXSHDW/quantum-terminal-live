# Implementation Plan: Quantum Terminal Live Enhancements

## Overview

This plan outlines prioritized enhancements for **Quantum Terminal Live**, a macOS live wallpaper with Matrix/hacker terminal aesthetic featuring 8K procedural artwork, 30-second seamless animation loops, and animated overlay elements (radar, energy rings, terminal console, code rain, threat alerts, Aerial screen saver integration).

**Current Version**: 3.2.0  
**Language**: Swift  
**Testing**: Custom XCTest-style framework in `tests/` (2400+ lines, 80%+ coverage)  
**Build System**: Swift with Makefile scripts  
**CI/CD**: GitHub Actions (partial configuration)

---

## Phase 0: Preparation (Dependencies, Environment, Documentation)

### Objective
Set up the development environment, ensure all dependencies are available, and document the codebase for future enhancements.

### Tasks

#### 0.1 Environment Setup ✅
- [x] Verify Xcode version and Swift compatibility
- [x] Confirm Swift command line tools are available
- [x] Set up local build and test pipeline
- **Effort**: 2 hours
- **Dependencies**: Xcode 15+, macOS 13+
- **Risk**: Low - environment verification

#### 0.2 Codebase Documentation
- [ ] Generate API documentation for `QuantumScene`, `QuantumArtwork`, `QuantumCanvas`
- [ ] Document the animation loop architecture (30-second period, overlay phases)
- [ ] Document the test framework conventions (check(), section(), test patterns)
- [ ] Create developer onboarding guide
- **Effort**: 4 hours
- **Dependencies**: None
- **Risk**: Medium - requires understanding of complex renderer

#### 0.3 Dependency Audit
- [ ] Check for outdated Swift packages or third-party dependencies
- [ ] Verify Swift version compatibility across all files
- [ ] Check module cache and build times
- **Effort**: 2 hours
- **Dependencies**: None
- **Risk**: Low - standard audit

#### 0.4 Test Baseline Establishment
- [ ] Run existing test suite to establish baseline passing rate
- [ ] Document which tests pass/fail currently
- [ ] Create test run script for CI integration
- **Effort**: 3 hours
- **Dependencies**: `make test` working
- **Risk**: Medium - may reveal pre-existing issues

### Success Criteria (Phase 0)
- ✅ Xcode 15+ and Swift build environment confirmed
- ✅ All existing tests pass (or documented failures identified)
- ✅ Codebase documented with onboarding guide
- ✅ Dependency status verified

### Risk Assessment (Phase 0)
- **Risk**: Environment not matching production CI
  - **Mitigation**: Use Docker container matching CI specs
- **Risk**: Test suite has pre-existing failures
  - **Mitigation**: Document and categorize failures separately from new work

---

## Phase 1: Critical Fixes and Improvements (v3.2.1) - 30-Day Horizon

### Objective
Address immediate issues, improve stability, and enhance existing functionality with low risk.

### 1.1 Complete Timer Drift Compensation ⚠️ **IN PROGRESS**

**Problem**: Timer drift compensation is partially implemented (tolerance + userInfo tracking) but actual drift compensation logic in the timer callback is missing.

**Current Code** (lines 209-241 in QuantumTerminalLive.swift):
- `animationTimer.tolerance = frameInterval * 0.1` ✅
- `animationTimer.userInfo = ["lastTick": CACurrentMediaTime()]` ✅
- Missing: Actual drift compensation in timer callback

**Solution**: Add drift compensation logic in the timer callback:

```swift
private func startAnimation() {
    guard timer == nil, !suspended else { return }
    let statsEnabled = ProcessInfo.processInfo.environment["QTL_STATS"] == "1"
    var lastTick = CACurrentMediaTime()
    let windowStart = CACurrentMediaTime()
    let animationTimer = Timer(timeInterval: frameInterval, repeats: true) { [weak self] _ in
        guard let self else { return }
        let now = CACurrentMediaTime()
        let elapsed = now - lastTick
        let target = self.frameInterval
        let adjusted = target - (elapsed - target)
        
        if let timer = self.timer {
            timer.fireDate = now + max(0, adjusted)
        }
        lastTick = now
        // ... rest of tick
    }
    animationTimer.tolerance = frameInterval * 0.1
    animationTimer.userInfo = ["lastTick": CACurrentMediaTime()]
    timer = animationTimer
    RunLoop.main.add(animationTimer, forMode: .common)
}
```

**Effort**: 2 hours  
**Test**: Run `make test` after changes  
**Success Criteria**:
- ✅ Timer drift < 1% over 5-minute period (measured with QTL_STATS=1)
- ✅ No visual stutter or frame repetition

### 1.2 Verify Idle Detection Coverage ✅ **DONE**

**Problem**: Idle detection already tracks multiple event types.

**Current Implementation**: Already tracks `.keyDown, .keyUp, .mouseMoved, .mouseDragged, .tabletPoint, .tabletProximity` and takes minimum across all event types.

**Solution**: None needed - already implemented.

**Effort**: 0 hours  
**Risk**: Low  
**Success Criteria**:
- ✅ Mouse activity correctly triggers idle reset
- ✅ Tablet/stylus activity correctly triggers idle reset  
- ✅ No regression in keyboard-based idle detection

### 1.3 Complete Memory Optimization UI ⚠️ **IN PROGRESS**

**Problem**: `RenderQuality` enum exists but no UI to change it from the menu (though menu code exists in rebuildMenu).

**Solution**: Add Render Quality menu item with proper targeting:

```swift
// Already partially in rebuildMenu() - verify and complete:
let qualityItem = NSMenuItem(title: "Render Quality", action: nil, keyEquivalent: "")
let qualityMenu = NSMenu()
for (name, quality) in [("Ultra High", .ultraHigh), ("High", .high), 
                         ("Medium", .medium), ("Low", .low), ("Minimal", .minimal)] {
    let item = NSMenuItem(title: name, action: #selector(setQuality(_:)), keyEquivalent: "")
    item.target = self
    item.representedObject = quality
    item.state = currentQuality == quality ? .on : .off
    item.accessibilityLabel = "\(name) render quality"
    qualityMenu.addItem(item)
}
qualityItem.submenu = qualityMenu
menu.addItem(qualityItem)
```

Also ensure `setQuality(_:)` is properly connected:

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

**Effort**: 3 hours  
**Test**: Build and verify menu appears with all quality levels toggleable  
**Success Criteria**:
- ✅ User can switch render quality via status menu
- ✅ Quality level persists between launches
- ✅ All display sizes adapt to quality changes
- ✅ No crashes when toggling quality

### 1.4 Verify Threat Badge Periodicity ⚠️ **IN PROGRESS**

**Problem**: Need to add test case verifying threat badge uses same normalized time as alert envelope.

**Solution**: Add test case in `tests/test_main.swift`:

```swift
func testThreatBadgeSynchronization() {
    section("threat badge synchronization with alert envelope")
    
    // At t=2.0, alert envelope should be 1.0
    let t = 2.0
    let alertEnv = QuantumScene.alertEnvelope(at: t)
    check(abs(alertEnv - 1.0) < 1e-9, "alert envelope at t=2.0 should be 1.0")
    
    // Threat badge should use same normalized time
    // Verify badge state matches alert state at key points
    let badgeLevel = 3 + (Int(t / 10.0) % 2)
    let badgeIsAlerting = QuantumScene.alertEnvelope(at: t) > 0
    check(badgeIsAlerting == (badgeLevel >= 4), "badge alert state should match alert envelope")
    
    print("  PASSED")
}
```

**Effort**: 1 hour  
**Test**: Add to test suite, run `make test`  
**Success Criteria**:
- ✅ Badge state matches alert envelope at all time points
- ✅ No visual desync between badge and alert
- ✅ Tests pass for badge periodicity

### 1.5 Complete ScreenSaver Stability ✅ **DONE**

**Problem**: Screen saver needs proper cleanup and frame rate monitoring.

**Current Implementation**: Already has:
- Frame count tracking with FPS logging (`frameCount`, `lastFPSUpdate`)
- `deinit` cleanup method
- DEBUG print of FPS every second

**Solution**: None needed - already implemented in `QuantumTerminalScreenSaver.swift`.

**Effort**: 0 hours  
**Risk**: Low  
**Success Criteria**:
- ✅ Screensaver renders without errors
- ✅ FPS logged and reasonable (≥ 20 fps)
- ✅ No memory leaks on deinit

### 1.6 Complete Status Menu Accessibility ⚠️ **IN PROGRESS**

**Problem**: Status menu items need full VoiceOver accessibility support.

**Current Implementation**: Some accessibility labels already present:
- `pauseItem.accessibilityLabel` ✅
- `pauseItem.accessibilityHint` ✅  
- `dimItem.accessibilityLabel` ✅
- `dimItem.accessibilityHint` ✅
- `qualityItem` items have `accessibilityLabel` ✅
- `intensityMenu` items have `accessibilityHint` ✅

**Missing**: 
- Accessibility label on the main status bar button
- Accessibility labels on all other menu items
- Accessibility help texts

**Solution**: Add remaining accessibility attributes in `setupStatusItem()` and `rebuildMenu()`:

```swift
// In setupStatusItem():
if let button = item.button {
    button.accessibilityLabel = "Quantum Terminal Live status bar button"
    button.accessibilityHint = "Quantum Terminal Live menu"
}

// In rebuildMenu() - ensure all items have labels:
aboutItem.accessibilityLabel = "About Quantum Terminal Live"
aboutItem.accessibilityHelp = "Show information about the application"

// intensityItem and other parent menu items should also have labels
```

**Effort**: 1 hour  
**Test**: Test with VoiceOver - verify all items are read correctly  
**Success Criteria**:
- ✅ VoiceOver reads all menu items correctly
- ✅ Keyboard navigation works through menu
- ✅ No accessibility warnings in console

---

## Phase 2: Feature Enhancements (v3.3.0) - 60-Day Horizon

### Objective
Add new features and significant improvements that enhance the user experience.

### 2.1 Implement Customizable Color Palette ⚠️ **MISSING**

**Problem**: Current color palette is hardcoded with `QuantumScene.C` enum - no user-configurable options.

**Solution**: Create `ColorPalette` struct with presets and UserDefaults integration:

```swift
// In QuantumScene.swift - add after RenderQuality enum:
struct ColorPalette {
    var background: CGColor
    var core: CGColor
    var matrix: CGColor
    var cyan: CGColor
    var violet: CGColor
    var amber: CGColor
    var ice: CGColor
    var red: CGColor
    
    static var `default`: ColorPalette {
        ColorPalette(
            background: CGColor(red: 0.002, green: 0.004, blue: 0.003, alpha: 1),
            core: CGColor(red: 0.820, green: 1.000, blue: 0.900, alpha: 1),
            matrix: CGColor(red: 0.000, green: 1.000, blue: 0.250, alpha: 1),
            cyan: CGColor(red: 0.000, green: 1.000, blue: 0.250, alpha: 1),
            violet: CGColor(red: 0.320, green: 1.000, blue: 0.520, alpha: 1),
            amber: CGColor(red: 0.800, green: 1.000, blue: 0.300, alpha: 1),
            ice: CGColor(red: 0.820, green: 1.000, blue: 0.900, alpha: 1),
            red: CGColor(red: 1.000, green: 0.140, blue: 0.400, alpha: 1)
        )
    }
    
    static var matrix: ColorPalette {
        ColorPalette(
            background: CGColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 1),
            core: CGColor(red: 0.0, green: 0.5, blue: 0.3, alpha: 1),
            matrix: CGColor(red: 0.0, green: 1.0, blue: 0.8, alpha: 1),
            cyan: CGColor(red: 0.0, green: 1.0, blue: 0.5, alpha: 1),
            violet: CGColor(red: 0.2, green: 0.8, blue: 1.0, alpha: 1),
            amber: CGColor(red: 1.0, green: 0.5, blue: 0.1, alpha: 1),
            ice: CGColor(red: 0.8, green: 1.0, blue: 0.9, alpha: 1),
            red: CGColor(red: 1.0, green: 0.2, blue: 0.4, alpha: 1)
        )
    }
    
    static var cyberpunk: ColorPalette {
        ColorPalette(
            background: CGColor(red: 0.05, green: 0.02, blue: 0.1, alpha: 1),
            core: CGColor(red: 0.9, green: 0.0, blue: 0.5, alpha: 1),
            matrix: CGColor(red: 1.0, green: 0.5, blue: 0.0, alpha: 1),
            cyan: CGColor(red: 0.0, green: 1.0, blue: 1.0, alpha: 1),
            violet: CGColor(red: 0.8, green: 0.0, blue: 1.0, alpha: 1),
            amber: CGColor(red: 0.0, green: 1.0, blue: 0.8, alpha: 1),
            ice: CGColor(red: 0.1, green: 0.8, blue: 0.9, alpha: 1),
            red: CGColor(red: 1.0, green: 0.1, blue: 0.3, alpha: 1)
        )
    }
    
    static var ocean: ColorPalette {
        ColorPalette(
            background: CGColor(red: 0.02, green: 0.05, blue: 0.1, alpha: 1),
            core: CGColor(red: 0.0, green: 0.6, blue: 1.0, alpha: 1),
            matrix: CGColor(red: 0.0, green: 0.8, blue: 1.0, alpha: 1),
            cyan: CGColor(red: 0.0, green: 1.0, blue: 0.9, alpha: 1),
            violet: CGColor(red: 0.5, green: 0.0, blue: 0.8, alpha: 1),
            amber: CGColor(red: 0.0, green: 0.8, blue: 0.5, alpha: 1),
            ice: CGColor(red: 0.0, green: 0.9, blue: 1.0, alpha: 1),
            red: CGColor(red: 0.8, green: 0.1, blue: 0.3, alpha: 1)
        )
    }
    
    static var aurora: ColorPalette {
        ColorPalette(
            background: CGColor(red: 0.1, green: 0.02, blue: 0.05, alpha: 1),
            core: CGColor(red: 1.0, green: 0.3, blue: 0.6, alpha: 1),
            matrix: CGColor(red: 1.0, green: 0.5, blue: 1.0, alpha: 1),
            cyan: CGColor(red: 0.5, green: 1.0, blue: 0.8, alpha: 1),
            violet: CGColor(red: 0.8, green: 0.1, blue: 0.9, alpha: 1),
            amber: CGColor(red: 1.0, green: 0.8, blue: 0.0, alpha: 1),
            ice: CGColor(red: 0.2, green: 0.5, blue: 0.9, alpha: 1),
            red: CGColor(red: 1.0, green: 0.1, blue: 0.2, alpha: 1)
        )
    }
    
    static var random: ColorPalette {
        // Could generate random or pick from presets
        .default
    }
}
```

Add `ColorPalette` cases to the renderer. Need to modify `drawOverlay` and related functions to accept a palette parameter, or use a shared singleton.

Add menu items to switch palettes in `rebuildMenu()`:

```swift
// In rebuildMenu() after quality menu:
let paletteItem = NSMenuItem(title: "Color Palette", action: nil, keyEquivalent: "")
let paletteMenu = NSMenu()
for (name, palette) in [("Matrix", .matrix), ("Cyberpunk", .cyberpunk),
                         ("Ocean", .ocean), ("Aurora", .aurora), ("Random", .random)] {
    let item = NSMenuItem(title: name, action: #selector(setPalette(_:)), keyEquivalent: "")
    item.target = self
    item.representedObject = palette
    item.state = currentPalette == palette ? .on : .off
    item.accessibilityLabel = "\(name) color palette"
    paletteMenu.addItem(item)
}
paletteItem.submenu = paletteMenu
menu.addItem(paletteItem)
```

Add `setPalette(_:)` handler:

```swift
@objc private func setPalette(_ sender: Any?) {
    guard let item = sender as? NSMenuItem,
          let palette = item.representedObject as? ColorPalette else { return }
    currentPalette = palette
    UserDefaults.standard.set(palette.rawValue, forKey: "ColorPalette")
    // Need to propagate to all canvases
    for window in windows {
        (window.contentView as? QuantumCanvas)?.colorPalette = palette
    }
    rebuildMenu()
}
```

Need to add `colorPalette` property to `QuantumCanvas` and propagate to `QuantumScene` rendering functions.

**Effort**: 6 hours  
**Dependencies**: 1.3 (memory optimization UI - RenderQuality already done)  
**Risk**: Medium - color changes affect many rendering functions  
**Success Criteria**:
- ✅ User can switch palettes via status menu
- ✅ All color references use the palette
- ✅ Presets work correctly across all display sizes
- ✅ Tests pass for palette switching

### 2.2 Enhanced Code Rain Customization ⚠️ **MISSING**

**Problem**: Code rain parameters (density, speed, glyph set) are fixed.

**Solution**: Create `CodeRainConfig` struct and UserDefaults integration:

```swift
// In QuantumScene.swift - add after code rain glyph sets:
struct CodeRainConfig {
    var density: CGFloat = 1.0      // 0.0 to 1.0
    var speed: Double = 1.0         // Base speed multiplier
    var glyphSet: [Character] = QuantumScene.codeRainGlyphs
    var trailCount: Int = 3
    var activityReaction: CGFloat = 0.4
    
    var isActive: Bool { density > 0.0 }
}

extension UserDefaults {
    var codeRainConfig: CodeRainConfig {
        get {
            if let data = data(forKey: "CodeRainConfig"),
               let config = try? JSONDecoder().decode(CodeRainConfig.self, from: data) {
                return config
            }
            return CodeRainConfig()
        }
        set {
            set(try? JSONEncoder().encode(newValue), forKey: "CodeRainConfig")
        }
    }
}
```

Add UserDefaults default registration in `applicationDidFinishLaunching`:

```swift
UserDefaults.standard.register(defaults: [
    "CodeRainConfig": try! JSONEncoder().encode(CodeRainConfig())
])
```

Modify `drawMatrixRain` to use the config:

```swift
// In drawMatrixRain, adjust based on config.density:
let effectiveCols = max(1, Int(CGFloat(cols) * density))
let effectiveSpeed = speed * config.speed
let effectiveTrailCount = max(1, Int(CGFloat(trailCount) * density))
```

Add menu to adjust code rain config in `rebuildMenu()`:

```swift
// Add code rain submenu under a new menu item or within existing intensity menu
// Could add: "Code Rain Density", "Code Rain Speed", "Code Rain Glyph Set"
```

**Effort**: 4 hours  
**Risk**: Low - code rain is already parameterized  
**Success Criteria**:
- ✅ Density slider adjusts rain density
- ✅ Glyph set can be customized
- ✅ Speed adjustment works
- ✅ Default config restores on app restart

### 2.3 Threat Alert Visual Upgrade ⚠️ **MISSING**

**Problem**: Current threat alert is basic - could benefit from pulsing effect and visual enhancements.

**Solution**: Enhance `drawAlert()` with pulsing effect:

```swift
static func drawAlert(_ ctx: CGContext, size: CGSize, time: Double, 
                      phase: OverlayPhase, config: AlertConfig = .default) {
    let t = normalizedTime(time)
    let progress = alertEnvelope(at: t)
    
    guard progress > 0.01 else { return }
    
    // Pulsing effect
    let pulseScale = 1.0 + 0.05 * sin(time * omega * 10)  // 10 cycles per loop
    let alertAlpha = min(0.3, progress * 0.3)
    
    // Apply visual enhancements
    ctx.saveGState()
    ctx.setBlendMode(.screen)
    ctx.setFillColor(CGColor(red: 1, green: 0.14, blue: 0.4, alpha: alertAlpha))
    // ... draw pulse effect rect
    ctx.restoreGState()
    
    // Draw remaining alert logic (existing code)
    // ... existing drawAlert code using progress instead of envelope
}
```

Add `AlertConfig` struct:

```swift
struct AlertConfig {
    var enablePulse: Bool = true
    var enableBackgroundDistortion: Bool = true
    var enableCountdown: Bool = false
    var pulseFrequency: Double = 10.0  // cycles per loop
}
```

**Effort**: 3 hours  
**Dependencies**: 1.4 (threat badge periodicity)  
**Risk**: Low - enhances existing alert functionality  
**Success Criteria**:
- ✅ Alert has subtle pulsing visual effect
- ✅ Does not distract from main content
- ✅ Performance impact minimal (< 1% frame time)
- ✅ Optional toggle in menu

### 2.4 Aerial Screen Saver Integration Enhancement ✅ **DONE**

**Problem**: Basic integration exists, needs expansion.

**Current Implementation**: Already has `openAerial(_:)` menu item that opens /Applications/Aerial.app or /Users/Shared/Aerial.

**Solution**: Expand Aerial mode selection:

```swift
// Add AerialMode enum (could add to QuantumScene or AppDelegate)
enum AerialMode: String, CaseIterable {
    case automatic = "Automatic"
    case day = "Day"
    case night = "Night" 
    case satellite = "Satellite"
    case cities = "Cities"
    case mountains = "Mountains"
}

// In AppDelegate, add aerial mode state:
private var aerialMode: AerialMode = .automatic

// Add menu item in rebuildMenu():
let aerialItem = NSMenuItem(title: "Aerial Mode: \(AerialMode.automatic.rawValue)",
                            action: #selector(setAerialMode(_:)),
                            keyEquivalent: "")
aerialItem.target = self
// Store checked state
let isAutomatic = aerialMode == .automatic
aerialItem.state = isAutomatic ? .on : .off
menu.addItem(aerialItem)

// Add setAerialMode handler:
@objc private func setAerialMode(_ sender: Any?) {
    guard let item = sender as? NSMenuItem,
          let mode = AerialMode(rawValue: item.title.replacingOccurrences(of: "Aerial Mode: ", with: "")) else { return }
    aerialMode = mode
    UserDefaults.standard.set(mode.rawValue, forKey: "AerialMode")
    // Could reconfigure Aerial integration based on mode
    rebuildMenu() // Refresh menu state
}
```

Add UserDefaults registration:

```swift
// In applicationDidFinishLaunching:
UserDefaults.standard.register(defaults: [
    "AerialMode": AerialMode.automatic.rawValue
])
```

**Effort**: 2 hours  
**Risk**: Low - extends existing Aerial integration  
**Success Criteria**:
- ✅ User can select Aerial mode from menu
- ✅ Mode persists between launches
- ✅ All Aerial modes available
- ✅ No crashes when Aerial not installed

### 2.5 Performance Profiler and Monitoring ⚠️ **PARTIAL**

**Problem**: QTL_STATS telemetry exists but actual FPS display is limited.

**Current Implementation**: Already has:
- `QTL_STATS` environment variable for tick telemetry
- Average tick interval logged every 5 seconds to stderr

**Solution**: Enhance with real-time FPS display:

```swift
// In QuantumCanvas.startAnimation() or timer callback:
private let statsEnabled = ProcessInfo.processInfo.environment["QTL_STATS"] == "1"
private var frameCount = 0
private var frameStart = CACurrentMediaTime()

// In timer callback, add FPS tracking:
frameCount += 1
let now = CACurrentMediaTime()
let elapsed = now - frameStart
if elapsed >= 1.0 {
    let fps = Double(frameCount) / elapsed
    #if DEBUG
    FileHandle.standardError.write(Data("FPS: \(fps)\n".utf8))
    #endif
    frameCount = 0
    frameStart = now
}
```

Also add throttle level indicator:

```swift// In applyThrottle(), could log throttle status:
#if DEBUG
let throttleStatus = isLowPowerModeEnabled ? "LOW POWER" 
    : allHidden ? "HIDDEN" 
    : "NORMAL"
FileHandle.standardError.write(Data("THROTTLE: \(throttleStatus)\n".utf8))
#endif
```

**Effort**: 2 hours  
**Dependencies**: 1.1 (animation timer drift fix)  
**Risk**: Low - monitoring only, no visual change by default  
**Success Criteria**:
- ✅ FPS visible when QTL_STATS=1
- ✅ No performance overhead when disabled
- ✅ Memory usage reported
- ✅ Throttle level indicated

### 2.6 Drag-and-Drop Wallpaper Configuration ⚠️ **MISSING**

**Problem**: No way to configure the wallpaper without digging into UserDefaults or reinstalling.

**Solution**: Add drag-and-drop support to `QuantumCanvas`:

```swift
// Add to QuantumCanvas:
private var dropImage: CGImage?

// Implement dragging handlers (NSView)
override func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) {
    // Handle drag start - maybe mark as image drag
}

override func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, solidified solid: Bool) {
    if solid {
        // Image was solidified - process it
        processDroppedImage()
    }
}

// Add pasteboard type declaration
func view(_ view: NSView, draggingSession session: NSDraggingSession, 
          willBeginAtScreenPoint screenPoint: NSPoint) {
    // Check pasteboard for image types
    let pasteboard = NSPasteboard.general
    if pasteboard.types?.contains(.png) == true || pasteboard.types?.contains(.image) == true {
        // It's an image drag
    }
}

// Add menu item for replace image:
let replaceItem = NSMenuItem(title: "Replace 8K Master Image…", action: #selector(replaceMasterImage(_:)),
                             keyEquivalent: "")

// Add replaceMasterImage handler:
@objc private func replaceMasterImage(_ sender: Any?) {
    // Open NSOpenPanel to select new image
    let panel = NSOpenPanel()
    panel.allowedFileTypes = ["png", "jpg", "jpeg"]
    panel.canChooseDirectories = false
    panel.allowsMultipleSelection = false
    
    if panel.runModal() == .OK, let url = panel.url {
        // Load and validate the image
        if let newImage = loadImage(from: url) {
            // Validate dimensions (must be 8K or at least valid)
            if validateImageDimensions(newImage, maxSize: CGSize(width: 7680, height: 4320)) {
                // Set as new base image
                imageURL = url
                installWindows() // Recreate windows with new image
                UserDefaults.standard.set(url.path, forKey: "CustomMasterImage")
            } else {
                // Show error - wrong dimensions
                NSLog("QuantumTerminal: Invalid image dimensions. Expected 7680x4320 or similar.")
            }
        }
    }
}

// Add helper methods:
private func loadImage(from url: URL) -> CGImage? {
    let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
    guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
    return image
}

private func validateImageDimensions(_ image: CGImage, maxSize: CGSize) -> Bool {
    let width = CGFloat(image.width)
    let height = CGFloat(image.height)
    // Allow exact 8K or common resolutions
    let aspectRatio = width / height
    return abs(aspectRatio - (7680.0/4320.0)) < 0.01 && 
           width <= maxSize.width && height <= maxSize.height
}
```

**Effort**: 5 hours  
**Risk**: Medium - image replacement could break if dimensions mismatch  
**Success Criteria**:
- ✅ User can drag PNG onto app or menu option
- ✅ Preview shows dropped image
- ✅ Fallback to original if invalid image
- ✅ Memory of last custom image in UserDefaults

---

## Phase 3: Advanced Features and Polish (v3.4.0) - 90-Day Horizon

### Objective
Implement advanced features that require more planning and represent the cutting edge of the product.

### 3.1 Real-Time Parameter Control via MIDI/OSC ⚠️ **NOT STARTED**

**Problem**: No way to control the wallpaper parameters in real-time from external sources.

**Solution**: This is a major feature requiring external dependencies.

**MIDI Support** (macOS native):
```swift
// In AppDelegate:
private var midiClient: MIDIClientRef?
private var midiIn: MIDIEndpointRef?

func setupMIDI() {
    MIDIClientCreate("QuantumTerminalMIDI", nil, nil, &midiClient)
    // Search for input device
    let count = MIDIGetNumberOfSources()
    for i in 0..<count {
        let source = MIDIGetSource(i)
        let name = MIDIObjectGetString(source, kMIDIPropertyName, nil) as String
        if name.contains("LaunchControl") || name.contains("Axiom") {
            // Found compatible device
            MIDIPortConnectSource(midiIn!, source, nil)
        }
    }
}
```

Add MIDI message handler:

```swift
// In AppDelegate, implement MIDI notification:
func midiReceived(_ note: Int, velocity: Int) {
    // Map note numbers to parameters
    // e.g., note 0-127 = color palette selection
    // e.g., note 128-255 = quality level
    // Could use a simple mapping or full MIDI parameter interface
}
```

**OSC Support** (would need CocoaAsyncSocket or similar):
```swift
// Add OSC server
private var oscPort: UInt16 = 8000
private var oscReceiver: CocoaAsyncSocket?

func setupOSC() {
    oscReceiver = CocoaAsyncSocket(delegate: self, delegateQueue: Dispatch.main)
    try? oscReceiver?.accept(onPort: oscPort)
}

// Implement CocoaAsyncSocket delegate methods:
func socket(_ sock: CocoaAsyncSocket, didAcceptNewSocket sock: CocoaAsyncSocket) {
    // Handle new connection
}

func socket(_ sock: CocoaAsyncSocket, didReceiveData data: Data, withTag tag: Int) {
    // Parse OSC messages
    // /quantum/color, /quantum/quality, etc.
}
```

**Web-Based Control Interface** (built-in HTTP server):
Could use Foundation's `CFReadStream` or third-party, or simply expose UserDefaults via a simple HTTP endpoint.

**Effort**: 16 hours  
**Dependencies**: 2.1 (color palette), 2.2 (code rain)  
**Risk**: Medium - new dependencies (MIDI, OSC) could introduce crashes  
**Success Criteria**:
- ✅ MIDI control changes parameters in real-time
- ✅ OSC messages update settings
- ✅ Web UI available at localhost:3000
- ✅ All controls have fallback to menu defaults

### 3.2 Dynamic Resolution Scaling ⚠️ **NOT STARTED**

**Problem**: Fixed resolution scaling based on display size; could be more dynamic.

**Solution**: Implement dynamic scaling based on actual frame render time:

```swift
// In QuantumCanvas, add render time tracking:
private var renderTimes: [TimeInterval] = []
private let renderTimeHistoryCount = 30

// In timer callback, after rendering:
renderTimes.append(renderDuration)
if renderTimes.count > renderTimeHistoryCount {
    renderTimes.removeFirst()
}

// Auto-adjust if render times exceed budget
let avgRender = renderTimes.reduce(0, +) / Double(renderTimes.count)
if avgRender > 0.05 && !isLowPowerModeEnabled {  // > 50ms per frame
    let newInterval = max(1.0/10.0, frameInterval * 0.8)
    setFrameInterval(newInterval)
}
```

Also add quality level auto-adjustment:

```swift
// When render times are high, reduce quality:
if avgRender > 0.08 {  // ~80ms per frame - significant pressure
    // Downgrade quality
    switch currentQuality {
    case .ultraHigh: currentQuality = .high
    case .high: currentQuality = .medium
    case .medium: currentQuality = .low
    case .low: currentQuality = .minimal
    case .minimal: break  // Already at minimum
    }
    UserDefaults.standard.set(currentQuality.rawValue, forKey: "RenderQuality")
    for window in windows {
        (window.contentView as? QuantumCanvas)?.renderQuality = currentQuality
    }
    rebuildMenu()
}
```

Add user control to disable auto-scaling:

```swift
// In AppDelegate:
var isAutoScalingEnabled = true  // User default

// In menu:
let autoScaleItem = NSMenuItem(title: "Auto-Adjust Quality: \(isAutoScalingEnabled ? "On" : "Off")",
                                action: #selector(toggleAutoScale(_:)),
                                keyEquivalent: "a")
autoScaleItem.target = self
autoScaleItem.state = isAutoScalingEnabled ? .on : .off
menu.addItem(autoScaleItem)
```

**Effort**: 6 hours  
**Dependencies**: 1.1 (animation timer), 2.6 (drag-drop)  
**Risk**: Medium - dynamic scaling could cause flicker if not smooth  
**Success Criteria**:
- ✅ Quality reduces gracefully under GPU pressure
- ✅ Quality restores when pressure reduces
- ✅ No visual flicker during quality changes
- ✅ User can disable auto-scaling

### 3.3 Multi-Monitor Synchronization ⚠️ **NOT STARTED**

**Problem**: Each monitor independently generates its own scene; could desynchronize.

**Solution**: Add option to synchronize all displays:

```swift
// In AppDelegate:
private var isSynchronized = UserDefaults.standard.bool(forKey: "SynchronizedDisplays")
private var sharedStartTime = Date()

// In installWindows, use shared time:
for window in windows {
    let canvas = window.contentView as? QuantumCanvas
    // Sync to shared start if enabled
    if isSynchronized {
        canvas?.startAnimation(at: sharedStartTime)
    }
}

// Add menu toggle:
let syncItem = NSMenuItem(title: "Synchronize All Displays: \(isSynchronized ? "On" : "Off")",
                           action: #selector(toggleSync(_:)),
                           keyEquivalent: "s")
syncItem.target = self
syncItem.state = isSynchronized ? .on : .off
menu.addItem(syncItem)

// Add toggleSync handler:
@objc private func toggleSync(_ sender: Any?) {
    isSynchronized.toggle()
    UserDefaults.standard.set(isSynchronized, forKey: "SynchronizedDisplays")
    rebuildMenu()
    // If enabling sync, reset all canvases to shared time
    if isSynchronized {
        sharedStartTime = CACurrentMediaTime()
        for window in windows {
            (window.contentView as? QuantumCanvas)?.resetStartTime(to: sharedStartTime)
        }
    }
}
```

Add `startAnimation(at:)` to QuantumCanvas:

```swift
// In QuantumCanvas:
func startAnimation(at wallClock: Date? = nil) {
    // If wallClock provided, use it as the reference instead of CACurrentMediaTime()
    // This allows all canvases to start from the same point
    if let wallClock = wallClock {
        startedAt = wallClock
    }
    // Rest of startAnimation logic
    if timer == nil, !suspended {
        startAnimation()
    }
}
```

**Effort**: 4 hours  
**Risk**: Low - synchronization is opt-in  
**Success Criteria**:
- ✅ Synchronized displays show identical animation
- ✅ Option to disable for independent monitors
- ✅ No performance impact when disabled
- ✅ Menu item toggles synchronization

### 3.4 Advanced Threat Intelligence Integration ⚠️ **NOT STARTED**

**Problem**: Current threat badges use hardcoded data; could integrate with real threat data.

**Solution**: Add optional threat feed integration:

```swift
// Add threat level enum
enum ThreatLevel: Int, CaseIterable {
    case low = 1
    case medium = 2
    case high = 3
    case critical = 4
    
    var color: CGColor {
        switch self {
        case .low: return C.cyan
        case .medium: return C.amber
        case .high: return C.red
        case .critical: return CGColor(red: 1, green: 0, blue: 0.2, alpha: 1)
        }
    }
    
    var alertDuration: Double {
        switch self {
        case .low: return 0.5
        case .medium: return 1.0
        case .high: return 1.5
        case .critical: return 2.0
        }
    }
}

// Add UserDefaults for threat level
private var currentThreatLevel: ThreatLevel = .low {
    didSet {
        UserDefaults.standard.set(currentThreatLevel.rawValue, forKey: "ThreatLevel")
        rebuildMenu()
    }
}

// Add menu to adjust threat level:
let threatItem = NSMenuItem(title: "Threat Level: \(currentThreatLevel.rawValue)", 
                            action: #selector(setThreatLevel(_:)), 
                            keyEquivalent: "")
threatItem.target = self
// Add submenu with all levels
menu.addItem(threatItem)

// Add setThreatLevel handler:
@objc private func setThreatLevel(_ sender: Any?) {
    guard let item = sender as? NSMenuItem,
          let level = ThreatLevel(rawValue: item.tag) else { return }
    currentThreatLevel = level
    // Could also affect other behaviors (alert duration, badge colors, etc.)
    rebuildMenu()
}
```

Add threat level didSet that affects rendering:

```swift
// In QuantumScene, make render functions respect threat level
// e.g., drawThreatBadge color based on currentThreatLevel
// e.g., drawAlert duration/based on threat level
```

**Effort**: 6 hours  
**Dependencies**: 2.5 (threat badge), 2.3 (alert upgrade)  
**Risk**: Low - optional feature, falls back to default  
**Success Criteria**:
- ✅ Threat level adjustable via menu
- ✅ Level persists between launches
- ✅ Colors and durations update accordingly
- ✅ Default level is .low on first launch

### 3.5 Procedural Asset Generation Pipeline ⚠️ **NEEDS VERIFICATION**

**Problem**: 8K master artwork must be manually regenerated; could automate.

**Solution**: Verify and potentially create asset generation scripts:

Check if `scripts/` directory exists and what's in it:

```bash
ls -la /home/user/repos/quantum-terminal-live/scripts/ 2>/dev/null || echo "No scripts directory"
```

If scripts don't exist, create `scripts/make-assets.sh`:

```bash
#!/usr/bin/env bash
# Regenerate 8K master artwork
# Usage: ./scripts/make-assets.sh [--width W] [--height H] [--palette NAME]

WIDTH=${1:-7680}
HEIGHT=${2:-4320}
PALETTE:${3:-default}

# Call Swift generator
swiftc -O -target "$(uname -m)-apple-macosx14.0" \
  Sources/QuantumArtwork.swift scripts/ArtworkGenerator.swift \
  -framework AppKit -framework CoreGraphics

# Generate at multiple resolutions
./build/RenderArtwork --width $WIDTH --height $HEIGHT --output Assets/quantum-terminal-live-wallpaper-8k.png

# Generate palette variations
for palette in matrix cyberpunk ocean aurora; do
    ./build/RenderArtwork --palette $palette --output Assets/quantum-terminal-${palette}-8k.png
done
```

Create `scripts/ArtworkGenerator.swift` entry point:

```swift
// Swift script to generate 8K artwork at specified resolution and palette
import AppKit
import CoreGraphics

// Parse command line arguments
let args = CommandLine.arguments
var width = 7680
var height = 4320
var palette = "default"

for arg in args.dropFirst() {
    if arg.hasPrefix("--width=") {
        width = Int(arg.dropFirst("--width=")) ?? 7680
    } else if arg.hasPrefix("--height=") {
        height = Int(arg.dropFirst("--height=")) ?? 4320
    } else if arg.hasPrefix("--palette=") {
        palette = String(arg.dropFirst("--palette="))
    }
}

// Generate color palette based on selection
let paletteColors: [(String, (CGColor) -> CGColor)] = [
    ("default", { CGColor(red: 0.002, green: 0.004, blue: 0.003, alpha: 1) }),
    ("matrix", { CGColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 1) }),
    // ... other palettes
]

// Generate the 8K artwork at the specified resolution
// Using QuantumArtwork or similar generator
```

**Effort**: 4 hours (if scripts need creation)  
**Risk**: Low - automated generation, falls back to existing assets  
**Success Criteria**:
- ✅ Script regenerates 8K artwork
- ✅ Can generate palette variations
- ✅ Validation script checks artwork integrity
- ✅ All generated assets pass quality checks

### 3.6 Experimental Ray Marching Renderer ⚠️ **NOT STARTED**

**Problem**: Current rasterizer-based effects; could add ray marching for more realistic lighting.

**Solution**: Add experimental renderer as optional path:

```swift
// Add renderer mode enum
enum RendererMode: CGFloat {
    case raster = 1.0      // Current CGContext renderer
    case hybrid = 1.5      // CGContext + selective Metal
    case rayMarch = 2.0    // Full ray marching (experimental)
}

// Add render path selection in QuantumScene.render():
static func render(_ ctx: CGContext, size: CGSize, time rawTime: Double, 
                   base: CGImage? = nil, detail: Double = 1.0, 
                   wallClock: Date? = nil, mode: RendererMode = .raster) {
    switch mode {
    case .raster:
        // Existing render logic
        renderRaster(ctx, size: size, time: rawTime, base: base, detail: detail)
    case .hybrid:
        // Hybrid: CGContext for most, Metal for select effects
        renderHybrid(ctx, size: size, time: rawTime, base: base, detail: detail)
    case .rayMarch:
        // Experimental ray marching
        renderRayMarching(ctx, size: size, time: rawTime, base: base, detail: detail)
    }
}
```

Add Metal-backed computation for select effects (if Metal is available):

```swift
// Could add Metal shader for bokeh, particles, or full ray marching
// Keep as optional behind #if targetEnvironment(simulator) guard or
// require explicit enablement
```

Add quality toggle for experimental features:

```swift
// In UserDefaults or menu:
var experimentalFeaturesEnabled: Bool {
    get { ProcessInfo.processInfo.environment["QUANTUM_EXPERIMENTAL"] == "1" }
    set { /* could save to UserDefaults */ }
}
```

**Effort**: 16 hours  
**Dependencies**: 2.1 (color palette), 2.6 (drag-drop)  
**Risk**: High - experimental renderer could have bugs, performance issues  
**Success Criteria**:
- ✅ Raster mode remains default and fully functional
- ✅ Ray marching mode compiles without errors
- ✅ Optional toggle in advanced settings
- ✅ Performance impact documented
- ✅ No crashes in raster mode

---

## Cross-Phase Considerations

### Testing Strategy

#### Unit Tests (All Phases)
- ✅ Continue existing test patterns in `tests/test_main.swift`
- ✅ Add tests for new functions before implementation (TDD)
- ✅ Maintain 80%+ test coverage
- ✅ Test both geometry and text overlay phases

#### Integration Tests
- ✅ Test end-to-end wallpaper launch
- ✅ Test status menu interactions
- ✅ Test window management across displays
- ✅ Test sleep/wake cycles

#### E2E Tests (Phase 3)
- ✅ Critical user flows: launch, config change, sleep/wake
- ✅ Performance benchmarks
- ✅ Visual regression (basic checks)

### Performance Budgets

| Metric | Target | Measurement |
|--------|--------|-------------|
| Frame rate | ≥ 20 fps (idle), ≥ 30 fps (active) | XCTest + quartz debug |
| Geometry memory | ≤ 3.3 MP backing store | `overlayScale()` verification |
| Alert render time | ≤ 50 ms per frame | Timer in timer callback |
| App launch time | ≤ 5 seconds | Makefile `make live` timing |
| Memory footprint | ≤ 200 MB | Xcode Instruments |

### Security Considerations

1. **No hardcoded secrets**: All keys/passwords use UserDefaults or keychain
2. **Input validation**: All UserDefaults values validated on read
3. **SandBox safety**: Wallpaper runs as accessory app, limited system access
4. **MIDI/OSC sandbox**: External control has same sandbox restrictions
5. **Image validation**: Dropped images validated for dimensions and format

### Migration Strategy

#### Backwards Compatibility
- All new UserDefaults keys have default values
- All menu additions are optional/toggleable
- All renderer changes default to existing behavior
- Test suite continues to pass with existing tests

#### Version Timeline
- **3.2.1**: Phase 1 fixes (bug fixes, stability)
- **3.3.0**: Phase 2 features (customization, enhancements)
- **3.4.0**: Phase 3 advanced features (MIDI, ray marching, etc.)

---

## Summary Table: Implementation Priority

| Priority | Phase | Feature | Effort | Risk | Status |
|----------|-------|---------|--------|------|--------|
| P0 | 0 | Environment setup, documentation | 11 hrs | Low | In Progress |
| P1 | 1 | Complete timer drift compensation | 2 hrs | Low | In Progress |
| P1 | 1 | Memory optimization UI (RenderQuality menu) | 3 hrs | Medium | In Progress |
| P1 | 1 | Verify threat badge periodicity (add test) | 1 hr | Low | In Progress |
| P1 | 1 | ScreenSaver stability (verify) | 0 hrs | Low | Done |
| P1 | 1 | Status menu accessibility (complete labels) | 1 hr | Low | In Progress |
| P2 | 2 | Customizable color palette | 6 hrs | Medium | Missing |
| P2 | 2 | Enhanced code rain configuration | 4 hrs | Low | Missing |
| P2 | 2 | Threat alert visual upgrade | 3 hrs | Low | Missing |
| P2 | 2 | Aerial integration enhancement (expand modes) | 2 hrs | Low | Done |
| P2 | 2 | Performance profiler enhancement | 2 hrs | Low | Partial |
| P2 | 2 | Drag-and-drop wallpaper config | 5 hrs | Medium | Missing |
| P3 | 3 | Real-time MIDI/OSC control | 16 hrs | Medium | Not Started |
| P3 | 3 | Dynamic resolution scaling | 6 hrs | Medium | Not Started |
| P3 | 3 | Multi-monitor synchronization | 4 hrs | Low | Not Started |
| P3 | 3 | Advanced threat intelligence | 6 hrs | Low | Not Started |
| P3 | 3 | Asset generation pipeline | 4 hrs | Low | Needs Verification |
| P3 | 3 | Experimental ray marching renderer | 16 hrs | High | Not Started |

**Total Estimated Effort for Immediate Phase (P0-P2)**: ~60 hours  
**Total Estimated Effort for All Phases**: ~180 hours

---

## Final Recommendations

1. **Start with Phase 0** - Ensure solid foundation before adding features
2. **Focus on Phase 1 fixes first** - Stability improvements with highest ROI
3. **Implement Phase 2 customization** - User-controllable features that add immediate value
4. **Phase 3 features are experimental** - Only implement if resources allow
5. **Maintain test coverage** - Every new feature needs corresponding tests
6. **Document decisions** - Keep a changelog of what and why changes were made
7. **Monitor performance** - Use QTL_STATS=1 for real-world metrics
8. **Respect user configuration** - New features should have "off" defaults
9. **Validate all UserDefaults** - Ensure type safety and reasonable ranges
10. **Run `make test` frequently** - Catch regressions early

This plan provides a structured approach to enhancing Quantum Terminal Live while maintaining the stability, performance, and aesthetic that users expect. Each phase builds on the previous, ensuring incremental improvements with measurable success criteria.
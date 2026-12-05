# Implementation Plan: Quantum Terminal Live Enhancements

## Overview

This plan outlines prioritized enhancements for **Quantum Terminal Live**, a macOS live wallpaper with Matrix/hacker terminal aesthetic featuring 8K procedural artwork, 30-second seamless animation loops, and animated overlay elements (radar, energy rings, terminal console, code rain, threat alerts, Aerial screen saver integration).

**Current Version**: 3.2.0  
**Language**: Swift  
**Testing**: Custom XCTest-style framework in `tests/`  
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

## Phase 1: Critical Fixes and Improvements (30-Day Horizon)

### Objective
Address immediate issues, improve stability, and enhance existing functionality with low risk.

### 1.1 Fix Animation Timer Drift (QuantumCanvas.swift)
**File**: `Sources/QuantumTerminalLive.swift` - `startAnimation()` method

**Problem**: Animation timer can drift over time, causing frame rate inconsistency and visual artifacts.

**Solution**: 
- Implement frame timing compensation using `tolerance` and `targetTimestamp`
- Add optional telemetry via `QTL_STATS` environment variable (already partially implemented)
- Add frame interval adjustment based on measured tick duration

**Specific Changes**:
```swift
// In startAnimation(), after timer creation:
animationTimer.tolerance = frameInterval * 0.1
// Add timestamp tracking:
var lastTimestamp = CACurrentMediaTime()
timer = Timer(timeInterval: frameInterval, repeats: true) { [weak self] _ in
    guard let self else { return }
    let now = CACurrentMediaTime()
    let elapsed = now - lastTimestamp
    let target = self.frameInterval
    // Compensate: if we finished early, schedule next slightly late
    // if we finished late, schedule next slightly early
    let adjustedInterval = target - (elapsed - target)
    self.timer?.fireDate = now + max(0, adjustedInterval)
    lastTimestamp = CACurrentMediaTime()
    // ... rest of tick
}
```

**Effort**: 4 hours  
**Dependencies**: None  
**Risk**: Low - timer adjustments are well-understood  
**Success Criteria**: 
- ✅ Timer drift < 1% over 5-minute period (measured with QTL_STATS=1)
- ✅ No visual stutter or frame repetition

### 1.2 Enhance Idle Detection (QuantumTerminalLive.swift)
**File**: `Sources/QuantumTerminalLive.swift` - `idleSeconds()` and `applyIdleDim()`

**Problem**: Current idle detection only tracks keyboard events (.keyDown). Missing mouse/tablet events can prevent proper dimming.

**Solution**: 
- Track multiple event types: .keyDown, .mouseMoved, .mouseDragged, .tabletPoint, .tabletProximity
- Use minimum across all event types as activity proxy
- Add user preference to select which event types to track

**Specific Changes**:
```swift
private let trackedEventTypes: CGEventType = [
    .keyDown, .keyUp, .mouseMoved, .mouseDragged,
    .tabletPoint, .tabletProximity
]

private func idleSeconds() -> Double {
    // Track minimum across all event types
    var minSeconds = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
    for eventType in trackedEventTypes where eventType != .keyDown {
        let seconds = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: eventType)
        minSeconds = min(minSeconds, seconds)
    }
    return minSeconds
}
```

**Effort**: 3 hours  
**Dependencies**: None  
**Risk**: Low - extends existing idle detection  
**Success Criteria**:
- ✅ Mouse activity correctly triggers idle reset
- ✅ Tablet/stylus activity correctly triggers idle reset
- ✅ No regression in keyboard-based idle detection

### 1.3 Memory Optimization for Large Displays (QuantumScene.swift)
**File**: `Sources/QuantumScene.swift` - `overlayScale()` function

**Problem**: On very large displays (4K+, 6K+), the geometry render backing store can exceed memory budget.

**Solution**: 
- Add adaptive quality level based on display size
- Implement mipmapping for large displays
- Add preview quality mode for multi-monitor setups

**Specific Changes**:
```swift
// Add quality level enum
enum RenderQuality: CGFloat {
    case ultraHigh = 1.0   // Full resolution, all effects
    case high = 0.85       // Most effects, slight scale down
    case medium = 0.70     // Reduced effects, moderate scale
    case low = 0.55        // Minimal effects, significant scale
    case minimal = 0.35    // Essential effects only
}

// Modify overlayScale to consider quality:
static func overlayScale(for size: CGSize, backingScale: CGFloat, quality: RenderQuality = .high) -> CGFloat {
    let points = max(1.0, size.width * size.height)
    let ideal = sqrt(3_300_000.0 / points) * quality.rawValue
    return min(backingScale, ideal)
}
```

Add a `RenderQuality` user default controllable via the status menu.

**Effort**: 5 hours  
**Dependencies**: None  
**Risk**: Medium - affects visual quality on large displays  
**Success Criteria**:
- ✅ 6K display uses ≤ 3.3 MP geometry budget
- ✅ User can toggle quality levels via menu
- ✅ No crashes on large displays

### 1.4 Improve Threat Badge Periodicity (QuantumScene.swift)
**File**: `Sources/QuantumScene.swift` - `drawThreatBadge()` and `alertEnvelope()`

**Problem**: Threat badge animation may not perfectly synchronize with alert window, causing visual inconsistency.

**Solution**: 
- Ensure threat badge uses same normalized time as alert envelope
- Add unit tests for badge-envelope synchronization
- Add debug mode to visualize badge state

**Specific Changes**:
```swift
// In drawThreatBadge, ensure time normalization matches alert envelope:
static func drawThreatBadge(_ ctx: CGContext, size: CGSize, time: Double, phase: OverlayPhase) {
    let t = normalizedTime(time)  // Already used internally
    // ... existing badge logic using t
}
```

Add test verifying badge state at alert boundaries.

**Effort**: 3 hours  
**Dependencies**: None  
**Risk**: Low - internal time normalization  
**Success Criteria**:
- ✅ Badge state matches alert envelope at all time points
- ✅ No visual desync between badge and alert
- ✅ Tests pass for badge periodicity

### 1.5 ScreenSaver Rendering Stability (QuantumTerminalScreenSaver.swift)
**File**: `Sources/QuantumTerminalScreenSaver.swift`

**Problem**: Screen saver may have rendering issues or performance problems.

**Solution**: 
- Add frame rate monitoring
- Implement proper cleanup on deinit
- Add preview mode support
- Fix potential retain cycles

**Specific Changes**:
```swift
// Add deinit cleanup:
deinit {
    // Remove any observers if still active
    // Invalidate any timers
}

// Add frame rate tracking:
private var frameCount = 0
private var lastFPSUpdate = CACurrentMediaTime()
override func draw(_ rect: NSRect) {
    frameCount += 1
    let now = CACurrentMediaTime()
    if now - lastFPSUpdate >= 1.0 {
        print("Screensaver FPS: \(frameCount)")
        frameCount = 0
        lastFPSUpdate = now
    }
    // ... existing draw code
}
```

**Effort**: 3 hours  
**Dependencies**: None  
**Risk**: Low - screensaver-specific improvements  
**Success Criteria**:
- ✅ Screensaver renders without errors
- ✅ FPS logged and reasonable (≥ 20 fps)
- ✅ No memory leaks on deinit

### 1.6 Status Menu Accessibility (QuantumTerminalLive.swift)
**File**: `Sources/QuantumTerminalLive.swift` - `setupStatusItem()` and `rebuildMenu()`

**Problem**: Status menu items may not be fully accessible with VoiceOver.

**Solution**: 
- Add accessibility labels to all menu items
- Add keyboard shortcuts tooltips
- Ensure proper menu item states

**Specific Changes**:
```swift
// Add accessibility labels
button.accessibilityLabel = "Quantum Terminal Live status bar button"
pauseItem.accessibilityLabel = userPaused ? "Resume Animation" : "Pause Animation"
pauseItem.accessibilityHint = "Toggle animation on/off"
dimItem.accessibilityLabel = dimWhenIdle ? "Dim When Idle On" : "Dim When Idle Off"
```

Add `NSAccessibility` constants where missing.

**Effort**: 2 hours  
**Dependencies**: None  
**Risk**: Low - accessibility improvements  
**Success Criteria**:
- ✅ VoiceOver reads all menu items correctly
- ✅ Keyboard navigation works through menu
- ✅ No accessibility warnings in console

---

## Phase 2: Feature Enhancements (60-Day Horizon)

### Objective
Add new features and significant improvements that enhance the user experience.

### 2.1 Customizable Color Palette (QuantumScene.swift, QuantumArtwork.swift)

**Problem**: Current color palette is hardcoded with limited customization options.

**Solution**: 
- Add user-configurable color palette via UserDefaults
- Implement palette presets (Matrix, Cyberpunk, Ocean, Aurora)
- Add "randomize" option for unique looks

**Specific Changes**:

Create `ColorPalette` struct in `QuantumScene.swift`:
```swift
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
}
```

Add menu items to switch palettes.

**Effort**: 8 hours  
**Dependencies**: 1.3 (memory optimization)  
**Risk**: Medium - color changes affect many rendering functions  
**Success Criteria**:
- ✅ User can switch palettes via status menu
- ✅ All color references use the palette
- ✅ Presets work correctly across all display sizes
- ✅ Tests pass for palette switching

### 2.2 Enhanced Code Rain Customization (QuantumScene.swift)

**Problem**: Code rain parameters (density, speed, glyph set) are fixed.

**Solution**: 
- Add user preferences for code rain density
- Allow custom glyph sets
- Add "code rain density" slider in menu

**Specific Changes**:
```swift
// Add code rain configuration struct
struct CodeRainConfig {
    var density: CGFloat = 1.0      // 0.0 to 1.0
    var speed: Double = 1.0         // Base speed multiplier
    var glyphSet: [Character] = CodeRainGlyphs
    var trailCount: Int = 3
    var activityReaction: CGFloat = 0.4
}
```

Add UserDefaults key `codeRainConfig` and menu to adjust.

**Effort**: 6 hours  
**Dependencies**: None  
**Risk**: Low - code rain is already parameterized  
**Success Criteria**:
- ✅ Density slider adjusts rain density
- ✅ Glyph set can be customized
- ✅ Speed adjustment works
- ✅ Default config restores on app restart

### 2.3 Threat Alert Visual Upgrade (QuantumScene.swift)

**Problem**: Current threat alert is basic; could benefit from visual enhancement.

**Solution**: 
- Add pulsing effect to alert area
- Add subtle background distortion during alert
- Add alert countdown timer display

**Specific Changes** in `drawAlert()`:
```swift
// Add pulsing alert effect
static func drawAlert(_ ctx: CGContext, size: CGSize, time: Double, phase: OverlayPhase) {
    let t = normalizedTime(time)
    let alertProgress = alertEnvelope(at: t)
    
    // Only draw if alert is active
    guard alertProgress > 0.01 else { return }
    
    // Pulsing overlay
    let pulseScale = 1.0 + 0.05 * sin(time * omega * 10)  // 10 cycles per loop
    let alertAlpha = min(0.3, alertProgress * 0.3)
    
    // Draw subtle distortion behind alert area
    ctx.saveGState()
    ctx.setBlendMode(.screen)
    ctx.setFillColor(CGColor(red: 1, green: 0.14, blue: 0.4, alpha: alertAlpha))
    // ... pulse effect
    ctx.restoreGState()
    
    // Draw remaining alert logic...
}
```

**Effort**: 5 hours  
**Dependencies**: 1.4 (threat badge periodicity)  
**Risk**: Low - enhances existing alert functionality  
**Success Criteria**:
- ✅ Alert has subtle pulsing visual effect
- ✅ Does not distract from main content
- ✅ Performance impact minimal (< 1% frame time)
- ✅ Optional toggle in menu

### 2.4 Aerial Screen Saver Integration Enhancement (QuantumTerminalScreenSaver.swift)

**Problem**: Aerial integration is basic; could add more features.

**Solution**: 
- Add Aerial theme selection
- Add transition effects between Aerial and Quantum Terminal
- Add resolution optimization for Aerial mode

**Specific Changes**:
```swift
// Add Aerial mode enum
enum AerialMode: String, CaseIterable {
    case automatic = "Automatic"
    case day = "Day"
    case night = "Night" 
    case satellite = "Satellite"
    case cities = "Cities"
    case mountains = "Mountains"
}

// Add Aerial mode to menu
let aerialItem = NSMenuItem(title: "Aerial Mode: \(AerialMode.automatic.rawValue)",
                            action: #selector(setAerialMode(_:)),
                            keyEquivalent: "")
```

Add UserDefaults for mode selection.

**Effort**: 4 hours  
**Dependencies**: None  
**Risk**: Low - extends existing Aerial integration  
**Success Criteria**:
- ✅ User can select Aerial mode from menu
- ✅ Mode persists between launches
- ✅ All Aerial modes available
- ✅ No crashes when Aerial not installed

### 2.5 Performance Profiler and Monitoring (QuantumTerminalLive.swift)

**Problem**: No real-time performance monitoring during live wallpaper use.

**Solution**: 
- Add real-time FPS display in status item or overlay
- Add memory usage monitor
- Add throttle level indicator
- Export metrics when QTL_STATS=1

**Specific Changes** in `QuantumCanvas`:
```swift
// Add FPS tracking to timer:
let statsEnabled = ProcessInfo.processInfo.environment["QTL_STATS"] == "1"
var frameCount = 0
var frameStart = CACurrentMediaTime()

// In timer callback:
frameCount += 1
let now = CACurrentMediaTime()
let elapsed = now - frameStart
if elapsed >= 1.0 {
    let fps = String(format: "FPS: %.1f", Double(frameCount) / elapsed)
    frameCount = 0
    frameStart = now
    // Could display in debug output or overlay
    FileHandle.standardError.write(Data("\(fps)\n".utf8))
}
```

**Effort**: 4 hours  
**Dependencies**: 1.1 (animation timer drift fix)  
**Risk**: Low - monitoring only, no visual change by default  
**Success Criteria**:
- ✅ FPS visible when QTL_STATS=1
- ✅ No performance overhead when disabled
- ✅ Memory usage reported
- ✅ Throttle level indicated

### 2.6 Drag-and-Drop Wallpaper Configuration (QuantumTerminalLive.swift)

**Problem**: No way to configure the wallpaper without digging into UserDefaults or reinstalling.

**Solution**: 
- Add drag-and-drop support for custom 8K artwork
- Add "Replace Master Image" menu option
- Add preview of dropped image

**Specific Changes**:
```swift
// Add pasteboard type declaration
func view(_ view: NSView, draggingSession session: NSDraggingSession, willBeginAtScreenPoint screenPoint: NSPoint) {
    // Handle drag start
}

func view(_ view: NSView, draggingSession session: NSDraggingSession, endedAt screenPoint: NSDraggingSession, solidified solid: Bool) {
    // Handle drop
}

// Add menu item
let replaceItem = NSMenuItem(title: "Replace 8K Master Image…", action: #selector(replaceMasterImage(_:)),
                             keyEquivalent: "")
```

**Effort**: 6 hours  
**Dependencies**: None  
**Risk**: Medium - image replacement could break if dimensions mismatch  
**Success Criteria**:
- ✅ User can drag PNG onto app or menu option
- ✅ Preview shows dropped image
- ✅ Fallback to original if invalid image
- ✅ Memory of last custom image in UserDefaults

---

## Phase 3: Advanced Features and Polish (90-Day Horizon)

### Objective
Implement advanced features that require more planning and represent the cutting edge of the product.

### 3.1 Real-Time Parameter Control via MIDI/OSC (QuantumTerminalLive.swift)

**Problem**: No way to control the wallpaper parameters in real-time from external sources.

**Solution**: 
- Add MIDI input support for knob/fader control
- Add OSC (Open Sound Control) support for network control
- Add web-based control interface

**Specific Changes**:

Add MIDI support (macOS native):
```swift
// In AppDelegate:
private var midiClient: MIDIClientRef?
private var nowPlayingEndpoint: MIDIEndpointRef?

func setupMIDI() {
    MIDIClientCreate("QuantumTerminalMIDI", nil, nil, &midiClient)
    // Search for input device
    let count = MIDIGetNumberOfSources()
    for i in 0..<count {
        let source = MIDIGetSource(i)
        let name = MIDIObjectGetString(source, kMIDIPropertyName, nil)
        if name.contains("LaunchControl") || name.contains("Axiom") {
            // Found compatible device
            MIDIPortConnectSource(midiIn!, source, nil)
        }
    }
}
```

Add OSC support using CocoaAsyncSocket:
```swift
// Add OSC server
private var oscPort: UInt16 = 8000
private var oscReceiver: CocoaAsyncSocket?

func setupOSC() {
    oscReceiver = CocoaAsyncSocket(delegate: self, delegateQueue: Dispatch.main)
    try? oscReceiver?.accept(onPort: oscPort)
}
```

**Effort**: 12 hours  
**Dependencies**: 2.1 (color palette), 2.2 (code rain)  
**Risk**: Medium - new dependencies (MIDI, OSC) could introduce crashes  
**Success Criteria**:
- ✅ MIDI control changes parameters in real-time
- ✅ OSC messages update settings
- ✅ Web UI available at localhost:3000
- ✅ All controls have fallback to menu defaults

### 3.2 Dynamic Resolution Scaling (QuantumScene.swift, QuantumCanvas.swift)

**Problem**: Fixed resolution scaling based on display size; could be more dynamic.

**Solution**: 
- Implement dynamic scaling based on actual frame render time
- Auto-adjust quality when other apps demand GPU resources
- Add "performance mode" that reduces quality when needed

**Specific Changes** in `QuantumCanvas.setFrameInterval()`:
```swift
// Track render times and auto-adjust
private var renderTimes: [TimeInterval] = []
private let renderTimeHistoryCount = 30

func setFrameInterval(_ interval: TimeInterval) {
    // ... existing code
    
    // After render, track time:
    renderTimes.append(renderDuration)
    if renderTimes.count > renderTimeHistoryCount {
        renderTimes.removeFirst()
    }
    
    // Auto-adjust if render times exceed budget
    let avgRender = renderTimes.reduce(0, +) / Double(renderTimes.count)
    if avgRender > 0.05 && !isLowPowerModeEnabled {  // > 50ms per frame
        // Reduce quality
        let newInterval = max(1.0/10.0, interval * 0.8)
        setFrameInterval(newInterval)
    }
}
```

**Effort**: 8 hours  
**Dependencies**: 1.1 (animation timer), 2.6 (drag-drop)  
**Risk**: Medium - dynamic scaling could cause flicker if not smooth  
**Success Criteria**:
- ✅ Quality reduces gracefully under GPU pressure
- ✅ Quality restores when pressure reduces
- ✅ No visual flicker during quality changes
- ✅ User can disable auto-scaling

### 3.3 Multi-Monitor Synchronization (QuantumTerminalLive.swift)

**Problem**: Each monitor independently generates its own scene; could desynchronize.

**Solution**: 
- Add option to synchronize all displays
- Add shared loop state across displays
- Add "mirror mode" for identical wallpaper on all screens

**Specific Changes** in `AppDelegate`:
```swift
// Add synchronization state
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

// Add menu toggle
let syncItem = NSMenuItem(title: "Synchronize All Displays: \(isSynchronized ? "On" : "Off")",
                           action: #selector(toggleSync(_:)),
                           keyEquivalent: "s")
syncItem.state = isSynchronized ? .on : .off
menu.addItem(syncItem)
```

**Effort**: 6 hours  
**Dependencies**: None  
**Risk**: Low - synchronization is opt-in  
**Success Criteria**:
- ✅ Synchronized displays show identical animation
- ✅ Option to disable for independent monitors
- ✅ No performance impact when disabled
- ✅ Menu item toggles synchronization

### 3.4 Advanced Threat Intelligence Integration (QuantumScene.swift)

**Problem**: Current threat badges use hardcoded data; could integrate with real threat data.

**Solution**: 
- Add optional threat feed integration
- Add "threat level" dynamic adjustment
- Add configurable alert patterns

**Specific Changes** in `QuantumScene.C`:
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
```

Add menu to adjust threat level.

**Effort**: 10 hours  
**Dependencies**: 2.5 (threat badge), 2.3 (alert upgrade)  
**Risk**: Low - optional feature, falls back to default  
**Success Criteria**:
- ✅ Threat level adjustable via menu
- ✅ Level persists between launches
- ✅ Colors and durations update accordingly
- ✅ Default level is .low on first launch

### 3.5 Procedural Asset Generation Pipeline (scripts/)

**Problem**: 8K master artwork must be manually regenerated; could automate.

**Solution**: 
- Add script to regenerate artwork at different resolutions
- Add script to generate color palette variations
- Add script to validate artwork integrity

**Specific Changes** in `scripts/make-assets.sh`:
```bash
#!/usr/bin/env bash
# Regenerate 8K master artwork
# Usage: ./scripts/make-assets.sh [--width W] [--height H] [--palette NAME]

WIDTH=${1:-7680}
HEIGHT:${2:-4320}
PALETTE:${3:-default}

# Call Swift generator
swiftc -O -target "$(uname -m)-apple-macosx14.0" \
  Sources/QuantumArtwork.swift scripts/ArtworkGenerator.swift \
  -o build/RenderArtwork \
  -framework AppKit -framework CoreGraphics

# Generate at multiple resolutions
./build/RenderArtwork --width $WIDTH --height $HEIGHT --output Assets/quantum-terminal-live-wallpaper-8k.png

# Generate palette variations
for palette in matrix cyberpunk ocean aurora; do
    ./build/RenderArtwork --palette $palette --output Assets/quantum-terminal-${palette}-8k.png
done
```

Create `scripts/ArtworkGenerator.swift` entry point.

**Effort**: 8 hours  
**Dependencies**: None  
**Risk**: Low - automated generation, falls back to existing assets  
**Success Criteria**:
- ✅ Script regenerates 8K artwork
- ✅ Can generate palette variations
- ✅ Validation script checks artwork integrity
- ✅ All generated assets pass quality checks

### 3.6 Experimental Ray Marching Renderer (QuantumScene.swift)

**Problem**: Current rasterizer-based effects; could add ray marching for more realistic lighting.

**Solution**: 
- Add experimental ray marching renderer as optional path
- Add Metal-backed computation for performance
- Add quality toggle for experimental features

**Specific Changes** in `QuantumScene.swift`:
```swift
// Add renderer mode enum
enum RendererMode: CGFloat {
    case raster = 1.0      // Current CGContext renderer
    case hybrid = 1.5      // CGContext + selective Metal
    case rayMarch = 2.0    // Full ray marching (experimental)
}

// Add render path selection
static func render(_ ctx: CGContext, size: CGSize, time rawTime: Double, 
                   base: CGImage? = nil, detail: Double = 1.0, 
                   wallClock: Date? = nil, mode: RendererMode = .raster) {
    // ... select rendering path based on mode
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

| Priority | Phase | Feature | Effort | Risk |
|----------|-------|---------|--------|------|
| P0 | 0 | Environment setup, documentation | 11 hrs | Low |
| P1 | 1 | Animation timer drift fix | 4 hrs | Low |
| P1 | 1 | Enhanced idle detection | 3 hrs | Low |
| P1 | 1 | Memory optimization for large displays | 5 hrs | Medium |
| P1 | 1 | Threat badge periodicity | 3 hrs | Low |
| P1 | 1 | ScreenSaver stability | 3 hrs | Low |
| P1 | 1 | Status menu accessibility | 2 hrs | Low |
| P2 | 2 | Customizable color palette | 8 hrs | Medium |
| P2 | 2 | Enhanced code rain | 6 hrs | Low |
| P2 | 2 | Threat alert visual upgrade | 5 hrs | Low |
| P2 | 2 | Aerial integration enhancement | 4 hrs | Low |
| P2 | 2 | Performance profiler | 4 hrs | Low |
| P2 | 2 | Drag-drop wallpaper config | 6 hrs | Medium |
| P3 | 3 | MIDI/OSC control | 12 hrs | Medium |
| P3 | 3 | Dynamic resolution scaling | 8 hrs | Medium |
| P3 | 3 | Multi-monitor sync | 6 hrs | Low |
| P3 | 3 | Threat intelligence | 10 hrs | Low |
| P3 | 3 | Asset generation pipeline | 8 hrs | Low |
| P3 | 3 | Ray marching renderer | 16 hrs | High |

**Total Estimated Effort**: ~180 hours across all phases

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

This plan provides a structured approach to enhancing Quantum Terminal Live while maintaining the stability, performance, and aesthetic that users expect. Each phase builds on the previous, ensuring incremental improvements with measurable success criteria.

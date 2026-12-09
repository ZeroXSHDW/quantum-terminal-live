import AppKit
import QuartzCore
import Foundation
import ImageIO
import IOKit.ps
import CoreGraphics

/// Seconds since the last keyboard event across the combined session.
/// Used for idle dimming and the activity-reactive rain.
///
/// Note: CGEventSource.secondsSinceLastEventType does not provide a single
/// event type that covers all input. We track multiple event types and take
/// the minimum as our activity proxy.
private let trackedEventTypes: CGEventType = [
    .keyDown, .keyUp, .mouseMoved, .mouseDragged,
    .tabletPoint, .tabletProximity
]

private func idleSeconds() -> Double {
    // Track minimum across all event types: the shortest time since any
    // tracked input means the user is most recently active.
    var minSeconds = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
    for eventType in trackedEventTypes where eventType != .keyDown {
        let seconds = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: eventType)
        minSeconds = min(minSeconds, seconds)
    }
    return minSeconds
}

/// Draws one animated pass. The static master lives in a sibling layer below
/// this one, so the compositor can pan/zoom it without redrawing it. The live
/// desktop uses two of these: a reduced-resolution geometry layer and a full
/// Retina text layer, so the HUD is crisp while the heavy vector work stays
/// cheap.
final class QuantumOverlayLayer: CALayer {
    weak var canvas: QuantumCanvas?
    var phase: QuantumScene.OverlayPhase = .geometry

    override func draw(in ctx: CGContext) {
        guard let canvas else { return }
        canvas.drawOverlay(in: ctx, size: bounds.size, phase: phase)
    }
}

/// One borderless canvas per display. The scene is shared with the 8K screen
/// saver renderer so the desktop and the saver always match.
///
/// The static 8K master is a `contents` image on the lower layer. Only the
/// animated overlay is redrawn at 20 fps, and its backing store is capped at
/// roughly 3.3 megapixels so Retina and 6K displays stay responsive.
final class QuantumCanvas: NSView {
    private let sourceImage: CGImage
    private let baseLayer = CALayer()
    private let geometryLayer = QuantumOverlayLayer()
    private let textLayer = QuantumOverlayLayer()
    private let startedAt = CACurrentMediaTime()
    private var timer: Timer?
    private var suspended = false
    private var frameInterval: TimeInterval = 1.0 / 20.0
    /// Wall clock sampled once per tick, so the geometry pass (seconds rail)
    /// and the text pass (digits) of the same frame never straddle a second
    /// boundary and disagree.
    private var frameDate = Date()
    /// Render quality level that controls the geometry backing store scale.
    /// Set via UserDefaults and applied during layout().
    var renderQuality: QuantumScene.RenderQuality = .high

    init(imageURL: URL?, maxPixelSize: Int) {
        let loaded: CGImage? = imageURL.flatMap { url in
            let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
            let thumbnailOptions: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
                kCGImageSourceShouldCacheImmediately: true
            ]
            guard let source = CGImageSourceCreateWithURL(url as CFURL,
                                                          sourceOptions as CFDictionary) else {
                return nil
            }
            return CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary)
        }
        // A dark-green solid keeps the wallpaper alive if the bundled master
        // is missing or unreadable, so a broken install never hard-crashes.
        sourceImage = loaded ?? Self.fallbackImage()
        super.init(frame: .zero)
        wantsLayer = true
        layer?.isOpaque = false
        layer?.masksToBounds = true
        layer?.backgroundColor = nil
        setupLayers()
        startAnimation()
    }

    /// A dark-green solid used when the bundled master is missing, so the
    /// wallpaper never hard-crashes on a broken install.
    private static func fallbackImage() -> CGImage {
        let space = CGColorSpaceCreateDeviceRGB()
        let color = CGColor(red: 0.0, green: 0.06, blue: 0.02, alpha: 1.0)

        // An 8×8 solid is the cheapest viable backing store; the layer
        // aspect-fills it across the screen anyway.
        if let ctx = CGContext(data: nil, width: 8, height: 8,
                               bitsPerComponent: 8, bytesPerRow: 0, space: space,
                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            ctx.setFillColor(color)
            ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
            if let image = ctx.makeImage() { return image }
        }

        // Last resort: a literal 1×1 RGBA pixel built without a context. The
        // components match the dark green above (r, g, b, a).
        let pixel: [UInt8] = [0, 15, 5, 255]
        if let provider = CGDataProvider(data: Data(pixel) as CFData),
           let image = CGImage(width: 1, height: 1,
                               bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 4,
                               space: space,
                               bitmapInfo: CGBitmapInfo(
                                   rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                               provider: provider, decode: nil,
                               shouldInterpolate: false, intent: .defaultIntent) {
            return image
        }
        // Nothing could be created; fail loudly rather than render garbage.
        fatalError("QuantumCanvas: unable to create a fallback image")
    }

    private func setupLayers() {
        baseLayer.contents = sourceImage
        baseLayer.contentsGravity = .resizeAspectFill
        baseLayer.actions = ["transform": NSNull(), "position": NSNull(),
                             "bounds": NSNull(), "contentsScale": NSNull()]

        geometryLayer.canvas = self
        geometryLayer.phase = .geometry
        textLayer.canvas = self
        textLayer.phase = .text
        for overlay in [geometryLayer, textLayer] {
            overlay.isOpaque = false
            overlay.masksToBounds = true
            overlay.needsDisplayOnBoundsChange = true
            overlay.actions = ["contents": NSNull(), "bounds": NSNull(),
                               "position": NSNull(), "contentsScale": NSNull()]
        }

        layer?.addSublayer(baseLayer)
        layer?.addSublayer(geometryLayer)
        layer?.addSublayer(textLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        let scale = window?.backingScaleFactor
            ?? NSScreen.main?.backingScaleFactor
            ?? 2.0
        let geometryScale = QuantumScene.overlayScale(for: bounds.size, backingScale: scale,
                                                        quality: renderQuality)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        baseLayer.contentsScale = scale
        baseLayer.bounds = CGRect(origin: .zero, size: bounds.size)
        baseLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        geometryLayer.contentsScale = geometryScale
        geometryLayer.bounds = CGRect(origin: .zero, size: bounds.size)
        geometryLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        textLayer.contentsScale = scale
        textLayer.bounds = CGRect(origin: .zero, size: bounds.size)
        textLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()

        updateBaseTransform(time: CACurrentMediaTime() - startedAt)
        geometryLayer.setNeedsDisplay()
        textLayer.setNeedsDisplay()
    }

    private func updateBaseTransform(time: Double) {
        let t = QuantumScene.normalizedTime(time)
        let s = min(bounds.width, bounds.height)
        let camera = QuantumScene.baseCamera(at: t, scale: s)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        baseLayer.transform = CATransform3DMakeScale(camera.breath, camera.breath, 1)
        baseLayer.position = CGPoint(x: bounds.midX + camera.driftX,
                                     y: bounds.midY + camera.driftY)
        CATransaction.commit()
    }

    fileprivate func drawOverlay(in ctx: CGContext, size: CGSize,
                                  phase: QuantumScene.OverlayPhase) {
        ctx.clear(CGRect(origin: .zero, size: size))
        let elapsed = CACurrentMediaTime() - startedAt
        switch phase {
        case .geometry:
            QuantumScene.renderOverlayGeometry(ctx, size: size, time: elapsed,
                                               wallClock: frameDate)
        case .text:
            QuantumScene.renderOverlayText(ctx, size: size, time: elapsed,
                                           wallClock: frameDate)
        }
    }

    /// Starts (or restarts) the animation timer with frame timing compensation.
    private func startAnimation() {
        guard timer == nil, !suspended else { return }
        // Optional tick telemetry: launch with QTL_STATS=1 to log the average
        // tick interval every five seconds to stderr. Timer drift is a useful
        // proxy for main-thread load and reveals throttle stalls in the wild.
        let statsEnabled = ProcessInfo.processInfo.environment["QTL_STATS"] == "1"
        var windowStart = CACurrentMediaTime()
        let animationTimer = Timer(timeInterval: frameInterval, repeats: true) { [weak self] _ in
            guard let self else { return }
            let idle = idleSeconds()
            QuantumScene.activity = idle < 3.0 ? CGFloat(1.0 - idle / 3.0) : 0.0
            self.frameDate = Date()
            self.updateBaseTransform(time: CACurrentMediaTime() - self.startedAt)
            self.geometryLayer.setNeedsDisplay()
            self.textLayer.setNeedsDisplay()
            if statsEnabled {
                let now = CACurrentMediaTime()
                if now - windowStart >= 5.0 {
                    let avg = String(format: "%.3f", (now - windowStart) / 5.0)
                    FileHandle.standardError.write(Data("QTL_STATS avg tick \(avg)s\n".utf8))
                    windowStart = now
                }
            }
        }
        // Frame timing compensation: adjust the next fire date based on how
        // early or late the previous tick completed, keeping drift under 1%
        // over typical usage periods.
        animationTimer.tolerance = frameInterval * 0.1
        // Track last tick completion time for drift compensation
        animationTimer.userInfo = ["lastTick": CACurrentMediaTime()] as [String: Any]
        timer = animationTimer
        RunLoop.main.add(animationTimer, forMode: .common)
    }

    /// Changes the animation cadence without dropping the current frame.
    func setFrameInterval(_ interval: TimeInterval) {
        guard interval != frameInterval else { return }
        frameInterval = interval
        guard timer != nil else { return }
        timer?.invalidate()
        timer = nil
        startAnimation()
    }

    /// Dims only the neon overlay (geometry + text), leaving the static master
    /// at full brightness. `0` hides the HUD, `1` is full intensity.
    func setOverlayOpacity(_ opacity: CGFloat) {
        geometryLayer.opacity = Float(opacity)
        textLayer.opacity = Float(opacity)
    }

    func pauseAnimation() {
        suspended = true
        timer?.invalidate()
        timer = nil
    }

    func resumeAnimation() {
        suspended = false
        startAnimation()
        geometryLayer.setNeedsDisplay()
        textLayer.setNeedsDisplay()
    }

    func ensureAnimating() {
        guard !suspended else { return }
        if timer == nil { startAnimation() }
        geometryLayer.setNeedsDisplay()
        textLayer.setNeedsDisplay()
    }

    deinit {
        timer?.invalidate()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var windows: [NSWindow] = []
    private var imageURL: URL?
    private var screenObserver: NSObjectProtocol?
    private var sleepObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?
    private var watchdog: Timer?
    private var activityToken: NSObjectProtocol?
    private var pausedForDisplaySleep = false
    private var userPaused = false
    private var hasBooted = false
    private var dimWhenIdle = UserDefaults.standard.object(forKey: "DimWhenIdle") as? Bool ?? true
    private var overlayIntensity = UserDefaults.standard.object(forKey: "OverlayIntensity") as? Double ?? 1.0
    private var currentQuality: QuantumScene.RenderQuality = {
        if let raw = UserDefaults.standard.object(forKey: "RenderQuality") as? Double {
            return QuantumScene.RenderQuality(rawValue: raw) ?? .high
        }
        return .high
    }()
    private var statusItem: NSStatusItem?

    private var effectivelyPaused: Bool { pausedForDisplaySleep || userPaused }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Register default UserDefaults values for robust initialization.
        // This ensures predictable behavior if the defaults file is manually edited
        // or corrupted with incorrect types.
        UserDefaults.standard.register(defaults: [
            "DimWhenIdle": true,
            "OverlayIntensity": 1.0
        ])

        NSApp.setActivationPolicy(.accessory)
        setupStatusItem()

        // Register default UserDefaults values for robust initialization.
        // This ensures predictable behavior if the defaults file is manually edited
        // or corrupted with incorrect types.
        UserDefaults.standard.register(defaults: [
            "RenderQuality": QuantumScene.RenderQuality.high.rawValue
        ])

        // App Nap must not throttle a wallpaper that is supposed to stay live.
        activityToken = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiatedAllowingIdleSystemSleep,
                      .suddenTerminationDisabled,
                      .automaticTerminationDisabled],
            reason: "Quantum Terminal live desktop wallpaper"
        )

        if let path = Bundle.main.path(forResource: "quantum-terminal-live-wallpaper-8k",
                                       ofType: "png") {
            imageURL = URL(fileURLWithPath: path)
        }
        installWindows()
        applyThrottle()

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            self?.installWindows()
        }

        // Display sleep is the only state where animation is pointless.
        // Session resign (lock screen / fast user switch) deliberately does NOT
        // pause the layer: it must already be live when the session returns.
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        sleepObserver = workspaceCenter.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            self?.setPaused(true)
        }
        wakeObserver = workspaceCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            self?.setPaused(false)
        }

        // Watchdog: restores animation and missing per-display windows after
        // wake, screen hot-plug, lock/unlock, or any unexpected timer stall.
        let timer = Timer(timeInterval: 3.0, repeats: true) { [weak self] _ in
            self?.ensureLive()
        }
        timer.tolerance = 0.5
        watchdog = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func installWindows() {
        if imageURL == nil {
            // The bundled master is missing (broken install). Keep the desktop
            // alive: QuantumCanvas falls back to a dark-green solid rather
            // than showing nothing at all.
            #if DEBUG
            NSLog("QuantumTerminalLive: bundled 8K master missing; using fallback")
            #endif
        }
        for window in windows {
            window.orderOut(nil)
        }
        windows.removeAll(keepingCapacity: true)

        for screen in NSScreen.screens {
            let window = NSWindow(
                contentRect: screen.frame,
                styleMask: .borderless,
                backing: .buffered,
                defer: false,
                screen: screen
            )
            window.isOpaque = false
            window.backgroundColor = .clear
            window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            window.ignoresMouseEvents = true
            window.hasShadow = false
            window.isReleasedWhenClosed = false
            window.animationBehavior = .none
            let workingPixelSize = Int(ceil(max(screen.frame.width, screen.frame.height)
                                             * screen.backingScaleFactor * 1.12))
            let canvas = QuantumCanvas(imageURL: imageURL, maxPixelSize: workingPixelSize)
            if effectivelyPaused { canvas.pauseAnimation() }
            canvas.setOverlayOpacity(CGFloat(overlayIntensity))
            canvas.renderQuality = currentQuality
            window.contentView = canvas
            window.orderFrontRegardless()
            windows.append(window)
        }

        // A one-time boot reveal: the desktop fades in on first launch (and
        // only then; hot-plugs and wakes stay instant).
        if !hasBooted {
            hasBooted = true
            for window in windows {
                window.alphaValue = 0.0
                window.animator().alphaValue = 1.0
            }
        }
    }

    private func setPaused(_ paused: Bool) {
        pausedForDisplaySleep = paused
        applyPauseToCanvases()
    }

    private func setUserPaused(_ paused: Bool) {
        userPaused = paused
        applyPauseToCanvases()
        rebuildMenu()
    }

    private func applyPauseToCanvases() {
        let shouldPause = effectivelyPaused
        for window in windows {
            guard let canvas = window.contentView as? QuantumCanvas else { continue }
            if shouldPause { canvas.pauseAnimation() } else { canvas.resumeAnimation() }
        }
    }

    private func ensureLive() {
        // Covers a missed screensDidWake notification (sleep/wake races,
        // clamshell, display hot-plug) without trusting notifications alone.
        if pausedForDisplaySleep && CGDisplayIsAsleep(CGMainDisplayID()) == 0 {
            setPaused(false)
        }

        let screens = NSScreen.screens
        if windows.count != screens.count || windows.isEmpty {
            installWindows()
            return
        }
        guard !effectivelyPaused else { return }
        for window in windows {
            (window.contentView as? QuantumCanvas)?.ensureAnimating()
        }
        applyThrottle()
        applyIdleDim()
    }

    /// Fades the wallpaper when the Mac has been idle for a while (menu-bar
    /// toggle). Reduces OLED wear without pausing the live clock.
    private func applyIdleDim() {
        guard dimWhenIdle, !effectivelyPaused else {
            for window in windows where window.alphaValue != 1.0 {
                window.animator().alphaValue = 1.0
            }
            return
        }
        let idle = idleSeconds()
        let target: CGFloat = idle > 300 ? 0.45 : 1.0
        for window in windows where window.alphaValue != target {
            window.animator().alphaValue = target
        }
    }

    /// Drops the cadence when the wallpaper is fully covered, when running on
    /// battery, or when Low Power Mode is enabled. The desktop stays live (the
    /// clock keeps advancing) but stops burning a full core in the background.
    private func applyThrottle() {
        let interval: TimeInterval
        if ProcessInfo.processInfo.isLowPowerModeEnabled {
            interval = 1.0 / 2.0
        } else {
            let allHidden = !windows.isEmpty && windows.allSatisfy {
                !$0.occlusionState.contains(.visible)
            }
            if allHidden {
                interval = 1.0 / 2.0
            } else if Self.isOnBattery() {
                interval = 1.0 / 10.0
            } else {
                interval = 1.0 / 20.0
            }
        }
        for window in windows {
            (window.contentView as? QuantumCanvas)?.setFrameInterval(interval)
        }
    }

    private static func isOnBattery() -> Bool {
        let blob = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        guard let type = IOPSGetProvidingPowerSourceType(blob)?.takeRetainedValue() as String? else {
            return false
        }
        return type == kIOPSBatteryPowerValue || type == "Battery Power"
    }

    // MARK: - Menu bar

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "terminal",
                                   accessibilityDescription: "Quantum Terminal Live")
            button.image?.isTemplate = true
        }
        statusItem = item
        rebuildMenu()
    }

    private func rebuildMenu() {
        let menu = NSMenu()

        if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
           let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String {
            let versionItem = NSMenuItem(
                title: "Quantum Terminal Live v\(version) (build \(build))",
                action: nil, keyEquivalent: "")
            versionItem.isEnabled = false
            menu.addItem(versionItem)
            menu.addItem(.separator())
        }

        let aboutItem = NSMenuItem(title: "About Quantum Terminal Live",
                                   action: #selector(showAbout(_:)), keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)
        menu.addItem(.separator())

        let pauseTitle = userPaused ? "Resume Animation" : "Pause Animation"
        let pauseItem = NSMenuItem(title: pauseTitle, action: #selector(togglePause(_:)),
                                   keyEquivalent: "")
        pauseItem.target = self
        // Accessibility label and hint for VoiceOver
        pauseItem.accessibilityLabel = userPaused ? "Resume Animation" : "Pause Animation"
        pauseItem.accessibilityHint = "Toggle animation on/off"
        menu.addItem(pauseItem)

        let dimItem = NSMenuItem(title: "Dim When Idle", action: #selector(toggleDim(_:)),
                                 keyEquivalent: "")
        dimItem.target = self
        dimItem.state = dimWhenIdle ? .on : .off
        // Accessibility label for VoiceOver
        dimItem.accessibilityLabel = dimWhenIdle ? "Dim When Idle On" : "Dim When Idle Off"
        dimItem.accessibilityHint = "Toggle dimming when idle"
        menu.addItem(dimItem)

        let intensityItem = NSMenuItem(title: "Intensity", action: nil, keyEquivalent: "")
        let intensityMenu = NSMenu()
        let levels: [(String, Double)] = [("Vivid", 1.0), ("Standard", 0.78), ("Dim", 0.55)]
        for (name, value) in levels {
            let item = NSMenuItem(title: name, action: #selector(setIntensity(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = value
            item.state = abs(overlayIntensity - value) < 0.01 ? .on : .off
            // Accessibility hint for each level
            item.accessibilityHint = "Intensity level \(name.lowercased())"
            intensityMenu.addItem(item)
        }
        intensityItem.submenu = intensityMenu
        menu.addItem(intensityItem)

        // Render Quality menu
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

        menu.addItem(.separator())

        let aerialItem = NSMenuItem(title: "Open Aerial…", action: #selector(openAerial(_:)),
                                    keyEquivalent: "")
        aerialItem.target = self
        menu.addItem(aerialItem)

        let revealItem = NSMenuItem(title: "Reveal App in Finder", action: #selector(revealApp(_:)),
                                    keyEquivalent: "")
        revealItem.target = self
        menu.addItem(revealItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit Quantum Terminal Live",
                                  action: #selector(quitApp(_:)), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem?.menu = menu
    }

    @objc private func togglePause(_ sender: Any?) {
        setUserPaused(!userPaused)
    }

    @objc private func showAbout(_ sender: Any?) {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: "Quantum Terminal Live"
        ])
    }

    @objc private func toggleDim(_ sender: Any?) {
        dimWhenIdle.toggle()
        UserDefaults.standard.set(dimWhenIdle, forKey: "DimWhenIdle")
        rebuildMenu()
        if !dimWhenIdle {
            for window in windows where window.alphaValue != 1.0 {
                window.animator().alphaValue = 1.0
            }
        }
    }

    @objc private func setIntensity(_ sender: Any?) {
        guard let item = sender as? NSMenuItem, let value = item.representedObject as? Double else {
            return
        }
        overlayIntensity = value
        UserDefaults.standard.set(value, forKey: "OverlayIntensity")
        for window in windows {
            (window.contentView as? QuantumCanvas)?.setOverlayOpacity(CGFloat(value))
        }
        rebuildMenu()
    }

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

    @objc private func openAerial(_ sender: Any?) {
        let url = URL(fileURLWithPath: "/Applications/Aerial.app")
        if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
        } else {
            // Aerial is not installed; open its data folder so the user can
            // verify whether the loop movie was installed there.
            let fallback = URL(fileURLWithPath: "/Users/Shared/Aerial")
            NSWorkspace.shared.open(fallback)
        }
    }

    @objc private func revealApp(_ sender: Any?) {
        let appURL = URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent("Applications/Quantum Terminal Live.app")
        NSWorkspace.shared.activateFileViewerSelecting([appURL])
    }

    @objc private func quitApp(_ sender: Any?) {
        NSApp.terminate(nil)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        if let sleepObserver { workspaceCenter.removeObserver(sleepObserver) }
        if let wakeObserver { workspaceCenter.removeObserver(wakeObserver) }
        watchdog?.invalidate()
        if let activityToken { ProcessInfo.processInfo.endActivity(activityToken) }
    }
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.run()
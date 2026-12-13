// Liquidius: a tiny menu bar app that rounds the corners of every display.
//
// Two ideas make it feel "always on":
//  1. Corner windows are created once and only repositioned afterwards, so they never
//     pop in on wake or display changes. New windows "pour" in from square to round.
//  2. In "Stay on" mode the windows are moved into a private WindowServer space that sits
//     at the lock-screen level (the same trick notch apps use). macOS 26+ scales the desktop
//     down when locking; windows in that space are not part of the scaled content, so the
//     corners stay glued to the glass instead of flying out and back in.

import AppKit
import ServiceManagement

// MARK: - Settings

enum LockMode: String {
    case stayOn      // private SkyLight space, corners never move
    case fadeOnLock  // public API only: square on lock, corners "pour" back in after unlock
}

enum Settings {
    private static let d = UserDefaults.standard

    static func register() {
        d.register(defaults: [
            "radius": 10.0,
            "continuous": true,
            "enabled": true,
            "lockMode": LockMode.stayOn.rawValue,
            "showMenuBarIcon": true,
            "display.primary": true,
            "display.secondary": true,
            "corner.topLeft": true, "corner.topRight": true,
            "corner.bottomLeft": true, "corner.bottomRight": true,
        ])
    }

    static func isOn(_ corner: Corner) -> Bool { d.bool(forKey: "corner.\(corner)") }

    /// The primary display is the one with the menu bar (always first in NSScreen.screens).
    static func wants(_ screen: NSScreen) -> Bool {
        let isPrimary = screen == NSScreen.screens.first
        return d.bool(forKey: isPrimary ? "display.primary" : "display.secondary")
    }

    static var radius: CGFloat {
        get { CGFloat(d.double(forKey: "radius")) }
        set { d.set(Double(newValue), forKey: "radius") }
    }
    static var continuous: Bool {
        get { d.bool(forKey: "continuous") }
        set { d.set(newValue, forKey: "continuous") }
    }
    static var enabled: Bool {
        get { d.bool(forKey: "enabled") }
        set { d.set(newValue, forKey: "enabled") }
    }
    static var lockMode: LockMode {
        get { LockMode(rawValue: d.string(forKey: "lockMode") ?? "") ?? .stayOn }
        set { d.set(newValue.rawValue, forKey: "lockMode") }
    }
}

// MARK: - SkyLight (private API, loaded at runtime so the app still runs if it changes)

final class SkyLight {
    static let shared = SkyLight()

    private typealias MainConnectionID = @convention(c) () -> Int32
    private typealias SpaceCreate = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias SpaceSetAbsoluteLevel = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias ShowSpaces = @convention(c) (Int32, CFArray) -> Int32
    private typealias AddWindows = @convention(c) (Int32, Int32, CFArray, Int32) -> Int32

    private var connection: Int32 = 0
    private var space: Int32 = 0
    private var addWindows: AddWindows?
    private(set) var available = false

    private init() {
        let path = "/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight"
        guard let h = dlopen(path, RTLD_NOW),
              let pConn = dlsym(h, "SLSMainConnectionID"),
              let pCreate = dlsym(h, "SLSSpaceCreate"),
              let pLevel = dlsym(h, "SLSSpaceSetAbsoluteLevel"),
              let pShow = dlsym(h, "SLSShowSpaces"),
              let pAdd = dlsym(h, "SLSSpaceAddWindowsAndRemoveFromSpaces")
        else { return }

        let mainConnection = unsafeBitCast(pConn, to: MainConnectionID.self)
        let create = unsafeBitCast(pCreate, to: SpaceCreate.self)
        let setLevel = unsafeBitCast(pLevel, to: SpaceSetAbsoluteLevel.self)
        let show = unsafeBitCast(pShow, to: ShowSpaces.self)
        addWindows = unsafeBitCast(pAdd, to: AddWindows.self)

        connection = mainConnection()
        space = create(connection, 1, 0)
        guard space != 0 else { return }
        // 400 = notification center at screen lock: above the lock screen and outside the
        // user-content layer that macOS scales during the lock/unlock animation.
        _ = setLevel(connection, space, 400)
        _ = show(connection, [space] as CFArray)
        available = true
    }

    func adopt(_ window: NSWindow) {
        guard available, let addWindows, window.windowNumber > 0 else { return }
        _ = addWindows(connection, space, [window.windowNumber] as CFArray, 7)
    }
}

// MARK: - Corner shape

enum Corner: CaseIterable { case bottomLeft, bottomRight, topLeft, topRight }

enum CornerShape {
    /// How far the curve reaches along each edge, in multiples of the radius.
    static func extent(radius r: CGFloat, continuous: Bool) -> CGFloat {
        ceil(continuous ? r * 1.52866483 : r)
    }

    /// The black wedge for one corner, in a square of side `s` with y pointing up.
    static func path(corner: Corner, size s: CGFloat, radius r: CGFloat, continuous: Bool) -> CGPath {
        let p = CGMutablePath()
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * r, y: y * r) }

        // Built for the bottom-left corner, with the screen corner at the origin.
        p.move(to: .zero)
        if continuous {
            // Apple-style continuous ("squircle") corner, same curve as cornerCurve = .continuous.
            p.addLine(to: pt(1.52866483, 0))
            p.addCurve(to: pt(0.66993427, 0.06549600), control1: pt(1.08849323, 0), control2: pt(0.86840689, 0))
            p.addLine(to: pt(0.63149399, 0.07491100))
            p.addCurve(to: pt(0.07491100, 0.63149399), control1: pt(0.37282392, 0.16905899), control2: pt(0.16905899, 0.37282392))
            p.addLine(to: pt(0.06549600, 0.66993427))
            p.addCurve(to: pt(0, 1.52866483), control1: pt(0, 0.86840689), control2: pt(0, 1.08849323))
        } else {
            p.addLine(to: CGPoint(x: r, y: 0))
            p.addArc(center: CGPoint(x: r, y: r), radius: r, startAngle: -.pi / 2, endAngle: .pi, clockwise: true)
        }
        p.closeSubpath()

        var t: CGAffineTransform
        switch corner {
        case .bottomLeft: t = .identity
        case .bottomRight: t = CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: s, ty: 0)
        case .topLeft: t = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: s)
        case .topRight: t = CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: s, ty: s)
        }
        return p.copy(using: &t) ?? p
    }
}

// MARK: - Corner window

final class CornerWindow: NSWindow {
    let corner: Corner
    private let shape = CAShapeLayer()

    init(corner: Corner) {
        self.corner = corner
        super.init(contentRect: NSRect(x: 0, y: 0, width: 1, height: 1),
                   styleMask: .borderless, backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        isMovable = false
        hidesOnDeactivate = false
        canHide = false                      // survives "Hide Others"
        animationBehavior = .none            // no system zoom/fade when ordering in/out
        canBecomeVisibleWithoutLogin = true
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]

        let view = NSView()
        view.wantsLayer = true
        shape.fillColor = NSColor.black.cgColor
        // No implicit animations when the radius or frame changes.
        shape.actions = ["path": NSNull(), "bounds": NSNull(), "position": NSNull(), "contentsScale": NSNull()]
        view.layer?.addSublayer(shape)
        contentView = view
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func place(on screen: NSScreen, radius r: CGFloat, continuous: Bool) {
        let f = screen.frame
        let s = CornerShape.extent(radius: r, continuous: continuous)
        let origin: NSPoint
        switch corner {
        case .bottomLeft: origin = NSPoint(x: f.minX, y: f.minY)
        case .bottomRight: origin = NSPoint(x: f.maxX - s, y: f.minY)
        case .topLeft: origin = NSPoint(x: f.minX, y: f.maxY - s)
        case .topRight: origin = NSPoint(x: f.maxX - s, y: f.maxY - s)
        }
        setFrame(NSRect(origin: origin, size: NSSize(width: s, height: s)), display: false)
        shape.contentsScale = screen.backingScaleFactor
        shape.frame = CGRect(x: 0, y: 0, width: s, height: s)
        shape.path = CornerShape.path(corner: corner, size: s, radius: r, continuous: continuous)
        current = (s, r, continuous)
    }

    private var current: (size: CGFloat, radius: CGFloat, continuous: Bool) = (0, 0, true)

    private var squarePath: CGPath {
        // Same shape with radius 0: every point collapses onto the screen corner, so it
        // draws nothing but still interpolates cleanly into the full corner.
        CornerShape.path(corner: corner, size: current.size, radius: 0, continuous: current.continuous)
    }
    private var roundPath: CGPath {
        CornerShape.path(corner: corner, size: current.size, radius: current.radius, continuous: current.continuous)
    }

    /// Show a plain square corner (nothing drawn).
    func goSquare() {
        shape.removeAllAnimations()
        shape.path = squarePath
    }

    /// The reverse of the pour: the corner swells slightly, like a drop gathering, then
    /// drains away to square. Calls `completion` when it has finished.
    func drain(completion: @escaping () -> Void) {
        let from = (shape.presentation()?.path) ?? roundPath
        let swell = CornerShape.path(corner: corner, size: current.size,
                                     radius: current.radius * 1.15, continuous: current.continuous)
        let anim = CAKeyframeAnimation(keyPath: "path")
        anim.values = [from, swell, squarePath]
        anim.keyTimes = [0, 0.3, 1]
        anim.timingFunctions = [CAMediaTimingFunction(name: .easeOut),
                                CAMediaTimingFunction(controlPoints: 0.55, 0, 0.2, 1)]
        anim.duration = 0.75
        CATransaction.begin()
        CATransaction.setCompletionBlock(completion)
        shape.removeAnimation(forKey: "pour")
        shape.path = squarePath
        shape.add(anim, forKey: "drain")
        CATransaction.commit()
    }

    /// The "pour": the corner fills in from square to round with a liquid, slightly
    /// overshooting spring, like water settling into the corner.
    func pour(delay: TimeInterval = 0) {
        let from = (shape.presentation()?.path) ?? squarePath
        let to = roundPath
        let spring = CASpringAnimation(keyPath: "path")
        spring.fromValue = from
        spring.toValue = to
        spring.mass = 1
        spring.stiffness = 60
        spring.damping = 9
        spring.initialVelocity = 0
        spring.duration = spring.settlingDuration
        spring.beginTime = CACurrentMediaTime() + delay
        spring.fillMode = .backwards
        shape.path = to
        shape.add(spring, forKey: "pour")
    }
}

// MARK: - Controller

final class CornerController: NSObject {
    private var windowsByDisplay: [CGDirectDisplayID: [CornerWindow]] = [:]

    override init() {
        super.init()
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(screensChanged),
                       name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(screensChanged),
                       name: NSWorkspace.screensDidWakeNotification, object: nil)
        ws.addObserver(self, selector: #selector(screensChanged),
                       name: NSWorkspace.didWakeNotification, object: nil)
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(self, selector: #selector(screenLocked),
                        name: NSNotification.Name("com.apple.screenIsLocked"), object: nil)
        dnc.addObserver(self, selector: #selector(screenUnlocked),
                        name: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil)
    }

    private var allWindows: [CornerWindow] { windowsByDisplay.values.flatMap { $0 } }

    private func displayID(_ screen: NSScreen) -> CGDirectDisplayID {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    /// Create windows for new displays, reposition existing ones, drop windows for removed displays.
    /// Existing windows are never torn down, which is what keeps wake from "popping".
    func sync(fadeInNew: Bool, pourDelay: TimeInterval = 0.2) {
        guard Settings.enabled else { return }
        let r = Settings.radius, continuous = Settings.continuous
        var seen = Set<CGDirectDisplayID>()
        var fresh: [CornerWindow] = []

        for screen in NSScreen.screens where Settings.wants(screen) {
            let id = displayID(screen)
            seen.insert(id)
            if let existing = windowsByDisplay[id] {
                existing.forEach { $0.place(on: screen, radius: r, continuous: continuous) }
                continue
            }
            let windows = Corner.allCases.filter(Settings.isOn).map {
                makeWindow($0, on: screen, startSquare: fadeInNew)
            }
            windowsByDisplay[id] = windows
            fresh += windows
        }

        for (id, windows) in windowsByDisplay where !seen.contains(id) {
            windows.forEach { $0.orderOut(nil) }
            windowsByDisplay[id] = nil
        }

        if fadeInNew { fresh.forEach { $0.pour(delay: pourDelay) } }
    }

    private func makeWindow(_ corner: Corner, on screen: NSScreen, startSquare: Bool) -> CornerWindow {
        let stayOn = Settings.lockMode == .stayOn && SkyLight.shared.available
        let w = CornerWindow(corner: corner)
        w.level = stayOn ? NSWindow.Level(rawValue: Int(Int32.max - 2)) : NSWindow.Level(rawValue: 999)
        w.place(on: screen, radius: Settings.radius, continuous: Settings.continuous)
        w.alphaValue = 1
        if startSquare { w.goSquare() }
        w.orderFrontRegardless()
        if stayOn { SkyLight.shared.adopt(w) }
        return w
    }

    /// Primary/secondary display switches changed: drain corners off displays that were
    /// turned off, pour them onto displays that were turned on.
    func displaysChanged() {
        let wanted = Set(NSScreen.screens.filter(Settings.wants).map(displayID))
        for (id, windows) in windowsByDisplay where !wanted.contains(id) {
            windows.forEach { w in w.drain { w.orderOut(nil) } }
            windowsByDisplay[id] = nil
        }
        sync(fadeInNew: true)
    }

    /// Turn one corner on (pours in) or off (drains out) on every display, leaving the others alone.
    func setCorner(_ corner: Corner, on: Bool) {
        for screen in NSScreen.screens where Settings.wants(screen) {
            let id = displayID(screen)
            var list = windowsByDisplay[id] ?? []
            if on {
                guard !list.contains(where: { $0.corner == corner }) else { continue }
                let w = makeWindow(corner, on: screen, startSquare: true)
                list.append(w)
                w.pour(delay: 0.05)
            } else {
                guard let i = list.firstIndex(where: { $0.corner == corner }) else { continue }
                let w = list.remove(at: i)
                w.drain { w.orderOut(nil) }
            }
            windowsByDisplay[id] = list
        }
    }

    /// Tear everything down and build again (used only for settings the user just changed).
    func rebuild(fadeIn: Bool) {
        allWindows.forEach { $0.orderOut(nil) }
        windowsByDisplay.removeAll()
        sync(fadeInNew: fadeIn)
    }

    func setEnabled(_ on: Bool) {
        Settings.enabled = on
        if on {
            sync(fadeInNew: true)   // pours in
        } else {
            let windows = allWindows
            windowsByDisplay.removeAll()
            fade(windows, to: 0, duration: 0.3) { windows.forEach { $0.orderOut(nil) } }
        }
    }

    private func fade(_ windows: [NSWindow], to alpha: CGFloat, duration: TimeInterval,
                      delay: TimeInterval = 0, completion: (() -> Void)? = nil) {
        guard !windows.isEmpty else { completion?(); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = duration
                ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                windows.forEach { $0.animator().alphaValue = alpha }
            }, completionHandler: completion)
        }
    }

    @objc private func screensChanged() { sync(fadeInNew: true) }

    // Only used by the public-API fallback mode. In Stay On mode the corners just stay.
    @objc private func screenLocked() {
        guard Settings.lockMode == .fadeOnLock || !SkyLight.shared.available else { return }
        allWindows.forEach { $0.goSquare() }   // vanish before the desktop scales down
    }

    @objc private func screenUnlocked() {
        guard Settings.lockMode == .fadeOnLock || !SkyLight.shared.available else { return }
        // Let the desktop's scale-up animation finish, then pour the corners in.
        allWindows.forEach { $0.pour(delay: 0.45) }
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let corners = CornerController()
    private let settings = SettingsWindowController()
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Settings.register()

        // Menu bar icon: click it to open the settings panel.
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let icon = NSImage(named: "MenuBarIcon") {
            icon.isTemplate = true                 // tints for light/dark menu bars
            icon.size = NSSize(width: 16, height: 16)
            item.button?.image = icon
        }
        item.button?.toolTip = "Liquidius"
        item.button?.target = self
        item.button?.action = #selector(openSettings)
        statusItem = item
        updateMenuBarIcon()
        NotificationCenter.default.addObserver(self, selector: #selector(updateMenuBarIcon),
                                               name: .menuBarIconSettingChanged, object: nil)

        // Pour in at launch instead of popping. Right after a restart or shutdown, Liquidius
        // starts while the login transition is still playing, so wait for the desktop to
        // settle first. The corner windows start empty (square), so nothing shows until then.
        let justBooted = ProcessInfo.processInfo.systemUptime < 300
        corners.sync(fadeInNew: true, pourDelay: justBooted ? 1.6 : 0.2)
        // Like Displaperture: show the panel the first time, then only when reopened.
        if !UserDefaults.standard.bool(forKey: "hasLaunched") {
            UserDefaults.standard.set(true, forKey: "hasLaunched")
            settings.show(controller: corners)
        }
    }

    @objc private func openSettings() { settings.show(controller: corners) }

    @objc private func updateMenuBarIcon() {
        statusItem?.isVisible = UserDefaults.standard.bool(forKey: "showMenuBarIcon")
    }

    // Double-clicking Liquidius while it's running opens the panel.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settings.show(controller: corners)
        return false
    }
}

// MARK: - Entry point

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

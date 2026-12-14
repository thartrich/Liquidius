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
            "roundSpaces": true,
            "cursorFence": false,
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

    /// Also round each desktop itself, so it has rounded corners while it slides during a
    /// Spaces swipe.
    static var roundSpaces: Bool { d.bool(forKey: "roundSpaces") }

    /// Keep the mouse pointer inside the rounded corners, like the top corners of a MacBook.
    static var cursorFence: Bool { d.bool(forKey: "cursorFence") }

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

// MARK: - Spaces (private API, read-only list of Spaces + moving our own windows)

/// Lists every Space on every display and moves Liquidius' own windows onto a given Space,
/// so a new desktop gets its rounded corners the moment it's added, not when first visited.
/// No permissions needed: it only touches windows this app owns. Falls back to the public
/// "make them when you arrive" approach if a macOS update removes these calls.
final class Spaces {
    static let shared = Spaces()

    private typealias MainConnectionID = @convention(c) () -> Int32
    private typealias CopyManagedDisplaySpaces = @convention(c) (Int32) -> Unmanaged<CFArray>?
    private typealias MoveWindows = @convention(c) (Int32, CFArray, UInt64) -> Void

    private var connection: Int32 = 0
    private var copySpaces: CopyManagedDisplaySpaces?
    private var moveWindows: MoveWindows?
    private(set) var available = false

    private init() {
        let path = "/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight"
        guard let h = dlopen(path, RTLD_NOW),
              let pConn = dlsym(h, "SLSMainConnectionID"),
              let pCopy = dlsym(h, "SLSCopyManagedDisplaySpaces"),
              let pMove = dlsym(h, "SLSMoveWindowsToManagedSpace")
        else { return }
        connection = unsafeBitCast(pConn, to: MainConnectionID.self)()
        copySpaces = unsafeBitCast(pCopy, to: CopyManagedDisplaySpaces.self)
        moveWindows = unsafeBitCast(pMove, to: MoveWindows.self)
        available = connection != 0
    }

    /// Space IDs per display UUID (uppercased). "MAIN" means displays share Spaces.
    func list() -> [String: [UInt64]]? {
        guard available, let copySpaces,
              let raw = copySpaces(connection)?.takeRetainedValue() as? [[String: Any]]
        else { return nil }
        var out: [String: [UInt64]] = [:]
        for display in raw {
            guard let uuid = display["Display Identifier"] as? String,
                  let spaces = display["Spaces"] as? [[String: Any]] else { continue }
            out[uuid.uppercased()] = spaces.compactMap {
                ($0["ManagedSpaceID"] as? NSNumber)?.uint64Value ?? ($0["id64"] as? NSNumber)?.uint64Value
            }
        }
        return out.isEmpty ? nil : out
    }

    func move(_ windows: [NSWindow], to space: UInt64) {
        guard let moveWindows else { return }
        let ids = windows.map { $0.windowNumber }.filter { $0 > 0 }
        guard !ids.isEmpty else { return }
        moveWindows(connection, ids as CFArray, space)
    }
}

// MARK: - Pointer fence

/// Keeps the pointer inside the rounded corners: when it moves into the black part of a
/// corner, it's slid back onto the curve, so dragging into a corner traces the arc.
///
/// No permissions: it listens to mouse-move events (which, unlike key events, any app may
/// observe) and moves the pointer with CGWarpMouseCursorPosition. It reacts to each move as
/// it arrives, rather than filtering it beforehand (that would need Accessibility), so on a
/// fast flick into a corner the pointer can show one frame past the curve before it settles.
final class CursorFence {
    private var monitors: [Any] = []
    private let source = CGEventSource(stateID: .combinedSessionState)

    func update() {
        stop()
        guard Settings.enabled, Settings.cursorFence else { return }
        // Without this, macOS ignores the mouse for a quarter second after each warp, which
        // would make the pointer feel sticky along the curve.
        source?.localEventsSuppressionInterval = 0
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        if let g = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in self?.check() }) {
            monitors.append(g)
        }
        if let l = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e in self?.check(); return e }) {
            monitors.append(l)
        }
    }

    func stop() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors.removeAll()
    }

    private func check() {
        let p = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(p, $0.frame, false) }),
              Settings.wants(screen) else { return }
        let f = screen.frame
        let r = Settings.radius
        guard r > 1 else { return }
        for corner in Corner.allCases where Settings.isOn(corner) {
            let left = corner == .topLeft || corner == .bottomLeft
            let bottom = corner == .bottomLeft || corner == .bottomRight
            // Centre of the corner's circle, in screen coordinates (y up).
            let cx = left ? f.minX + r : f.maxX - r
            let cy = bottom ? f.minY + r : f.maxY - r
            let inCorner = (left ? p.x < cx : p.x > cx) && (bottom ? p.y < cy : p.y > cy)
            guard inCorner else { continue }
            let dx = p.x - cx, dy = p.y - cy
            let d = hypot(dx, dy)
            let limit = r - 1          // stay a hair inside the curve
            guard d > limit, d > 0 else { return }
            let q = CGPoint(x: cx + dx * limit / d, y: cy + dy * limit / d)
            // Cocoa (y up from the bottom of the main display) to Quartz (y down from its top).
            let mainHeight = NSScreen.screens.first?.frame.height ?? 0
            CGWarpMouseCursorPosition(CGPoint(x: q.x, y: mainHeight - q.y))
            CGAssociateMouseAndMouseCursorPosition(1)
            return
        }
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

    /// perSpace: the window belongs to one desktop and slides with it during a Spaces swipe,
    /// instead of staying glued to the glass.
    init(corner: Corner, perSpace: Bool = false) {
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
        collectionBehavior = perSpace
            ? [.stationary, .ignoresCycle, .fullScreenAuxiliary]   // lives on the Space it was shown on
            : [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]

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
    /// Rounded desktops: one set of corners per Space per display. These live on their own
    /// desktop and slide with it during a Spaces swipe, while the corners above stay on the
    /// glass. At rest the two sets sit exactly on top of each other. Fallback (public API
    /// only): a set is made the first time you visit a Space.
    private var spaceSets: [CGDirectDisplayID: [[CornerWindow]]] = [:]
    /// Same, keyed by Space ID, when the Spaces list is available (corners on every Space,
    /// including ones you just added).
    private var spaceSetsByID: [CGDirectDisplayID: [UInt64: [CornerWindow]]] = [:]
    private var spaceTimer: Timer?
    let cursorFence = CursorFence()
    /// The per-Space corners belong to the desktop, so macOS scales them along with it when
    /// the lock screen comes in, which looks like corners flying. They're only needed while
    /// you swipe between Spaces, so they hide whenever you're idle or locked and come back
    /// the moment you touch the keyboard, mouse or trackpad.
    private var spacesHidden = false
    private var locked = false
    private var holdUntil = Date.distantPast   // keep hidden while the unlock animation plays
    private var idleTimer: Timer?
    private static let idleHideAfter: TimeInterval = 10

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
        ws.addObserver(self, selector: #selector(spaceChanged),
                       name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        ws.addObserver(self, selector: #selector(hideSpaceCornersNow),
                       name: NSWorkspace.screensDidSleepNotification, object: nil)
        ws.addObserver(self, selector: #selector(hideSpaceCornersNow),
                       name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        dnc.addObserver(self, selector: #selector(hideSpaceCornersNow),
                        name: NSNotification.Name("com.apple.screensaver.didstart"), object: nil)
        idleTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.checkIdle()
        }
        dnc.addObserver(self, selector: #selector(screenLocked),
                        name: NSNotification.Name("com.apple.screenIsLocked"), object: nil)
        dnc.addObserver(self, selector: #selector(screenUnlocked),
                        name: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil)
    }

    private var allWindows: [CornerWindow] { windowsByDisplay.values.flatMap { $0 } }
    private var allSpaceWindows: [CornerWindow] {
        spaceSets.values.flatMap { $0.flatMap { $0 } } + spaceSetsByID.values.flatMap { $0.values.flatMap { $0 } }
    }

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

        if fadeInNew && !fresh.isEmpty {
            fresh.forEach { $0.pour(delay: pourDelay) }
            // Let the pour play on the glass first; per-Space corners would cover it.
            DispatchQueue.main.asyncAfter(deadline: .now() + pourDelay + 1.5) { [weak self] in
                self?.syncSpaces()
            }
        } else {
            syncSpaces()
        }
    }

    // MARK: Rounded desktops

    /// Keep the per-Space corners in step: re-place every set (radius, display changes), and
    /// make a set for the current Space of each display if it doesn't have one yet.
    private func syncSpaces() {
        guard Settings.enabled, Settings.roundSpaces else { clearSpaces(); stopSpaceTimer(); return }
        if let all = Spaces.shared.list() {
            syncAllSpaces(all)
            startSpaceTimer()
        } else {
            syncVisitedSpaces()
        }
    }

    private func displayUUID(_ id: CGDirectDisplayID) -> String {
        guard let u = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return "" }
        return (CFUUIDCreateString(nil, u) as String? ?? "").uppercased()
    }

    private func makeSpaceSet(on screen: NSScreen) -> [CornerWindow] {
        Corner.allCases.filter(Settings.isOn).map { corner in
            let w = CornerWindow(corner: corner, perSpace: true)
            w.level = NSWindow.Level(rawValue: 999)
            w.place(on: screen, radius: Settings.radius, continuous: Settings.continuous)
            w.alphaValue = spacesHidden ? 0 : 1
            w.orderFrontRegardless()
            return w
        }
    }

    /// Every Space of every display gets its corners right away, including new ones.
    private func syncAllSpaces(_ all: [String: [UInt64]]) {
        let r = Settings.radius, continuous = Settings.continuous
        var seen = Set<CGDirectDisplayID>()
        for screen in NSScreen.screens where Settings.wants(screen) {
            let id = displayID(screen)
            seen.insert(id)
            // With "Displays have separate Spaces" off, every display shares the "Main" list.
            let spaceIDs = all[displayUUID(id)] ?? all["MAIN"] ?? []
            var byID = spaceSetsByID[id] ?? [:]
            for (sid, group) in byID where !spaceIDs.contains(sid) {   // Space was removed
                group.forEach { $0.orderOut(nil) }
                byID[sid] = nil
            }
            for sid in spaceIDs {
                if let group = byID[sid] {
                    group.forEach { $0.place(on: screen, radius: r, continuous: continuous) }
                } else {
                    let group = makeSpaceSet(on: screen)
                    Spaces.shared.move(group, to: sid)
                    byID[sid] = group
                }
            }
            spaceSetsByID[id] = byID
        }
        for (id, byID) in spaceSetsByID where !seen.contains(id) {
            byID.values.forEach { $0.forEach { $0.orderOut(nil) } }
            spaceSetsByID[id] = nil
        }
    }

    /// Adding a Space in Mission Control sends no notification, so look for new ones once a
    /// second (a cheap read of the Spaces list; nothing is redrawn unless something changed).
    private func startSpaceTimer() {
        guard spaceTimer == nil else { return }
        spaceTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self, Settings.enabled, Settings.roundSpaces,
                  let all = Spaces.shared.list() else { return }
            let known = self.spaceSetsByID.values.reduce(0) { $0 + $1.count }
            let wanted = NSScreen.screens.filter(Settings.wants).reduce(0) {
                $0 + (all[self.displayUUID(self.displayID($1))] ?? all["MAIN"] ?? []).count
            }
            if known != wanted { self.syncAllSpaces(all) }
        }
    }

    private func stopSpaceTimer() {
        spaceTimer?.invalidate()
        spaceTimer = nil
    }

    /// Public-API fallback: make a set the first time you arrive on a Space.
    private func syncVisitedSpaces() {
        let r = Settings.radius, continuous = Settings.continuous
        var seen = Set<CGDirectDisplayID>()
        for screen in NSScreen.screens where Settings.wants(screen) {
            let id = displayID(screen)
            seen.insert(id)
            var sets = spaceSets[id] ?? []
            for group in sets { group.forEach { $0.place(on: screen, radius: r, continuous: continuous) } }
            let here = sets.indices.filter { sets[$0].first?.isOnActiveSpace ?? false }
            if here.isEmpty {
                let group = makeSpaceSet(on: screen)
                if !group.isEmpty { sets.append(group) }
            } else if here.count > 1 {
                // A Space was removed and macOS moved its windows here: keep one set.
                for i in here.dropFirst().reversed() {
                    sets[i].forEach { $0.orderOut(nil) }
                    sets.remove(at: i)
                }
            }
            spaceSets[id] = sets
        }
        for (id, sets) in spaceSets where !seen.contains(id) {
            sets.forEach { $0.forEach { $0.orderOut(nil) } }
            spaceSets[id] = nil
        }
    }

    /// Drop every per-Space set (they are rebuilt Space by Space as you visit them).
    private func clearSpaces() {
        allSpaceWindows.forEach { $0.orderOut(nil) }
        spaceSets.removeAll()
        spaceSetsByID.removeAll()
    }

    /// The pointer switch changed (also follows the main on/off switch).
    func cursorSettingChanged() { cursorFence.update() }

    /// The Rounded desktops switch changed.
    func spacesSettingChanged() {
        clearSpaces()
        syncSpaces()
    }

    @objc private func spaceChanged() {
        syncSpaces()
        // A Space that appears mid-swipe is picked up on the next pass too.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.syncSpaces() }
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
        clearSpaces()
        sync(fadeInNew: true)
    }

    /// Turn one corner on (pours in) or off (drains out) on every display, leaving the others alone.
    func setCorner(_ corner: Corner, on: Bool) {
        clearSpaces()   // so the pour or drain on the glass isn't hidden underneath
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
        // Per-Space corners come back once the corner on the glass has settled.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.syncSpaces()
        }
    }

    /// Tear everything down and build again (used only for settings the user just changed).
    func rebuild(fadeIn: Bool) {
        allWindows.forEach { $0.orderOut(nil) }
        windowsByDisplay.removeAll()
        clearSpaces()
        sync(fadeInNew: fadeIn)
    }

    func setEnabled(_ on: Bool) {
        Settings.enabled = on
        cursorFence.update()
        if on {
            sync(fadeInNew: true)   // pours in
        } else {
            clearSpaces()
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
    // MARK: Idle and lock: keep the per-Space corners out of the lock animation

    private func setSpaceCornersHidden(_ hidden: Bool) {
        guard hidden != spacesHidden else { return }
        spacesHidden = hidden
        allSpaceWindows.forEach { $0.alphaValue = hidden ? 0 : 1 }
    }

    @objc private func hideSpaceCornersNow() { setSpaceCornersHidden(true) }

    /// Seconds since the last keyboard, mouse or trackpad input. Public API, no permission.
    private var idleSeconds: TimeInterval {
        let anyInput = CGEventType(rawValue: ~0)!
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
    }

    private func checkIdle() {
        guard !locked, Date() >= holdUntil else { return }
        let idle = idleSeconds
        if idle >= Self.idleHideAfter { setSpaceCornersHidden(true) }
        else if idle < 1 { setSpaceCornersHidden(false) }
    }

    @objc private func screenLocked() {
        locked = true
        setSpaceCornersHidden(true)
        guard Settings.lockMode == .fadeOnLock || !SkyLight.shared.available else { return }
        (allWindows + allSpaceWindows).forEach { $0.goSquare() }   // vanish before the desktop scales down
    }

    @objc private func screenUnlocked() {
        locked = false
        holdUntil = Date().addingTimeInterval(1.0)
        // Bring the per-Space corners back once the desktop has finished scaling up.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard let self, !self.locked else { return }
            self.setSpaceCornersHidden(false)
        }
        guard Settings.lockMode == .fadeOnLock || !SkyLight.shared.available else { return }
        // Let the desktop's scale-up animation finish, then pour the corners in.
        (allWindows + allSpaceWindows).forEach { $0.pour(delay: 0.45) }
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let corners = CornerController()
    private let settings = SettingsWindowController()
    private var statusItem: NSStatusItem?
    private var launchedAsLoginItem = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        // macOS tags the "open" event when it starts an app at login.
        if let event = NSAppleEventManager.shared().currentAppleEvent,
           event.eventID == AEEventID(kAEOpenApplication),
           event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem) {
            launchedAsLoginItem = true
        }
    }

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
        corners.cursorSettingChanged()
        // Opening Liquidius yourself (double-click, Spotlight, Launchpad) shows the panel.
        // Starting at login or right after a restart doesn't: it just rounds the corners.
        let firstLaunch = !UserDefaults.standard.bool(forKey: "hasLaunched")
        UserDefaults.standard.set(true, forKey: "hasLaunched")
        NSLog("Liquidius: launched (login item: %@, uptime %.0f s, first launch: %@)",
              launchedAsLoginItem ? "yes" : "no", ProcessInfo.processInfo.systemUptime,
              firstLaunch ? "yes" : "no")
        // Login items start within a minute or so of logging in after a restart.
        let atStartup = launchedAsLoginItem || ProcessInfo.processInfo.systemUptime < 90
        if firstLaunch || !atStartup {
            settings.show(controller: corners)
        }
    }

    @objc private func openSettings() { settings.show(controller: corners) }

    @objc private func updateMenuBarIcon() {
        statusItem?.isVisible = UserDefaults.standard.bool(forKey: "showMenuBarIcon")
    }

    // Double-clicking Liquidius while it's running opens the panel.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        NSLog("Liquidius: reopened (double-click while running)")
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

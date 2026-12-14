// The settings panel, modelled on Displaperture's: a wallpaper preview with a checkbox
// in each corner, then grouped rows. Open it by double-clicking Liquidius while it runs.

import AppKit
import SwiftUI
import ServiceManagement

extension Notification.Name {
    static let menuBarIconSettingChanged = Notification.Name("LiquidiusMenuBarIconSettingChanged")
}

final class SettingsWindowController {
    private var window: NSWindow?

    func show(controller: CornerController) {
        // Bring the panel to the front, also when it's already open behind other windows.
        if #available(macOS 14.0, *) { NSApp.activate() } else { NSApp.activate(ignoringOtherApps: true) }
        if let window {
            NSLog("Liquidius: settings panel brought to front")
            window.alphaValue = 1
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
            return
        }
        // First open: lay the panel out completely before anyone sees it. Otherwise SwiftUI
        // draws a first frame, then resizes the window to fit, which shows up as a quick
        // glitch (and could leave empty space at the bottom).
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 560),
                         styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                         backing: .buffered, defer: false)
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.isReleasedWhenClosed = false
        w.animationBehavior = .none
        let host = NSHostingView(rootView: SettingsView(controller: controller)
            .fixedSize(horizontal: false, vertical: true))
        // Report the content's size (so fittingSize works), but don't let SwiftUI resize the
        // window on its own after it's shown.
        host.sizingOptions = [.intrinsicContentSize]
        w.contentView = host
        fit(w, host)
        w.center()
        w.alphaValue = 0                 // invisible until the first real frame is drawn
        w.makeKeyAndOrderFront(nil)
        window = w
        // Measure again after SwiftUI's first pass (fonts, wrapped text), then fade in.
        DispatchQueue.main.async { [weak self] in
            self?.fit(w, host, keepTop: true)
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.12
                w.animator().alphaValue = 1
            }
        }
        // Belt and braces: never leave the panel invisible.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { w.alphaValue = 1 }
        NSLog("Liquidius: settings panel opened (%.0f x %.0f)", w.frame.width, w.frame.height)
    }

    private func fit(_ w: NSWindow, _ host: NSView, keepTop: Bool = false) {
        host.layoutSubtreeIfNeeded()
        // Fall back to a sensible height if SwiftUI hasn't measured yet.
        let h = host.fittingSize.height
        let size = NSSize(width: 420, height: ceil(h > 200 ? h : 820))
        if keepTop && abs(host.frame.height - size.height) < 0.5 { return }   // already right
        let top = w.frame.maxY
        w.setContentSize(size)
        if keepTop { w.setFrameTopLeftPoint(NSPoint(x: w.frame.minX, y: top)) }
    }
}

/// Rectangle with a separate radius per corner (macOS 13 has no UnevenRoundedRectangle).
struct PreviewShape: Shape {
    var tl: CGFloat, tr: CGFloat, bl: CGFloat, br: CGFloat

    // Lets SwiftUI animate the corners when a checkbox changes.
    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(AnimatablePair(tl, tr), AnimatablePair(bl, br)) }
        set { tl = newValue.first.first; tr = newValue.first.second
              bl = newValue.second.first; br = newValue.second.second }
    }

    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + tl, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - tr, y: r.minY))
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.maxY), radius: tr)
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - br))
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.maxY), radius: br)
        p.addLine(to: CGPoint(x: r.minX + bl, y: r.maxY))
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.minY), radius: bl)
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + tl))
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.minY), radius: tl)
        p.closeSubpath()
        return p
    }
}

struct SettingsView: View {
    let controller: CornerController

    @AppStorage("radius") private var radius: Double = 10
    @AppStorage("continuous") private var continuous = true
    @AppStorage("lockMode") private var lockMode = LockMode.stayOn.rawValue
    @AppStorage("showMenuBarIcon") private var showMenuBarIcon = true
    @AppStorage("display.primary") private var primaryDisplay = true
    @AppStorage("display.secondary") private var secondaryDisplays = true
    @AppStorage("roundSpaces") private var roundSpaces = true
    @AppStorage("cursorFence") private var cursorFence = false
    @AppStorage("corner.topLeft") private var tl = true
    @AppStorage("corner.topRight") private var tr = true
    @AppStorage("corner.bottomLeft") private var bl = true
    @AppStorage("corner.bottomRight") private var br = true
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var showRadius = false             // name normally, number while dragging
    @State private var hideRadius: DispatchWorkItem?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            preview
            card {
                row("Shape") {
                    Picker("", selection: $continuous) {
                        Text("Continuous").tag(true)
                        Text("Circular").tag(false)
                    }
                    .labelsHidden().pickerStyle(.menu).fixedSize()
                }
                Divider()
                row("Radius") {
                    RadiusSlider(value: $radius)
                }
                .padding(.top, 8)
                .padding(.bottom, 24)   // room for the tick labels
            }
            card {
                row("Primary display") {
                    Toggle("", isOn: $primaryDisplay).labelsHidden().toggleStyle(.switch)
                }
                Divider()
                row("Secondary displays") {
                    Toggle("", isOn: $secondaryDisplays).labelsHidden().toggleStyle(.switch)
                }
                Divider()
                row("Round desktops when switching Spaces") {
                    Toggle("", isOn: $roundSpaces).labelsHidden().toggleStyle(.switch)
                }
                Divider()
                row("Keep pointer inside rounded corners") {
                    Toggle("", isOn: $cursorFence).labelsHidden().toggleStyle(.switch)
                }
            }
            card {
                row("Lock screen") {
                    Picker("", selection: $lockMode) {
                        Text("Stay on").tag(LockMode.stayOn.rawValue)
                        Text("Pour in after unlock").tag(LockMode.fadeOnLock.rawValue)
                    }
                    .labelsHidden().pickerStyle(.menu).fixedSize()
                }
                Divider()
                row("Launch at login") {
                    Toggle("", isOn: $launchAtLogin).labelsHidden().toggleStyle(.switch)
                }
                Divider()
                row("Show menu bar icon") {
                    Toggle("", isOn: $showMenuBarIcon).labelsHidden().toggleStyle(.switch)
                }
            }
            Text(showMenuBarIcon
                 ? "To change your settings or quit Liquidius later, click the Liquidius icon in the menu bar."
                 : "To change your settings or quit Liquidius later, open Liquidius again while it's running, for example by double-clicking it in Applications.")
                .font(.callout)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 34)      // clears the traffic lights
        .padding(.bottom, 22)
        .frame(width: 420)
        .edgesIgnoringSafeArea(.top)   // no empty band under the transparent title bar
        .onChange(of: radius) { v in
            let snapped = RadiusSlider.snap(v)
            if snapped != v { radius = snapped; return }   // re-enters with the snapped value
            controller.sync(fadeInNew: false)
            flashRadius()
        }
        .onChange(of: continuous) { _ in controller.sync(fadeInNew: false) }
        .onChange(of: lockMode) { _ in controller.rebuild(fadeIn: false) }
        .onChange(of: tl) { on in controller.setCorner(.topLeft, on: on) }
        .onChange(of: tr) { on in controller.setCorner(.topRight, on: on) }
        .onChange(of: bl) { on in controller.setCorner(.bottomLeft, on: on) }
        .onChange(of: br) { on in controller.setCorner(.bottomRight, on: on) }
        .onChange(of: launchAtLogin) { on in setLaunchAtLogin(on) }
        .onChange(of: primaryDisplay) { _ in controller.displaysChanged() }
        .onChange(of: secondaryDisplays) { _ in controller.displaysChanged() }
        .onChange(of: roundSpaces) { _ in controller.spacesSettingChanged() }
        .onChange(of: cursorFence) { _ in controller.cursorSettingChanged() }
        .onChange(of: showMenuBarIcon) { _ in
            NotificationCenter.default.post(name: .menuBarIconSettingChanged, object: nil)
        }
    }

    // Wallpaper preview: corners follow the radius (exaggerated so small values still read)
    // and go square when that corner's checkbox is off.
    private var preview: some View {
        let r = CGFloat(radius) * 1.3
        let bezel: CGFloat = 6
        // Concentric: every bezel corner is the screen corner's radius plus the bezel width,
        // around the same centre, so the black frame hugs the wallpaper at any radius.
        let inner = (tl ? r : 0, tr ? r : 0, bl ? r : 0, br ? r : 0)
        return ZStack {
            PreviewShape(tl: inner.0 + bezel, tr: inner.1 + bezel, bl: inner.2 + bezel, br: inner.3 + bezel)
                .fill(Color.black)
            wallpaper
                .clipShape(PreviewShape(tl: inner.0, tr: inner.1, bl: inner.2, br: inner.3))
            ZStack {
                if showRadius {
                    GlassText(backdrop: wallpaper) { RadiusGlyphs(value: Int(radius.rounded())) }
                        .transition(.opacity)
                } else {
                    GlassText(backdrop: wallpaper) { Text("Liquidius").glassFont(42) }
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.25), value: showRadius)
        }
        .frame(width: 376, height: 190)
        .animation(.spring(response: 0.6, dampingFraction: 0.55), value: [tl, tr, bl, br])
        .overlay(alignment: .topLeading) { cornerBox($tl) }
        .overlay(alignment: .topTrailing) { cornerBox($tr) }
        .overlay(alignment: .bottomLeading) { cornerBox($bl) }
        .overlay(alignment: .bottomTrailing) { cornerBox($br) }
    }

    /// Show the number while the slider moves, then fade back to the name.
    private var wallpaper: some View {
        Image(nsImage: NSImage(named: "Wallpaper") ?? NSImage())
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(width: 376 - 12, height: 190 - 12)
            .clipped()
    }

    private func flashRadius() {
        showRadius = true
        hideRadius?.cancel()
        let work = DispatchWorkItem { showRadius = false }
        hideRadius = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    private func cornerBox(_ on: Binding<Bool>) -> some View {
        Toggle("", isOn: on).toggleStyle(.checkbox).labelsHidden().padding(18)
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .padding(.horizontal, 14)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.045)))
    }

    private func row<Control: View>(_ label: String, @ViewBuilder _ control: () -> Control) -> some View {
        HStack {
            Text(label)
            Spacer()
            control()
        }
        .frame(minHeight: 44)
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            let alert = NSAlert(error: error)
            alert.informativeText = "Move Liquidius.app to /Applications and try again."
            alert.runModal()
        }
    }
}

extension Text {
    func glassFont(_ size: CGFloat) -> Text {
        font(.system(size: size, weight: .bold, design: .rounded))
    }
}

/// The radius number. Rolls its digits on macOS 14+, updates plainly on 13.
struct RadiusGlyphs: View {
    let value: Int

    var body: some View {
        let t = Text("\(value) pt").glassFont(46).monospacedDigit()
        if #available(macOS 14.0, *) {
            t.contentTransition(.numericText(value: Double(value)))
                .animation(.snappy(duration: 0.25), value: value)
        } else {
            t
        }
    }
}

/// Liquid-glass lettering. The letters are windows onto a blurred, slightly magnified and
/// brightened copy of the wallpaper (so the picture refracts and frosts through them),
/// with a bright rim on the top edge, a darker rim underneath and a soft shadow.
/// The backdrop must have the same frame as the picture it sits on; both are centred.
struct GlassText<Backdrop: View, Glyphs: View>: View {
    let backdrop: Backdrop
    let glyphs: Glyphs

    init(backdrop: Backdrop, @ViewBuilder glyphs: () -> Glyphs) {
        self.backdrop = backdrop
        self.glyphs = glyphs()
    }

    var body: some View {
        backdrop
            .blur(radius: 6)
            .scaleEffect(1.08)          // refraction: the picture looks magnified through the glass
            .brightness(0.12)
            .saturation(1.25)
            .mask(glyphs)
            .overlay(Color.white.opacity(0.18).mask(glyphs))          // clear glass sheen
            .overlay(rim(.white.opacity(0.9), offset: 1.5))           // specular top edge
            .overlay(rim(.black.opacity(0.2), offset: -1.2))          // shaded bottom edge
            .shadow(color: .black.opacity(0.22), radius: 8, y: 3)
    }

    /// A thin sliver along one edge of each glyph.
    private func rim(_ color: Color, offset: CGFloat) -> some View {
        color.mask(
            ZStack {
                glyphs
                glyphs.offset(y: offset).blendMode(.destinationOut)
            }
            .compositingGroup()
        )
    }
}

/// Radius slider with two labelled tick marks that it snaps to: the MacBook Pro's display
/// corner (20 pt) and the Pro OLED's (26 pt). Values in between round to whole points.
struct RadiusSlider: View {
    @Binding var value: Double
    static let range: ClosedRange<Double> = 4...30
    static let marks: [(value: Double, label: String)] = [(20, "MacBook Pro"), (26, "Pro OLED")]
    private let width: CGFloat = 230
    private let knobInset: CGFloat = 10   // the track starts and ends under the knob's centre

    static func snap(_ v: Double) -> Double {
        for m in marks where abs(v - m.value) < 1.2 { return m.value }
        return v.rounded()
    }

    var body: some View {
        // Only the slider takes part in layout, so the bar lines up with the row's label;
        // the ticks hang underneath as an overlay.
        Slider(value: $value, in: Self.range)
            .frame(width: width)
            .overlay(alignment: .bottomLeading) { ticks.offset(y: 22) }   // clear gap below the knob, like macOS
    }

    private var ticks: some View {
            ZStack(alignment: .topLeading) {
                ForEach(Self.marks.indices, id: \.self) { i in
                    let m = Self.marks[i]
                    let x = knobInset + CGFloat((m.value - Self.range.lowerBound) /
                        (Self.range.upperBound - Self.range.lowerBound)) * (width - knobInset * 2)
                    let first = i == 0
                    let selected = abs(value - m.value) < 0.5
                    VStack(alignment: first ? .trailing : .leading, spacing: 1) {
                        // the tick always shows; its label darkens while the knob sits on it
                        Rectangle().fill(Color.secondary.opacity(0.5)).frame(width: 1, height: 4)
                        Text(m.label).font(.system(size: 9))
                            .foregroundColor(selected ? .primary : .secondary).fixedSize()
                    }
                    .animation(.easeInOut(duration: 0.15), value: selected)
                    // first label hangs to the left of its tick, second to the right, so they never collide
                    .frame(width: 80, alignment: first ? .trailing : .leading)
                    .offset(x: first ? x - 80 + 0.5 : x - 0.5)
                }
            }
            .frame(width: width, height: 18, alignment: .topLeading)
    }
}

import AppKit
import Carbon.HIToolbox
import Observation
import SwiftUI

/// Eva in the notch. Two fixed-size panels that are never resized or re-laid out:
///
/// - the **island**, always there: a black pill around the camera with Eva's face (Core
///   Animation, no SwiftUI) on the left and a status light on the right. Click it to ask.
/// - the **quick ask**, made once and shown on demand: a composer and the latest answer.
///   It is a non-activating panel, so typing goes to it without bringing Eva's window forward
///   and the app you were in stays active.
///
/// ⌘⇧9 opens and closes it from any app; Esc or a click elsewhere closes it.
@MainActor
final class NotchController {
    static let quickSize = CGSize(width: 580 + 2 * NotchSilhouette.flare, height: 380)

    private let model: AppModel
    private let island = IslandPanel()
    private let islandView = IslandView()
    private lazy var quick = makeQuickPanel()
    private let state = QuickAskState()
    private var outsideClicks: Any?
    private var hotKey: EventHotKeyRef?

    init(model: AppModel) {
        self.model = model
        island.contentView = islandView
        islandView.onClick = { [weak self] in self?.toggle() }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.place() }
        }
        registerHotKey()
        follow()
        place()
    }

    var isOpen: Bool { state.isOpen }

    /// ⌘⇧9 from any app. A Carbon hot key needs no Accessibility permission.
    private func registerHotKey() {
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            let notch = Unmanaged<NotchController>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { notch.toggle() }
            return noErr
        }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), nil)
        let id = EventHotKeyID(signature: OSType(0x4576_6121), id: 1)
        if RegisterEventHotKey(UInt32(kVK_ANSI_9), UInt32(cmdKey | shiftKey), id, GetApplicationEventTarget(), 0, &hotKey) != noErr {
            NSLog("Eva could not register ⌘⇧9 for the notch; another app may have it")
        }
    }

    /// Keeps the island's face and light in step with Eva's mood, and shows or hides it with
    /// the setting. Only these two values are watched, so nothing else redraws it.
    private func follow() {
        withObservationTracking {
            islandView.apply(mood: model.mood, palette: Self.palette(model))
            _ = model.showNotch
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.follow()
                self?.place()
            }
        }
    }

    func toggle() {
        state.isOpen ? close() : open()
    }

    func open() {
        guard model.showNotch, !state.isOpen, let screen = Self.screen else { return }
        state.isOpen = true
        quick.setFrame(Self.quickFrame(on: screen), display: false)
        quick.alphaValue = 0
        quick.makeKeyAndOrderFront(nil)
        island.orderOut(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            quick.animator().alphaValue = 1
        }
        state.focusComposer += 1
        outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    func close() {
        guard state.isOpen else { return }
        state.isOpen = false
        if let outsideClicks { NSEvent.removeMonitor(outsideClicks) }
        outsideClicks = nil
        quick.orderOut(nil)
        place()
    }

    private func place() {
        guard model.showNotch, let screen = Self.screen else {
            close()
            island.orderOut(nil)
            return
        }
        guard !state.isOpen else { return }
        let notch = Self.notchSize(on: screen)
        let ear = notch.height + 6
        let size = CGSize(width: notch.width + 2 * ear + 2 * IslandView.flare, height: notch.height)
        let frame = NSRect(x: screen.frame.midX - size.width / 2, y: screen.frame.maxY - size.height, width: size.width, height: size.height)
        if island.frame != frame {
            island.setFrame(frame, display: true)
        }
        islandView.ear = ear
        if !island.isVisible {
            island.orderFrontRegardless()
        }
    }

    private func makeQuickPanel() -> QuickPanel {
        let panel = QuickPanel()
        panel.onEscape = { [weak self] in self?.close() }
        let root = QuickAskView(state: state, notchWidth: Self.screen.map { Self.notchSize(on: $0).width } ?? 190, onClose: { [weak self] in self?.close() }, onOpenEva: { [weak self] in
            self?.model.route = .chat
            self?.close()
        })
            .environment(model)
        let hosting = NSHostingView(rootView: root)
        hosting.sizingOptions = []
        panel.contentView = hosting
        return panel
    }

    // MARK: Geometry

    /// The built-in screen (it has the notch), or the main one.
    private static var screen: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens.first
    }

    private static func notchSize(on screen: NSScreen) -> CGSize {
        if screen.safeAreaInsets.top > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            return CGSize(width: screen.frame.width - left.width - right.width, height: screen.safeAreaInsets.top)
        }
        return CGSize(width: 190, height: max(24, screen.frame.maxY - screen.visibleFrame.maxY))
    }

    private static func quickFrame(on screen: NSScreen) -> NSRect {
        NSRect(x: screen.frame.midX - quickSize.width / 2, y: screen.frame.maxY - quickSize.height, width: quickSize.width, height: quickSize.height)
    }

    /// The hardware notch is black, so the island uses a dark theme: the chosen one when it
    /// is dark, Obsidian otherwise.
    static func palette(_ model: AppModel) -> Palette {
        var palette = model.appearance.colorScheme == .dark ? model.appearance.palette : .dark
        palette.background = .black
        return palette
    }
}

/// Whether the quick ask is open, shared with its SwiftUI content.
@MainActor
@Observable
final class QuickAskState {
    var isOpen = false
    /// Bumped each time it opens, so the composer takes the keyboard.
    var focusComposer = 0
}

// MARK: - Panels

/// Floats over the menu bar on every Space, full-screen apps included.
class NotchPanelBase: NSPanel {
    init(focusable: Bool) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = focusable
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isExcludedFromWindowsMenu = true
        becomesKeyOnlyIfNeeded = !focusable
    }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

final class IslandPanel: NotchPanelBase {
    init() { super.init(focusable: false) }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class QuickPanel: NotchPanelBase {
    var onEscape: (() -> Void)?
    init() { super.init(focusable: true) }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// Esc anywhere in the panel closes it.
    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == UInt16(kVK_Escape) { onEscape?() } else { super.keyDown(with: event) }
    }
}

/// The closed island, drawn with layers only: a black shape that flares into the menu bar
/// like the hardware notch, Eva's face on the left, and on the right a small waveform that
/// moves only while she's busy. No coloured dot: next to the camera that reads as "recording".
final class IslandView: NSView {
    var onClick: (() -> Void)?
    var ear: CGFloat = 42 { didSet { needsLayout = true } }

    /// Width of the outward curves where the island meets the menu bar.
    static let flare: CGFloat = 6

    private let shape = CAShapeLayer()
    private let face = FaceLayerView()
    private let wave = CALayer()
    private var bars: [CALayer] = []
    private var mood: EvaMood?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        shape.fillColor = NSColor.black.cgColor
        layer?.addSublayer(shape)
        addSubview(face)
        for _ in 0..<4 {
            let bar = CALayer()
            bar.backgroundColor = NSColor.white.withAlphaComponent(0.9).cgColor
            bars.append(bar)
            wave.addSublayer(bar)
        }
        wave.opacity = 0
        layer?.addSublayer(wave)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shape.frame = bounds
        shape.path = Self.path(in: bounds)
        let body = bounds.insetBy(dx: Self.flare, dy: 0)
        let faceSize = max(14, bounds.height - 12)
        face.frame = NSRect(x: body.minX + (ear - faceSize) / 2 + 2, y: (bounds.height - faceSize) / 2, width: faceSize, height: faceSize)
        let barWidth: CGFloat = 2.5, gap: CGFloat = 2.5
        let waveWidth = CGFloat(bars.count) * barWidth + CGFloat(bars.count - 1) * gap
        let waveHeight = max(8, bounds.height * 0.42)
        wave.frame = CGRect(x: body.maxX - ear / 2 - waveWidth / 2 - 2, y: (bounds.height - waveHeight) / 2, width: waveWidth, height: waveHeight)
        for (index, bar) in bars.enumerated() {
            bar.frame = CGRect(x: CGFloat(index) * (barWidth + gap), y: 0, width: barWidth, height: waveHeight)
            bar.cornerRadius = barWidth / 2
        }
        CATransaction.commit()
    }

    /// The notch's own silhouette: square to the screen's top edge with small outward curves,
    /// round at the bottom.
    private static func path(in rect: CGRect) -> CGPath {
        let flare = Self.flare
        let bottom = min(rect.height / 2.2, 12)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.minX + flare, y: rect.minY + flare), control: CGPoint(x: rect.minX + flare, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + flare, y: rect.maxY - bottom))
        path.addQuadCurve(to: CGPoint(x: rect.minX + flare + bottom, y: rect.maxY), control: CGPoint(x: rect.minX + flare, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - flare - bottom, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - flare, y: rect.maxY - bottom), control: CGPoint(x: rect.maxX - flare, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - flare, y: rect.minY + flare))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.maxX - flare, y: rect.minY))
        path.closeSubpath()
        return path
    }

    func apply(mood: EvaMood, palette: Palette) {
        guard mood != self.mood else { return }
        self.mood = mood
        face.apply(FaceLayerView.Config(
            mood: FaceLayerView.Mood(mood),
            hue: 0.55,
            showsDot: false,
            dot: .clear,
            ring: .black,
            cyan: NSColor(palette.cyan),
            attention: NSColor(palette.attention),
            warning: NSColor(palette.warning),
            danger: NSColor(palette.danger)
        ))
        for bar in bars { bar.removeAllAnimations() }
        let busy = mood == .thinking || mood == .speaking || mood == .waking
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.25)
        wave.opacity = busy ? 1 : 0
        CATransaction.commit()
        guard busy else { return }
        // Each bar rises and falls on its own beat; slower while she thinks, livelier as she answers.
        let speed: CFTimeInterval = mood == .thinking || mood == .waking ? 0.9 : 0.45
        for (index, bar) in bars.enumerated() {
            let bounce = CABasicAnimation(keyPath: "transform.scale.y")
            bounce.fromValue = 0.3
            bounce.toValue = 1
            bounce.duration = speed + Double(index % 2) * 0.12
            bounce.autoreverses = true
            bounce.repeatCount = .infinity
            bounce.beginTime = CACurrentMediaTime() + Double(index) * 0.11
            bounce.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            bar.add(bounce, forKey: "bounce")
        }
    }
}

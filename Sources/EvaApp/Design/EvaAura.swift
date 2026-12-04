import AppKit
import QuartzCore
import SwiftUI

/// The glow around Eva's face: a soft halo that breathes, and two thin rings that turn.
/// Thinking turns them faster, listening pulses, answering shimmers.
///
/// Core Animation layers, like the face: the window server animates them, so an idle Eva
/// costs the app no work per frame.
struct EvaAura: NSViewRepresentable {
    var mood: EvaMood
    var size: CGFloat

    func makeNSView(context: Context) -> AuraLayerView {
        AuraLayerView()
    }

    func updateNSView(_ view: AuraLayerView, context: Context) {
        let palette = context.environment.palette
        view.apply(AuraLayerView.Config(
            mood: mood,
            primary: NSColor(palette.cyan),
            secondary: NSColor(palette.attention),
            accent: NSColor(mood == .error ? palette.danger : mood == .waking ? palette.warning : mood == .dreaming || mood == .listening ? palette.attention : palette.cyan)
        ))
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: AuraLayerView, context: Context) -> CGSize? {
        CGSize(width: size, height: size)
    }
}

final class AuraLayerView: NSView {
    struct Config: Equatable {
        var mood: EvaMood
        var primary: NSColor
        var secondary: NSColor
        var accent: NSColor
    }

    private let halo = CAGradientLayer()
    private let outerRing = CAGradientLayer()
    private let outerMask = CAShapeLayer()
    private let innerRing = CAGradientLayer()
    private let innerMask = CAShapeLayer()
    private let ripple = CAShapeLayer()
    private var config: Config?
    private var lastLayoutSize: CGSize = .zero

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        halo.type = .radial
        halo.startPoint = CGPoint(x: 0.5, y: 0.5)
        halo.endPoint = CGPoint(x: 1, y: 1)
        for ring in [outerRing, innerRing] {
            ring.type = .conic
            ring.startPoint = CGPoint(x: 0.5, y: 0.5)
            ring.endPoint = CGPoint(x: 0.5, y: 0)
        }
        for mask in [outerMask, innerMask] {
            mask.fillColor = nil
            mask.strokeColor = NSColor.black.cgColor
            mask.lineCap = .round
        }
        innerMask.lineDashPattern = [2, 7]
        outerRing.mask = outerMask
        innerRing.mask = innerMask
        ripple.fillColor = nil
        ripple.lineWidth = 1.2
        ripple.opacity = 0
        for sublayer in [halo, ripple, outerRing, innerRing] {
            layer?.addSublayer(sublayer)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let size = min(bounds.width, bounds.height)
        let frame = CGRect(x: (bounds.width - size) / 2, y: (bounds.height - size) / 2, width: size, height: size)
        let scale = window?.backingScaleFactor ?? 2
        for sublayer in [halo, outerRing, innerRing, outerMask, innerMask, ripple] {
            sublayer.contentsScale = scale
        }
        halo.frame = frame
        for ring in [outerRing, innerRing] { ring.frame = frame }
        outerMask.frame = CGRect(origin: .zero, size: frame.size)
        innerMask.frame = outerMask.frame
        outerMask.lineWidth = max(1.5, size * 0.008)
        innerMask.lineWidth = max(1, size * 0.006)
        outerMask.path = CGPath(ellipseIn: CGRect(origin: .zero, size: frame.size).insetBy(dx: size * 0.2, dy: size * 0.2), transform: nil)
        innerMask.path = CGPath(ellipseIn: CGRect(origin: .zero, size: frame.size).insetBy(dx: size * 0.25, dy: size * 0.25), transform: nil)
        ripple.frame = frame
        ripple.path = CGPath(ellipseIn: CGRect(origin: .zero, size: frame.size).insetBy(dx: size * 0.3, dy: size * 0.3), transform: nil)
        CATransaction.commit()
        if let config, bounds.size != lastLayoutSize {
            lastLayoutSize = bounds.size
            startAnimations(config)
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil, let config { startAnimations(config) }
    }

    func apply(_ new: Config) {
        guard new != config else { return }
        config = new
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let strength: CGFloat = switch new.mood {
        case .asleep: 0.12
        case .idle: 0.28
        case .dreaming: 0.34
        case .error: 0.3
        default: 0.45
        }
        halo.colors = [
            new.accent.withAlphaComponent(strength).cgColor,
            new.secondary.withAlphaComponent(strength * 0.35).cgColor,
            NSColor.clear.cgColor,
        ]
        halo.locations = [0, 0.45, 1]
        let ringAlpha: CGFloat = new.mood == .asleep ? 0.25 : 0.9
        outerRing.colors = [
            new.primary.withAlphaComponent(0).cgColor,
            new.primary.withAlphaComponent(ringAlpha).cgColor,
            new.secondary.withAlphaComponent(ringAlpha).cgColor,
            new.primary.withAlphaComponent(0).cgColor,
        ]
        innerRing.colors = [
            new.secondary.withAlphaComponent(ringAlpha * 0.8).cgColor,
            new.primary.withAlphaComponent(0.05).cgColor,
            new.secondary.withAlphaComponent(ringAlpha * 0.8).cgColor,
        ]
        ripple.strokeColor = new.accent.withAlphaComponent(0.7).cgColor
        CATransaction.commit()
        if bounds.width > 0 {
            lastLayoutSize = bounds.size
            startAnimations(new)
        } else {
            needsLayout = true
        }
    }

    private func startAnimations(_ config: Config) {
        for sublayer in [halo, outerRing, innerRing, ripple] { sublayer.removeAllAnimations() }
        let (turn, breath): (CFTimeInterval, CFTimeInterval) = switch config.mood {
        case .asleep: (40, 6)
        case .idle: (16, 4.5)
        case .waking: (6, 1.6)
        case .thinking: (2.6, 1.4)
        case .speaking: (5, 0.7)
        case .listening: (7, 0.9)
        case .dreaming: (28, 5.2)
        case .error: (30, 3)
        }
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0
        spin.toValue = -2 * Double.pi
        spin.duration = turn
        spin.repeatCount = .infinity
        outerRing.add(spin, forKey: "spin")
        let counter = CABasicAnimation(keyPath: "transform.rotation.z")
        counter.fromValue = 0
        counter.toValue = 2 * Double.pi
        counter.duration = turn * 1.7
        counter.repeatCount = .infinity
        innerRing.add(counter, forKey: "spin")

        let breathe = CABasicAnimation(keyPath: "transform.scale")
        breathe.fromValue = 0.94
        breathe.toValue = config.mood.isBusy ? 1.14 : 1.04
        breathe.duration = breath
        breathe.autoreverses = true
        breathe.repeatCount = .infinity
        breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        halo.add(breathe, forKey: "breathe")

        guard config.mood == .speaking || config.mood == .waking || config.mood == .listening else { return }
        // Rings that spread outward, like sound.
        let grow = CABasicAnimation(keyPath: "transform.scale")
        grow.fromValue = 1
        grow.toValue = 1.55
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0.8
        fade.toValue = 0
        let group = CAAnimationGroup()
        group.animations = [grow, fade]
        group.duration = 1.8
        group.repeatCount = .infinity
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        ripple.add(group, forKey: "ripple")
    }
}

/// Eva's face inside her aura: the centerpiece of the home screen and of talk mode.
struct EvaPresence: View {
    var mood: EvaMood
    var size: CGFloat = 220

    var body: some View {
        ZStack {
            EvaAura(mood: mood, size: size)
            EvaFace(mood: mood, size: size * 0.36)
        }
        .frame(width: size, height: size)
    }
}

import AppKit
import QuartzCore
import SwiftUI

/// The Eva logo as a living avatar: a white tile, a glossy black face and two eyes
/// that show what Eva is doing.
///
/// Built from Core Animation layers so blinking, glancing and glowing run in the
/// window server — Eva's own process does no per-frame work, idle or busy.
struct EvaFace: NSViewRepresentable {
    var mood: EvaMood
    var hue: Double = 0.55
    var size: CGFloat = 36
    var showsDot = false

    func makeNSView(context: Context) -> FaceLayerView {
        FaceLayerView()
    }

    func updateNSView(_ view: FaceLayerView, context: Context) {
        let palette = context.environment.palette
        view.setAccessibilityLabel("Eva is \(mood.label.lowercased())")
        view.apply(FaceLayerView.Config(
            mood: FaceLayerView.Mood(mood),
            hue: hue,
            showsDot: showsDot,
            dot: NSColor(mood.color(palette)),
            ring: NSColor(palette.background),
            cyan: NSColor(palette.cyan),
            attention: NSColor(palette.attention),
            warning: NSColor(palette.warning),
            danger: NSColor(palette.danger)
        ))
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: FaceLayerView, context: Context) -> CGSize? {
        CGSize(width: size, height: size)
    }
}

final class FaceLayerView: NSView {
    enum Mood: Equatable {
        case off, idle, starting, thinking, working, attention, dreaming, error

        init(_ mood: EvaMood) {
            switch mood {
            case .asleep: self = .off
            case .idle: self = .idle
            case .waking: self = .starting
            case .thinking: self = .thinking
            case .speaking: self = .working
            case .listening: self = .attention
            case .dreaming: self = .dreaming
            case .error: self = .error
            }
        }
    }

    struct Config: Equatable {
        var mood: Mood
        var hue: Double
        var showsDot: Bool
        var dot: NSColor
        var ring: NSColor
        var cyan: NSColor
        var attention: NSColor
        var warning: NSColor
        var danger: NSColor
    }

    private let tile = CAGradientLayer()
    private let face = CAShapeLayer()
    private let gloss = CAGradientLayer()
    private let glossMask = CAShapeLayer()
    private let eyes = CALayer()
    private let leftEye = CALayer()
    private let rightEye = CALayer()
    private let dot = CALayer()
    private var config: Config?
    private var lastLayoutSize: CGSize = .zero

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        tile.cornerCurve = .continuous
        tile.borderColor = NSColor.black.withAlphaComponent(0.08).cgColor
        face.fillColor = NSColor(white: 0.06, alpha: 1).cgColor
        gloss.colors = [NSColor.white.withAlphaComponent(0.22).cgColor, NSColor.white.withAlphaComponent(0).cgColor]
        gloss.startPoint = CGPoint(x: 0.5, y: 0)
        gloss.endPoint = CGPoint(x: 0.5, y: 1)
        gloss.mask = glossMask
        for eye in [leftEye, rightEye] {
            eye.shadowOffset = .zero
            eye.shadowOpacity = 0.9
            eyes.addSublayer(eye)
        }
        for sublayer in [tile, face, gloss, eyes, dot] {
            layer?.addSublayer(sublayer)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let size = min(bounds.width, bounds.height)
        let scale = window?.backingScaleFactor ?? 2
        for sublayer in [tile, face, gloss, glossMask, eyes, leftEye, rightEye, dot] {
            sublayer.contentsScale = scale
        }

        tile.frame = CGRect(x: 0, y: 0, width: size, height: size)
        tile.cornerRadius = size * 0.26
        tile.borderWidth = max(0.5, size / 80)

        let faceRect = CGRect(x: size * 0.13, y: size * 0.225, width: size * 0.74, height: size * 0.55)
        face.frame = faceRect
        face.path = CGPath(ellipseIn: CGRect(origin: .zero, size: faceRect.size), transform: nil)
        gloss.frame = faceRect
        let glossRect = CGRect(x: faceRect.width * 0.09, y: faceRect.height * 0.04, width: faceRect.width * 0.82, height: faceRect.height * 0.5)
        glossMask.frame = CGRect(origin: .zero, size: faceRect.size)
        glossMask.path = CGPath(ellipseIn: glossRect, transform: nil)

        eyes.frame = faceRect
        let eye = size * 0.15
        let gap = size * 0.13
        let midY = faceRect.height / 2 + size * 0.01
        leftEye.bounds = CGRect(x: 0, y: 0, width: eye, height: eye)
        rightEye.bounds = leftEye.bounds
        leftEye.position = CGPoint(x: faceRect.width / 2 - gap / 2 - eye / 2, y: midY)
        rightEye.position = CGPoint(x: faceRect.width / 2 + gap / 2 + eye / 2, y: midY)
        leftEye.cornerRadius = eye / 2
        rightEye.cornerRadius = eye / 2
        leftEye.shadowPath = CGPath(ellipseIn: leftEye.bounds, transform: nil)
        rightEye.shadowPath = CGPath(ellipseIn: rightEye.bounds, transform: nil)

        let dotSize = size * 0.24
        dot.frame = CGRect(x: size * 0.9 - dotSize / 2, y: size * 0.9 - dotSize / 2, width: dotSize, height: dotSize)
        dot.cornerRadius = dotSize / 2
        dot.borderWidth = max(1.5, size * 0.05)
        CATransaction.commit()

        if let config, bounds.size != lastLayoutSize {
            lastLayoutSize = bounds.size
            startAnimations(config, size: size)
        }
    }

    func apply(_ new: Config) {
        guard new != config else { return }
        config = new
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let off = new.mood == .off
        let top = off ? NSColor(white: 0.97, alpha: 1) : NSColor(hue: new.hue, saturation: 0.05, brightness: 1, alpha: 1)
        let bottom = off ? NSColor(white: 0.88, alpha: 1) : NSColor(hue: new.hue, saturation: 0.09, brightness: 0.9, alpha: 1)
        tile.colors = [top.cgColor, bottom.cgColor]
        layer?.opacity = off ? 0.62 : 1
        dot.isHidden = !new.showsDot
        dot.backgroundColor = new.dot.cgColor
        dot.borderColor = new.ring.cgColor

        let (eyeColor, glow): (NSColor, NSColor) = switch new.mood {
        case .off: (NSColor(white: 0.75, alpha: 1), .clear)
        case .idle: (.white, .white)
        case .starting: (.white, new.warning)
        case .thinking: (.white, new.cyan)
        case .working: (NSColor(red: 0.86, green: 1, blue: 1, alpha: 1), new.cyan)
        case .attention: (.white, new.attention)
        case .dreaming: (NSColor(white: 0.92, alpha: 1), new.attention)
        case .error: (NSColor(red: 1, green: 0.55, blue: 0.55, alpha: 1), new.danger)
        }
        for eye in [leftEye, rightEye] {
            eye.backgroundColor = eyeColor.cgColor
            eye.shadowColor = glow.cgColor
        }
        CATransaction.commit()
        if bounds.width > 0 {
            lastLayoutSize = bounds.size
            startAnimations(new, size: min(bounds.width, bounds.height))
        } else {
            needsLayout = true
        }
    }

    /// Each mood is a small set of repeating layer animations; the window server runs them.
    private func startAnimations(_ config: Config, size: CGFloat) {
        for layer in [eyes, leftEye, rightEye] { layer.removeAllAnimations() }
        let size = max(size, 1)
        let baseRadius: CGFloat = switch config.mood {
        case .off: 0
        case .idle, .starting, .error: size * 0.06
        case .thinking: size * 0.09
        case .working: size * 0.11
        case .attention: size * 0.13
        case .dreaming: size * 0.05
        }
        let restingOpenness: CGFloat = switch config.mood {
        case .off: 0.12
        case .dreaming: 0.14
        case .error: 0.55
        default: 1
        }
        for eye in [leftEye, rightEye] {
            eye.shadowRadius = baseRadius
            eye.transform = CATransform3DMakeScale(1, restingOpenness, 1)
        }
        guard config.mood != .off else { return }

        let now = CACurrentMediaTime()
        if config.mood == .starting {
            let open = CABasicAnimation(keyPath: "transform.scale.y")
            open.fromValue = 0.35
            open.toValue = 1
            open.duration = 0.7
            open.autoreverses = true
            open.repeatCount = .infinity
            open.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            for eye in [leftEye, rightEye] { eye.add(open, forKey: "open") }
        } else if config.mood == .dreaming {
            // Closed eyes with a glow that comes and goes, like slow breathing.
            addGlowPulse(from: size * 0.03, to: size * 0.14, duration: 2.6)
        } else if config.mood != .error {
            // A blink every few seconds.
            let blink = CAKeyframeAnimation(keyPath: "transform.scale.y")
            blink.values = [restingOpenness, restingOpenness, 0.1, restingOpenness]
            blink.keyTimes = [0, 0.95, 0.975, 1]
            blink.duration = 3.6 + config.hue * 2.2
            blink.repeatCount = .infinity
            blink.beginTime = now + config.hue * 1.7
            for eye in [leftEye, rightEye] { eye.add(blink, forKey: "blink") }
        }

        switch config.mood {
        case .thinking, .working:
            let glance = CABasicAnimation(keyPath: "transform.translation.x")
            let reach = size * (config.mood == .thinking ? 0.045 : 0.03)
            glance.fromValue = -reach
            glance.toValue = reach
            glance.duration = config.mood == .thinking ? 1.4 : 0.9
            glance.autoreverses = true
            glance.repeatCount = .infinity
            glance.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            eyes.add(glance, forKey: "glance")
            if config.mood == .working { addGlowPulse(from: baseRadius, to: size * 0.17, duration: 0.6) }
        case .attention:
            let pulse = CABasicAnimation(keyPath: "transform.scale")
            pulse.fromValue = 1.04
            pulse.toValue = 1.16
            pulse.duration = 0.8
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            for eye in [leftEye, rightEye] { eye.add(pulse, forKey: "pulse") }
            addGlowPulse(from: baseRadius, to: size * 0.19, duration: 0.8)
        default:
            break
        }
    }

    private func addGlowPulse(from: CGFloat, to: CGFloat, duration: CFTimeInterval) {
        let glow = CABasicAnimation(keyPath: "shadowRadius")
        glow.fromValue = from
        glow.toValue = to
        glow.duration = duration
        glow.autoreverses = true
        glow.repeatCount = .infinity
        for eye in [leftEye, rightEye] { eye.add(glow, forKey: "glow") }
    }
}

/// Small monochrome face for the menu bar.
struct MenuBarFace: View {
    var active: Bool
    var attention: Bool

    var body: some View {
        Image(nsImage: Self.image(active: active, attention: attention))
    }

    static func image(active: Bool, attention: Bool) -> NSImage {
        let size = NSSize(width: 20, height: 16)
        let image = NSImage(size: size, flipped: false) { rect in
            let face = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1.5), xRadius: 6.5, yRadius: 6.5)
            NSColor.black.setFill()
            face.fill()
            NSGraphicsContext.current?.compositingOperation = .destinationOut
            let eyeHeight: CGFloat = active ? 4.6 : 1.4
            for x in [6.0, 12.0] {
                NSBezierPath(ovalIn: NSRect(x: x - 1.8 + (attention ? -0.4 : 0), y: 8 - eyeHeight / 2, width: 3.6 + (attention ? 0.8 : 0), height: eyeHeight)).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}

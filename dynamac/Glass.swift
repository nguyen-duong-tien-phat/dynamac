import SwiftUI

/// The frosted glass behind the Island. Core Animation draws all of it: SwiftUI redraws a gradient on the CPU for
/// every frame of a resize, which dropped frames.
struct GlassBackground: NSViewRepresentable {
    /// Height kept black, so the Island and the notch look like one piece.
    let notchHeight: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func makeNSView(context: Context) -> GlassView { GlassView() }
    func updateNSView(_ view: GlassView, context: Context) {
        view.update(notchHeight: notchHeight, isOpaque: reduceTransparency)
    }
}

final class GlassView: NSView {
    /// How black the glass is, from 0 (only the blur) to 1.
    private static let blackness = 0.55
    private static let sheenHeight: CGFloat = 56
    private static let notchFade: CGFloat = 26

    private let blur = StrongBlurView()
    private let overlay = NSView()
    private let tint = CALayer()
    private let sheen = CAGradientLayer()
    private let notch = CAGradientLayer()
    private var notchHeight: CGFloat = 0

    init() {
        super.init(frame: .zero)
        // The clearest of the dark materials.
        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        blur.state = .active
        for gradient in [sheen, notch] {
            gradient.startPoint = CGPoint(x: 0.5, y: 1)
            gradient.endPoint = CGPoint(x: 0.5, y: 0)
        }
        sheen.colors = [CGColor(gray: 1, alpha: 0.06), CGColor(gray: 1, alpha: 0)]
        notch.colors = [CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 0)]
        overlay.layer = CALayer()
        overlay.wantsLayer = true
        [tint, sheen, notch].forEach { overlay.layer?.addSublayer($0) }
        for view in [blur, overlay] {
            view.autoresizingMask = [.width, .height]
            addSubview(view)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        placeLayers()
    }

    func update(notchHeight: CGFloat, isOpaque: Bool) {
        self.notchHeight = notchHeight
        withoutLayerAnimation {
            tint.backgroundColor = CGColor(gray: isOpaque ? 0.11 : 0, alpha: isOpaque ? 0.96 : Self.blackness)
        }
        placeLayers()
    }

    private func placeLayers() {
        withoutLayerAnimation {
            tint.frame = bounds
            sheen.frame = CGRect(x: 0, y: bounds.maxY - notchHeight - Self.sheenHeight,
                                 width: bounds.width, height: Self.sheenHeight)
            notch.isHidden = notchHeight == 0
            let height = notchHeight + Self.notchFade
            notch.frame = CGRect(x: 0, y: bounds.maxY - height, width: bounds.width, height: height)
            notch.locations = [0, NSNumber(value: notchHeight / height), 1]
        }
    }
}

/// Blurs more than AppKit offers, so that text behind the Island does not compete with its own.
private final class StrongBlurView: NSVisualEffectView {
    private static let radius = 45.0

    // AppKit sets up its layers here, again whenever the appearance or state changes.
    override func updateLayer() {
        super.updateLayer()
        strengthen(layer)
    }

    /// The radius is private to AppKit. When anything is not as expected, the normal blur stays.
    private func strengthen(_ layer: CALayer?) {
        let key = "filters.gaussianBlur.inputRadius"
        for sublayer in layer?.sublayers ?? [] {
            if sublayer.name == "backdrop", let radius = sublayer.value(forKeyPath: key) as? Double {
                if radius != Self.radius { sublayer.setValue(Self.radius, forKeyPath: key) }
            } else {
                strengthen(sublayer)
            }
        }
    }
}

/// The bright, thin edge of a piece of glass, brightest at the top left. Animatable, so the radius follows the shape.
struct GlassEdge: View, Animatable {
    var radius: CGFloat
    /// The Island has no edge where it meets the notch.
    var hasNotch = false
    /// White behind the edge, for glass that lies on the Island's own glass.
    var fill = 0.0
    @Environment(\.colorSchemeContrast) private var contrast

    var animatableData: CGFloat {
        get { radius }
        set { radius = newValue }
    }

    var body: some View {
        EdgeLayer(radius: radius, hasNotch: hasNotch, fill: fill, isStrong: contrast == .increased)
    }

    private struct EdgeLayer: NSViewRepresentable {
        let radius: CGFloat
        let hasNotch: Bool
        let fill: Double
        let isStrong: Bool

        func makeNSView(context: Context) -> EdgeView { EdgeView() }
        func updateNSView(_ view: EdgeView, context: Context) {
            view.update(radius: radius, hasNotch: hasNotch, fill: fill, isStrong: isStrong)
        }
    }
}

private final class EdgeView: NSView {
    private let fill = CALayer()
    private let edge = CALayer()
    private let shine = CAGradientLayer()

    init() {
        super.init(frame: .zero)
        edge.borderWidth = 1
        edge.mask = shine
        layer = CALayer()
        for sublayer in [fill, edge] {
            sublayer.cornerCurve = .continuous
            layer?.addSublayer(sublayer)
        }
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    // The edge lies over the buttons and must not take their clicks.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        withoutLayerAnimation {
            for layer in [fill, edge, shine] { layer.frame = bounds }
        }
    }

    func update(radius: CGFloat, hasNotch: Bool, fill white: Double, isStrong: Bool) {
        withoutLayerAnimation {
            fill.backgroundColor = CGColor(gray: 1, alpha: white)
            edge.borderColor = CGColor(gray: 1, alpha: isStrong ? 1 : 0.65)
            for layer in [fill, edge] {
                layer.cornerRadius = radius
                layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
                if !hasNotch { layer.maskedCorners.formUnion([.layerMinXMaxYCorner, .layerMaxXMaxYCorner]) }
            }
            shine.startPoint = CGPoint(x: hasNotch ? 0.5 : 0, y: 1)
            shine.endPoint = CGPoint(x: hasNotch ? 0.5 : 1, y: 0)
            shine.colors = (hasNotch ? [0, 0.4, 0.8] : [1, 0.25, 0.45]).map { CGColor(gray: 0, alpha: $0) }
        }
    }
}

/// Layers animate their own changes, on top of the animation SwiftUI already runs.
private func withoutLayerAnimation(_ change: () -> Void) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    change()
    CATransaction.commit()
}

extension ShapeStyle where Self == Color {
    static var secondaryText: Color { .white.opacity(0.85) }
    /// For text on coral.
    static var onAccent: Color { Color(red: 0.1, green: 0.06, blue: 0.03) }
}

/// A small text button: a coral capsule for the one thing to do, or a glass one.
struct CapsuleButtonStyle: ButtonStyle {
    var isProminent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(isProminent ? .onAccent : .white)
            .padding(.horizontal, 10)
            .frame(height: 22)
            .background {
                if isProminent { Capsule().fill(.accent) } else { GlassEdge(radius: 11, fill: 0.1) }
            }
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Capsule())
    }
}

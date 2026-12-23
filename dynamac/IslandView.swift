import SwiftUI

struct IslandView: View {
    static let switcherHeight: CGFloat = 38

    let island: Island
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let geometry = island.geometry
        let size = geometry.size(for: island.state, cardHeight: island.cardHeight)

        ZStack(alignment: .top) {
            switch island.state {
            case .dot: dot
            case .pill: pill
            case .card:
                card
                    .frame(width: size.width, height: size.height, alignment: .top)
                    .transition(reduceMotion ? .identity : .opacity)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .background { background }
        .clipShape(shape)
        .overlay {
            if !isNotchDot {
                IslandBorder(radius: radius, hasNotch: geometry.notch != nil)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
    }

    private var isNotchDot: Bool { island.state == .dot && island.geometry.notch != nil }

    private var radius: CGFloat {
        switch island.state {
        case .dot: island.geometry.notch == nil ? island.geometry.dotHeight / 2 : 16
        case .pill: IslandGeometry.pillRowHeight / 2
        case .card: 22
        }
    }

    private var shape: UnevenRoundedRectangle {
        let top = island.geometry.notch == nil ? radius : 0
        return UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: radius,
                                      bottomTrailingRadius: radius, topTrailingRadius: top)
    }

    private var background: some View {
        ZStack {
            BackdropBlur()
            LinearGradient(colors: [.black, .black.opacity(isNotchDot ? 1 : 0.65)],
                           startPoint: .top, endPoint: .bottom)
        }
    }

    private var dot: some View {
        openButton {
            island.modules[island.pillIndex].dot
        }
    }

    private var pill: some View {
        openButton {
            island.modules[island.pillIndex].pill
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, 16)
                .frame(height: IslandGeometry.pillRowHeight)
                .padding(.top, island.geometry.topInset)
        }
    }

    private func openButton(@ViewBuilder label: () -> some View) -> some View {
        Button(action: island.openCard) {
            label()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Dynamac, \(island.modules[island.pillIndex].pillText)")
        .accessibilityHint("Opens the Card")
    }

    private var card: some View {
        VStack(spacing: 6) {
            HStack {
                SegmentedSwitcher(titles: island.modules.map(\.title), selection: island.selectedIndex,
                                  select: island.select)
                Spacer()
                island.selected.cardAccessory
            }
            .frame(height: 22)

            island.selected.card
                .frame(height: island.selected.cardHeight - 14, alignment: .top)
        }
        .padding(.init(top: 10, leading: 14, bottom: 14, trailing: 14))
        .padding(.top, island.geometry.topInset)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, island.close)
    }
}

/// The small two-option switcher used in the Card and in Settings.
struct SegmentedSwitcher: View {
    let titles: [String]
    let selection: Int
    let select: (Int) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(titles.indices, id: \.self) { index in
                let isSelected = index == selection
                Button { select(index) } label: {
                    Text(titles[index])
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(isSelected ? 1 : 0.7))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 2)
                        .background(.white.opacity(isSelected ? 0.2 : 0), in: .rect(cornerRadius: 5))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(.white.opacity(0.12), in: .rect(cornerRadius: 7))
    }
}

/// A hairline that fades towards the top. SwiftUI redraws a gradient stroke on the CPU for every frame of a resize,
/// which dropped frames, so Core Animation draws it. Animatable, so the radius follows the Island's shape.
private struct IslandBorder: View, Animatable {
    var radius: CGFloat
    let hasNotch: Bool

    var animatableData: CGFloat {
        get { radius }
        set { radius = newValue }
    }

    var body: some View { BorderLayer(radius: radius, hasNotch: hasNotch) }

    private struct BorderLayer: NSViewRepresentable {
        let radius: CGFloat
        let hasNotch: Bool

        func makeNSView(context: Context) -> BorderView { BorderView() }
        func updateNSView(_ view: BorderView, context: Context) { view.update(radius: radius, hasNotch: hasNotch) }
    }
}

private final class BorderView: NSView {
    private let border = CALayer()
    private let fade = CAGradientLayer()

    init() {
        super.init(frame: .zero)
        border.borderWidth = 1
        border.borderColor = CGColor(gray: 1, alpha: 0.12)
        border.cornerCurve = .continuous
        fade.startPoint = CGPoint(x: 0.5, y: 1)
        fade.endPoint = CGPoint(x: 0.5, y: 0)
        border.mask = fade
        layer = CALayer()
        layer?.addSublayer(border)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    // The border lies over the buttons and must not take their clicks.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        withoutAnimation {
            border.frame = bounds
            fade.frame = bounds
        }
    }

    func update(radius: CGFloat, hasNotch: Bool) {
        withoutAnimation {
            border.cornerRadius = radius
            border.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
            if !hasNotch { border.maskedCorners.formUnion([.layerMinXMaxYCorner, .layerMaxXMaxYCorner]) }
            fade.colors = [CGColor(gray: 0, alpha: hasNotch ? 0 : 0.67), CGColor(gray: 0, alpha: 1)]
        }
    }

    /// Layers animate their own changes, on top of the animation SwiftUI already runs.
    private func withoutAnimation(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }
}

/// Blurs what is behind the window. SwiftUI materials only blur content inside it.
struct BackdropBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

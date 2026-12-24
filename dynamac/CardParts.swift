import SwiftUI

/// One line of a list in a Card.
struct CardRow<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 10) { content }
            .font(.system(size: 12))
            .lineLimit(1)
            .padding(.horizontal, 6)
            .frame(height: 36)
            .background(.white.opacity(isHovered ? 0.1 : 0), in: .rect(cornerRadius: 8))
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
    }
}

struct RemoveButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondaryText)
                .frame(width: 18, height: 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// The top line of a Card with a list.
struct CardHeading: View {
    let title: String
    let canClear: Bool
    let clearHint: String
    let clear: () -> Void

    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if canClear {
                Button("Clear all", action: clear)
                    .buttonStyle(CapsuleButtonStyle())
                    .accessibilityHint(clearHint)
            }
        }
        .padding(.leading, 6)
        .frame(height: 28)
    }
}

/// What a Card says when it has nothing to show, with an optional button.
struct CardMessage<Action: View>: View {
    let title: String
    let detail: String
    let action: Action

    init(_ title: String, _ detail: String, @ViewBuilder action: () -> Action = { EmptyView() }) {
        self.title = title
        self.detail = detail
        self.action = action()
    }

    var body: some View {
        VStack(spacing: 2) {
            Text(title).font(.system(size: 13, weight: .semibold))
            Text(detail)
                .font(.system(size: 11))
                .foregroundStyle(.secondaryText)
                .multilineTextAlignment(.center)
            action
                .buttonStyle(CapsuleButtonStyle(isProminent: true))
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.leading, 6)
    }
}

/// Lights up a round button under the pointer.
struct HoverHighlight<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        content
            .background(.white.opacity(isHovered && isEnabled ? 0.16 : 0), in: .circle)
            .onHover { isHovered = $0 }
    }
}

/// A list in a Card. Chevrons at the bottom stand in for a scroll bar while there is more below.
struct CardList<Rows: View>: View {
    @ViewBuilder let rows: Rows
    @State private var hasMore = false

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) { rows }
                .background {
                    // Reads the scroll position on its own, so scrolling does not run the rows again.
                    GeometryReader { proxy in
                        let visible = proxy.bounds(of: .scrollView)?.maxY ?? .infinity
                        Color.clear.preference(key: HasMoreBelow.self, value: visible < proxy.size.height - 4)
                    }
                }
        }
        .scrollIndicators(.never)
        .onPreferenceChange(HasMoreBelow.self) { [$hasMore] value in
            withAnimation(.easeOut(duration: 0.2)) { $hasMore.wrappedValue = value }
        }
        .mask {
            VStack(spacing: 0) {
                Rectangle()
                LinearGradient(colors: [.black, .black.opacity(0.15)], startPoint: .top, endPoint: .bottom)
                    .overlay { Rectangle().opacity(hasMore ? 0 : 1) }
                    .frame(height: 40)
            }
        }
        .overlay(alignment: .bottom) {
            if hasMore {
                MoreBelow()
                    .frame(width: 14, height: 16)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .transition(.opacity)
            }
        }
    }
}

private struct HasMoreBelow: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// Two chevrons that move up and down. Core Animation moves them outside the app, like the bars of Waveform.
private struct MoreBelow: NSViewRepresentable {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> NSView {
        let chevrons = CAShapeLayer()
        let path = CGMutablePath()
        for y in [5.0, 10.0] { path.addLines(between: [CGPoint(x: 2, y: y + 4), CGPoint(x: 7, y: y), CGPoint(x: 12, y: y + 4)]) }
        chevrons.path = path
        chevrons.fillColor = nil
        chevrons.strokeColor = .white
        chevrons.lineWidth = 1.8
        chevrons.lineCap = .round
        chevrons.lineJoin = .round
        let view = NSView()
        view.layer = CALayer()
        view.layer?.addSublayer(chevrons)
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        guard let chevrons = view.layer?.sublayers?.first else { return }
        guard !reduceMotion else { return chevrons.removeAllAnimations() }
        guard chevrons.animation(forKey: "bob") == nil else { return }
        let bob = CABasicAnimation(keyPath: "transform.translation.y")
        bob.fromValue = 1.5
        bob.toValue = -2.5
        bob.duration = 0.8
        bob.autoreverses = true
        bob.repeatCount = .infinity
        bob.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        bob.isRemovedOnCompletion = false
        chevrons.add(bob, forKey: "bob")
    }
}

extension ShapeStyle where Self == Color {
    static var secondaryText: Color { .white.opacity(0.85) }
    /// Behind the tabs of the Card.
    static var rail: Color { Color(red: 21 / 255, green: 16 / 255, blue: 43 / 255) }
    /// For text on the theme colour.
    static var onAccent: Color { Color(red: 0.1, green: 0.06, blue: 0.03) }
}

/// A small text button: a coloured capsule for the one thing to do, or a grey one.
struct CapsuleButtonStyle: ButtonStyle {
    var isProminent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(isProminent ? .onAccent : .white)
            .padding(.horizontal, 10)
            .frame(height: 22)
            .background(isProminent ? .theme : .white.opacity(0.15), in: .capsule)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Capsule())
    }
}

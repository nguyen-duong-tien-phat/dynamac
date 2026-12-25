import SwiftUI

/// The volume or brightness after a key: a row of equal ticks and the percentage.
struct LevelRow: View {
    /// Its height below an open Card or a notice.
    static let height: CGFloat = 28

    let island: Island
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let level = island.level {
            let tint = Theme.shared.tint
            HStack(spacing: 8) {
                Image(systemName: symbol(level))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tint.color(level.value))
                    .frame(width: 18)
                Ticks(value: level.value, tint: tint)
                    .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: level.value)
                Percentage(value: Int((level.value * 100).rounded()), reduceMotion: reduceMotion)
            }
            .padding(.horizontal, 12)
            .accessibilityHidden(true)
        }
    }

    private func symbol(_ level: LevelChange) -> String {
        switch level.kind {
        case .volume: level.value == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill"
        case .brightness: "sun.max.fill"
        }
    }
}

/// White on the left, the theme colour on the right. A wider row gets more ticks, not wider gaps.
struct Ticks: View, Animatable {
    private static let size = CGSize(width: 1.5, height: 11)
    private static let pitch: CGFloat = 6

    var value: Double
    let tint: Theme.Tint

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let count = Self.count(in: size.width)
            for index in 0..<count {
                let tick = Path(roundedRect: CGRect(x: CGFloat(index) * Self.pitch, y: (size.height - Self.size.height) / 2,
                                                    width: Self.size.width, height: Self.size.height),
                                cornerRadius: Self.size.width / 2)
                let lit = Self.lit(index, of: count, value)
                if lit < 1 { context.fill(tick, with: .color(.white.opacity(0.2))) }
                if lit > 0 {
                    let color = tint.color(Double(index) / Double(max(1, count - 1)))
                    context.fill(tick, with: .color(color.opacity(lit)))
                }
            }
        }
        .frame(height: Self.size.height)
    }

    static func count(in width: CGFloat) -> Int {
        width < size.width ? 0 : Int((width - size.width) / pitch) + 1
    }

    /// How much of a tick is lit. The last one can be lit in part.
    static func lit(_ index: Int, of count: Int, _ value: Double) -> Double {
        max(0, min(1, value * Double(count) - Double(index)))
    }
}

/// The digits that change slide, blur and fade: up for more, down for less.
private struct Percentage: View {
    nonisolated private static let slide: CGFloat = 8
    nonisolated private static let blur: CGFloat = 3

    let value: Int
    let reduceMotion: Bool
    @State private var old: Int?
    @State private var changedAt = Date.distantPast
    @State private var isHeld = false

    var body: some View {
        HStack(spacing: 0) {
            ForEach([100, 10, 1], id: \.self) { place in
                let new = digit(value, place), before = digit(old ?? value, place)
                Text("0").hidden().overlay {
                    if new == before || reduceMotion {
                        Text(new)
                    } else {
                        let up: CGFloat = value > (old ?? value) ? 1 : -1
                        // From 0 to 1 with each change.
                        Color.clear.keyframeAnimator(initialValue: 1.0, trigger: value) { _, part in
                            ZStack {
                                Text(before)
                                    .offset(y: -up * Self.slide * part).blur(radius: Self.blur * part).opacity(1 - part)
                                Text(new)
                                    .offset(y: up * Self.slide * (1 - part)).blur(radius: Self.blur * (1 - part)).opacity(part)
                            }
                            .fixedSize()
                        } keyframes: { _ in
                            MoveKeyframe(0)
                            // A held key changes the number faster than the full time.
                            CubicKeyframe(1, duration: isHeld ? 0.08 : 0.25)
                        }
                    }
                }
            }
            Text("%")
        }
        .font(.system(size: 11, weight: .semibold).monospacedDigit())
        .frame(width: 34, alignment: .trailing)
        .onChange(of: value) { before, _ in
            old = before
            isHeld = -changedAt.timeIntervalSinceNow < 0.15
            changedAt = .now
        }
    }

    /// Empty for a leading zero.
    private func digit(_ value: Int, _ place: Int) -> String {
        value >= place || place == 1 ? "\(value / place % 10)" : ""
    }
}

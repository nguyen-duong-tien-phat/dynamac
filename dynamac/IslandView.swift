import SwiftUI

struct IslandView: View {
    static let switcherHeight: CGFloat = 46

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
        .background(.black)
        .clipShape(shape)
        .overlay {
            if !isNotchDot {
                // Keeps the Island visible over other black windows. A gradient here would be redrawn on the CPU for
                // every frame of a resize, which dropped frames.
                shape.strokeBorder(.white.opacity(0.12))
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
        VStack(spacing: 8) {
            HStack {
                TabBar(modules: island.modules, selection: island.selectedIndex, select: island.select)
                Spacer()
                island.selected.cardAccessory
            }
            .frame(height: TabBar.height)

            ModuleCards(modules: island.modules, selection: island.selectedIndex)
        }
        .padding(.init(top: 10, leading: 14, bottom: 14, trailing: 14))
        .padding(.top, island.geometry.topInset)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, island.close)
    }
}

/// The selected Module's content. The others are built once the Card has opened and nothing moves, and then stay
/// hidden: building one at the moment of a tab change dropped frames.
private struct ModuleCards: View {
    let modules: [any Module]
    let selection: Int
    @State private var built: Set<Int> = []

    var body: some View {
        ZStack(alignment: .top) {
            ForEach(modules.indices, id: \.self) { index in
                let isSelected = index == selection
                if isSelected || built.contains(index) {
                    modules[index].card
                        .frame(height: modules[index].cardHeight - 14, alignment: .top)
                        .opacity(isSelected ? 1 : 0)
                        .allowsHitTesting(isSelected)
                        .accessibilityHidden(!isSelected)
                }
            }
        }
        .frame(height: modules[selection].cardHeight - 14, alignment: .top)
        .task {
            for index in modules.indices {
                try? await Task.sleep(for: .seconds(index == 0 ? Island.animationDuration + 0.05 : 0.05))
                guard !Task.isCancelled else { return }
                built.insert(index)
            }
        }
    }
}

import SwiftUI

struct IslandView: View {
    /// Space above and below a Module's content in the Card.
    static let cardMargin: CGFloat = 10

    let island: Island
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let geometry = island.geometry
        let notice = island.notice
        let size = geometry.size(for: island.state, cardHeight: island.cardHeight, hasNotice: notice != nil,
                                 hasLevel: island.hasLevel)

        ZStack(alignment: .top) {
            switch island.state {
            case .dot: if notice == nil, !island.hasLevel { dot }
            case .pill: if notice == nil, !island.hasLevel { pill }
            case .card:
                let card = geometry.size(for: .card, cardHeight: island.cardHeight)
                self.card
                    .frame(width: card.width, height: card.height, alignment: .top)
                    .transition(reduceMotion ? .identity : .opacity)
            }
            if let notice {
                // One view in both places, so it goes on when the Card opens or closes.
                noticeRow(notice)
                    .geometryGroup()
                    .padding(.top, geometry.topInset + (island.state == .card ? island.cardHeight : 0))
                    .transition(reduceMotion ? .identity : .opacity)
            }
            if island.hasLevel {
                let height = isAlone ? geometry.pillRowHeight : LevelRow.height
                levelRow
                    .frame(height: height)
                    .geometryGroup()
                    .padding(.top, size.height - height)
                    .transition(reduceMotion ? .identity : .opacity)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .background(.black)
        .clipShape(shape)
        .overlay {
            if hasEdge {
                // Keeps the Island visible over other black windows. A gradient here would be redrawn on the CPU for
                // every frame of a resize, which dropped frames.
                // Its top line lies outside the window where the Island comes out of the screen's edge.
                shape.strokeBorder(.white.opacity(0.12)).padding(.top, topGap > 0 ? 0 : -2)
            }
        }
        .foregroundStyle(.white)
        .padding(.top, topGap)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
    }

    /// The Dot and Pill have none below a notch, where it would set them apart from it.
    private var hasEdge: Bool { island.geometry.notch == nil || island.state == .card || island.notice != nil }

    private var topGap: CGFloat {
        island.geometry.topGap(for: island.state, hasNotice: island.notice != nil, hasLevel: island.hasLevel)
    }

    private var radius: CGFloat {
        if island.notice != nil, island.state != .card { return 20 }
        return switch island.state {
        case .dot where island.hasLevel: island.geometry.pillRowHeight / 2
        case .dot: island.geometry.notch == nil ? island.geometry.dotHeight / 2 : 16
        case .pill: island.geometry.pillRowHeight / 2
        case .card: 22
        }
    }

    private var shape: UnevenRoundedRectangle {
        let top = topGap > 0 ? radius : 0
        return UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: radius,
                                      bottomTrailingRadius: radius, topTrailingRadius: top)
    }

    /// The level row has the Island to itself.
    private var isAlone: Bool { island.state != .card && island.notice == nil }

    @ViewBuilder private var levelRow: some View {
        if isAlone {
            openButton { LevelRow(island: island) }
        } else {
            LevelRow(island: island)
                .frame(maxHeight: .infinity)
                .background(.black)
                .background(alignment: .top) { RailEnd().fill(.black).allowsHitTesting(false) }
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
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(height: island.geometry.pillRowHeight)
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

    private func noticeRow(_ notice: Notice) -> some View {
        ZStack {
            NoticeView(content: notice.content, open: island.openNotice, dismiss: island.dismissNotice)
                .id(notice.id)
                .transition(reduceMotion ? .identity : .opacity)
        }
        .frame(height: NoticeView.height)
        .background(.black)
        .background(alignment: .top) { RailEnd().fill(.black).allowsHitTesting(false) }
    }

    private var card: some View {
        HStack(alignment: .top, spacing: 6) {
            TabBar(modules: island.modules, selection: island.selectedIndex, select: island.select)
            ModuleCards(island: island)
                .padding(.vertical, Self.cardMargin)
                .padding(.trailing, 14)
                // Only the content has to stay clear of the notch. The column is beside it.
                .padding(.top, island.geometry.topInset)
        }
        .background {
            CardBlock(selection: CGFloat(island.selectedIndex))
                .fill(.black)
                .background(alignment: .leading) {
                    Color.rail.frame(width: TabBar.width + CardBlock.cornerRadius)
                }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, island.close)
    }
}

/// The selected Module's content. The others are built once the Card has opened and nothing moves, and then stay
/// hidden: building one at the moment of a tab change dropped frames.
private struct ModuleCards: View {
    let island: Island
    @State private var built: Set<ObjectIdentifier> = []

    var body: some View {
        ZStack(alignment: .top) {
            ForEach(island.modules, id: \.tabID) { module in
                let isSelected = module === island.selected
                if isSelected || built.contains(module.tabID) {
                    module.card
                        .frame(height: contentHeight(module), alignment: .top)
                        .opacity(isSelected ? 1 : 0)
                        .allowsHitTesting(isSelected)
                        .accessibilityHidden(!isSelected)
                }
            }
        }
        .frame(height: contentHeight(island.selected), alignment: .top)
        .task {
            try? await Task.sleep(for: .seconds(Island.animationDuration))
            for module in island.modules {
                try? await Task.sleep(for: .seconds(0.05))
                guard !Task.isCancelled else { return }
                built.insert(module.tabID)
            }
        }
    }

    private func contentHeight(_ module: any Module) -> CGFloat {
        island.cardHeight(of: module) - 2 * IslandView.cardMargin
    }
}

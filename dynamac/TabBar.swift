import SwiftUI

/// The column of icons on the left of the Card, one for each Module.
struct TabBar: View {
    static let width: CGFloat = 42
    static let tabHeight: CGFloat = 30
    /// Space above the first tab and below the last one.
    static let margin: CGFloat = 8

    /// The Card is never shorter than this, so every tab always fits.
    static func height(tabs: Int) -> CGFloat { CGFloat(tabs) * tabHeight + 2 * margin }

    let modules: [any Module]
    let selection: Int
    let select: (Int) -> Void
    @State private var hovered: Int?

    var body: some View {
        VStack(spacing: 0) {
            ForEach(modules.indices, id: \.self) { index in
                let isSelected = index == selection
                Button { select(index) } label: {
                    Image(systemName: modules[index].symbol)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(isSelected ? .accent : hovered == index ? .white : .secondaryText)
                        .frame(width: Self.width, height: Self.tabHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hovered = $0 ? index : hovered == index ? nil : hovered }
                .help(modules[index].title)
                .accessibilityLabel(modules[index].title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.vertical, Self.margin)
    }
}

/// The black above a notice, which turns the end of the column into the same corner as the ones beside the active tab.
struct RailEnd: Shape {
    func path(in rect: CGRect) -> Path {
        let panel = rect.minX + TabBar.width, radius = CardBlock.jointRadius, corner = CardBlock.cornerRadius
        var path = Path(CGRect(x: panel, y: rect.minY - corner, width: corner, height: corner))
        path.move(to: CGPoint(x: panel - radius, y: rect.minY))
        path.addArc(tangent1End: CGPoint(x: panel, y: rect.minY), tangent2End: CGPoint(x: panel, y: rect.minY - radius),
                    radius: radius)
        path.addLine(to: CGPoint(x: panel, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

/// The black of the Card: the content panel and the active tab as one piece. The outer corners are left to the
/// Island's own clip.
struct CardBlock: Shape {
    static let cornerRadius: CGFloat = 12
    static let jointRadius: CGFloat = 11

    /// Index of the active tab, or a value in between while the tab slides.
    var selection: CGFloat
    /// On a notch screen the Card comes out of the screen's edge, so the panel has no corner there.
    var isTopSquare = false

    var animatableData: CGFloat {
        get { selection }
        set { selection = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let position = max(0, selection)
        // The first tab also covers the space above it, so it runs into the top edge of the Card.
        let slid = rect.minY + position * TabBar.tabHeight + min(1, position) * TabBar.margin
        let top = max(rect.minY, min(rect.maxY - TabBar.tabHeight, slid))
        let end = rect.minY + TabBar.margin + (position + 1) * TabBar.tabHeight
        // Likewise the last tab of a Card that is only as high as its tabs.
        let room = max(0, rect.maxY - TabBar.margin - end)
        let bottom = min(rect.maxY, end + TabBar.margin * max(0, 1 - room / TabBar.tabHeight))
        // Near an edge of the Card the corners there shrink, until the tab runs into the edge.
        let corners = Self.cornerRadius + Self.jointRadius
        let above = min(1, (top - rect.minY) / corners), below = min(1, (rect.maxY - bottom) / corners)
        let panel = rect.minX + TabBar.width

        var path = Path()
        func corner(_ x: CGFloat, _ y: CGFloat, to nextX: CGFloat, _ nextY: CGFloat, radius: CGFloat) {
            path.addArc(tangent1End: CGPoint(x: x, y: y), tangent2End: CGPoint(x: nextX, y: nextY), radius: radius)
        }
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        corner(panel, rect.minY, to: panel, top, radius: isTopSquare ? 0 : Self.cornerRadius * above)
        corner(panel, top, to: rect.minX, top, radius: Self.jointRadius * above)
        corner(rect.minX, top, to: rect.minX, bottom, radius: Self.cornerRadius * above)
        corner(rect.minX, bottom, to: panel, bottom, radius: Self.cornerRadius * below)
        corner(panel, bottom, to: panel, rect.maxY, radius: Self.jointRadius * below)
        corner(panel, rect.maxY, to: rect.maxX, rect.maxY, radius: Self.cornerRadius * below)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

import CoreGraphics

/// Where the Island sits and how big it is, in AppKit screen coordinates (origin bottom left).
struct IslandGeometry: Equatable {
    var screenFrame: CGRect
    var notch: CGSize?
    var menuBarHeight: CGFloat

    static let cardWidth: CGFloat = 380
    private static let notchMargin: CGFloat = 16
    /// Space above and below the Dot inside the menu bar, on a screen without a notch.
    private static let menuBarGap: CGFloat = 3

    /// Height hidden behind the notch. Pill and Card content starts below it.
    var topInset: CGFloat { notch?.height ?? 0 }

    /// Height of the row the Pill's content sits in.
    static let pillRowHeight: CGFloat = 36

    var dotHeight: CGFloat { notch?.height ?? menuBarHeight - 2 * Self.menuBarGap }

    func size(for state: IslandState, cardHeight: CGFloat) -> CGSize {
        let dotWidth = notch.map { $0.width + 2 * Self.notchMargin } ?? 56
        switch state {
        case .dot: return CGSize(width: dotWidth, height: dotHeight)
        case .pill: return CGSize(width: max(300, dotWidth), height: topInset + Self.pillRowHeight)
        case .card: return CGSize(width: max(Self.cardWidth, dotWidth), height: topInset + cardHeight)
        }
    }

    func frame(for state: IslandState, cardHeight: CGFloat) -> CGRect {
        let size = size(for: state, cardHeight: cardHeight)
        let top = notch == nil ? screenFrame.maxY - Self.menuBarGap : screenFrame.maxY
        return CGRect(x: screenFrame.midX - size.width / 2, y: top - size.height,
                      width: size.width, height: size.height)
    }
}

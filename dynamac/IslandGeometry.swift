import CoreGraphics

/// Where the Island sits and how big it is, in AppKit screen coordinates (origin bottom left).
struct IslandGeometry: Equatable {
    var screenFrame: CGRect
    var notch: CGRect?
    var menuBarHeight: CGFloat

    static let cardWidth: CGFloat = 380
    /// Space above and below the Dot inside the menu bar, on a screen without a notch.
    private static let menuBarGap: CGFloat = 3

    /// Height hidden behind the notch. Pill and Card content starts below it.
    var topInset: CGFloat { notch?.height ?? 0 }

    var dotHeight: CGFloat { notch?.height ?? menuBarHeight - 2 * Self.menuBarGap }

    /// Height of the row the Pill's content sits in: inside the menu bar, or just below the notch that would hide it.
    var pillRowHeight: CGFloat { notch == nil ? dotHeight : 28 }

    /// A notice takes the place of the Dot or Pill, and goes below the Card. It has the width of the Card in both
    /// places, or its text would wrap differently while it moves.
    /// The volume and brightness row takes the place of the Dot or Pill too, and goes below a Card or a notice.
    func size(for state: IslandState, cardHeight: CGFloat, hasNotice: Bool = false, hasLevel: Bool = false) -> CGSize {
        let dotWidth = notch?.width ?? 56, levelHeight = hasLevel ? LevelRow.height : 0
        if hasNotice, state != .card {
            return CGSize(width: max(Self.cardWidth, dotWidth), height: topInset + NoticeView.height + levelHeight)
        }
        switch state {
        case .dot where !hasLevel: return CGSize(width: dotWidth, height: dotHeight)
        // Straight down from the notch, as if the notch itself grew.
        // The volume and brightness row has the size of the Pill.
        case .dot, .pill: return CGSize(width: notch?.width ?? 300, height: topInset + pillRowHeight)
        case .card: return CGSize(width: max(Self.cardWidth, dotWidth), height: topInset + cardHeight
                                        + (hasNotice ? NoticeView.height : 0) + levelHeight)
        }
    }

    func frame(for state: IslandState, cardHeight: CGFloat, hasNotice: Bool = false, hasLevel: Bool = false) -> CGRect {
        let size = size(for: state, cardHeight: cardHeight, hasNotice: hasNotice, hasLevel: hasLevel)
        let top = notch == nil ? screenFrame.maxY - Self.menuBarGap : screenFrame.maxY
        // The notch is not always exactly in the middle.
        return CGRect(x: (notch ?? screenFrame).midX - size.width / 2, y: top - size.height,
                      width: size.width, height: size.height)
    }
}

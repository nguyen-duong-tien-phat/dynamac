import SwiftUI

/// The one colour of the app, chosen in Settings.
@Observable
final class Theme {
    static let shared = Theme()
    private static let key = "theme"

    /// All light enough to read on black, and to put dark text on.
    enum Tint: String, CaseIterable {
        case coral = "Coral", yellow = "Yellow", green = "Green", blue = "Blue", violet = "Violet", pink = "Pink"

        var rgb: [Double] {
            switch self {
            case .coral: [255, 138, 91]
            case .yellow: [255, 201, 77]
            case .green: [95, 217, 138]
            case .blue: [91, 184, 255]
            case .violet: [165, 139, 255]
            case .pink: [255, 122, 178]
            }
        }

        var color: Color { color(1) }

        /// From white at 0 to the full colour at 1. The lowest channel leads a little, which keeps the middle clean.
        func color(_ part: Double) -> Color {
            let part = max(0, min(1, part)), lowest = rgb.min()
            let mixed = rgb.map { (255 - (255 - $0) * ($0 == lowest ? pow(part, 0.8) : part)) / 255 }
            return Color(red: mixed[0], green: mixed[1], blue: mixed[2])
        }
    }

    var tint: Tint { didSet { defaults.set(tint.rawValue, forKey: Self.key) } }
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        tint = defaults.string(forKey: Self.key).flatMap(Tint.init) ?? .coral
    }

    // Without this the implicit main-actor deinit crashes in the Swift runtime back-deployed to macOS 14.
    nonisolated deinit {}
}

extension ShapeStyle where Self == Color {
    /// Read it in a view's body, not in a drawing closure, so the view follows a change.
    static var theme: Color { Theme.shared.tint.color }
}

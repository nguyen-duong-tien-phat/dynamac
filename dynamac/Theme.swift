import SwiftUI

/// The one colour of the app, chosen in Settings.
@Observable
final class Theme {
    static let shared = Theme()
    private static let key = "theme"

    struct Tint: Equatable {
        static let coral = Tint(rgb: [255, 138, 91])
        static let presets: [(name: String, tint: Tint)] = [
            ("Coral", coral), ("Yellow", Tint(rgb: [255, 201, 77])), ("Green", Tint(rgb: [95, 217, 138])),
            ("Blue", Tint(rgb: [91, 184, 255])), ("Violet", Tint(rgb: [165, 139, 255])), ("Pink", Tint(rgb: [255, 122, 178])),
        ]

        /// Red, green and blue from 0 to 255.
        let rgb: [Double]

        /// A colour too dark to read on black, or to put dark text on, is mixed with white until it is light enough.
        init(rgb: [Double]) {
            var mixed = rgb
            for part in stride(from: 0.05, through: 1, by: 0.05) where Self.luminance(mixed) < 0.2 {
                mixed = rgb.map { ($0 + (255 - $0) * part).rounded() }
            }
            self.rgb = mixed
        }

        init?(_ color: NSColor) {
            guard let color = color.usingColorSpace(.sRGB) else { return nil }
            // A wide-gamut colour can lie outside 0 to 1.
            self.init(rgb: [color.redComponent, color.greenComponent, color.blueComponent]
                .map { (max(0, min(1, $0)) * 255).rounded() })
        }

        /// The name of a preset, or its three numbers.
        init?(saved: String) {
            if let preset = Self.presets.first(where: { $0.name == saved }) {
                self = preset.tint
                return
            }
            let rgb = saved.split(separator: " ").compactMap { Double($0) }
            guard rgb.count == 3, rgb.allSatisfy((0...255).contains) else { return nil }
            self.init(rgb: rgb)
        }

        var preset: String? { Self.presets.first { $0.tint == self }?.name }
        var saved: String { preset ?? rgb.map { String(Int($0)) }.joined(separator: " ") }

        /// As WCAG defines it, from 0 to 1.
        private static func luminance(_ rgb: [Double]) -> Double {
            let linear = rgb.map { $0 / 255 }.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
        }

        var color: Color { color(1) }

        /// From white at 0 to the full colour at 1. The lowest channel leads a little, which keeps the middle clean.
        func color(_ part: Double) -> Color {
            let part = max(0, min(1, part)), lowest = rgb.min()
            let mixed = rgb.map { (255 - (255 - $0) * ($0 == lowest ? pow(part, 0.8) : part)) / 255 }
            return Color(red: mixed[0], green: mixed[1], blue: mixed[2])
        }
    }

    var tint: Tint { didSet { defaults.set(tint.saved, forKey: Self.key) } }
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        tint = defaults.string(forKey: Self.key).flatMap { Tint(saved: $0) } ?? .coral
    }

    // Without this the implicit main-actor deinit crashes in the Swift runtime back-deployed to macOS 14.
    nonisolated deinit {}
}

extension ShapeStyle where Self == Color {
    /// Read it in a view's body, not in a drawing closure, so the view follows a change.
    static var theme: Color { Theme.shared.tint.color }
}

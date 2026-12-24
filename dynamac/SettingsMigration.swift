import Foundation

/// Dynamac was sandboxed at first, and its settings were kept in its container.
enum SettingsMigration {
    private static let doneKey = "copiedSandboxSettings"
    private static let keys = ["restingState", "showPlaying", "keepClipboardHistory"]
    private static let sandboxed = URL.homeDirectory
        .appending(path: "Library/Containers/finn.dynamac/Data/Library/Preferences/finn.dynamac.plist")

    /// Copies them once, and leaves the container as it is.
    static func run(from file: URL = sandboxed, to defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: doneKey) else { return }
        defaults.set(true, forKey: doneKey)
        guard let old = NSDictionary(contentsOf: file) else { return }
        for key in keys where defaults.object(forKey: key) == nil {
            defaults.set(old[key], forKey: key)
        }
    }
}

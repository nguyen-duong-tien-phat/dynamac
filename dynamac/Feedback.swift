import Foundation

/// An email to the developer. It opens filled in on Gmail in the browser, where the user sends it. Dynamac sends
/// nothing itself.
struct Feedback {
    static let address = "ndtpptdn798789@gmail.com"
    /// The text travels in a link, which cannot be of any length.
    static let maxLength = 1500

    var isIdea = false
    var text = ""

    var isEmpty: Bool { text.allSatisfy(\.isWhitespace) }

    var url: URL {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let system = ProcessInfo.processInfo.operatingSystemVersion
        var parts = URLComponents(string: "https://mail.google.com/mail/")!
        parts.queryItems = [
            URLQueryItem(name: "view", value: "cm"),
            URLQueryItem(name: "fs", value: "1"),
            URLQueryItem(name: "to", value: Self.address),
            URLQueryItem(name: "su", value: isIdea ? "Dynamac: idea" : "Dynamac: bug"),
            URLQueryItem(name: "body", value: "\(text.prefix(Self.maxLength))\n\nDynamac \(version), macOS \(system.majorVersion)."
                + "\(system.minorVersion).\(system.patchVersion)"),
        ]
        // A plus sign would arrive as a space.
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return parts.url!
    }
}

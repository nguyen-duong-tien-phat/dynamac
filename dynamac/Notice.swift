import CoreGraphics
import Foundation

/// One macOS notification, shown for a moment in the Island. In memory only: its text may not be saved or logged.
nonisolated struct Notice: Identifiable, Equatable, Sendable {
    let id: Int
    var content: Content

    struct Content: Equatable, Sendable {
        /// Empty when macOS does not say it.
        var app = ""
        var bundleID: String?
        var title = ""
        var subtitle = ""
        var body = ""

        /// The same notification, with parts that were still missing before.
        func completes(_ old: Content) -> Bool {
            [\.title, \.subtitle, \.body].allSatisfy { (part: KeyPath<Content, String>) in
                old[keyPath: part].isEmpty || old[keyPath: part] == self[keyPath: part]
            }
        }
    }

    /// Shown from Settings, so anyone can see what a notification looks like. Real ones count up from 1.
    static let sample = Notice(id: 0, content: Content(
        app: "Dynamac", bundleID: Bundle.main.bundleIdentifier, title: "Test notification",
        body: "This is how notifications look in the Island."))
}

/// The notification that shows now, how long it still does, and what comes after it.
nonisolated struct NoticeQueue {
    static let maxWaiting = 5
    static let time: TimeInterval = 5
    /// While others wait.
    static let shortTime: TimeInterval = 2.5

    private(set) var current: Notice?
    private(set) var waiting: [Notice] = []
    private(set) var timeLeft: TimeInterval = 0

    mutating func add(_ notice: Notice) {
        // The same one again only adds what was missing.
        if current?.id == notice.id {
            current = notice
        } else if let index = waiting.firstIndex(where: { $0.id == notice.id }) {
            waiting[index] = notice
        } else {
            waiting.append(notice)
            // What is left out is still in Notification Center.
            if waiting.count > Self.maxWaiting { waiting.removeFirst() }
            if current == nil { next() } else { timeLeft = min(timeLeft, Self.shortTime) }
        }
    }

    mutating func next() {
        current = waiting.isEmpty ? nil : waiting.removeFirst()
        timeLeft = waiting.isEmpty ? Self.time : Self.shortTime
    }

    /// Called repeatedly while one shows. Its time stands still under the pointer.
    mutating func tick(_ elapsed: TimeInterval, isHovered: Bool) {
        guard current != nil else { return }
        if isHovered {
            timeLeft = max(timeLeft, IslandMachine.closeDelay)
        } else {
            timeLeft -= elapsed
            if timeLeft <= 0 { next() }
        }
    }
}

/// A copy of one element of Notification Center's accessibility tree.
nonisolated struct BannerNode {
    var role = ""
    var subrole = ""
    var identifier = ""
    var value = ""
    var description = ""
    /// Such as "bundleIdentifier=com.apple.MobileSMS,threadIdentifier=…".
    var stacking = ""
    var children: [BannerNode] = []

    enum Window {
        case empty
        /// Only banners, all of them readable.
        case banners([(node: BannerNode, content: Notice.Content)])
        /// Notification Center itself, widgets, or something this version does not know. It must stay as it is.
        case other
    }

    /// Set by BannerWatcher, to find the element again.
    var index = 0

    var window: Window {
        var banners: [BannerNode] = []
        guard collect(into: &banners) else { return .other }
        guard !banners.isEmpty else { return .empty }
        var read: [(BannerNode, Notice.Content)] = []
        for banner in banners {
            guard let content = banner.content else { return .other }
            read.append((banner, content))
        }
        return .banners(read)
    }

    /// Part of Notification Center itself, when the user opens it. An empty place for its widgets is always there.
    var isCenter: Bool {
        identifier == "AXNotificationListItems" || (identifier.hasPrefix("widget") && identifier != "widgets-overlay-view")
    }

    private var isBanner: Bool {
        subrole.hasPrefix("AXNotificationCenter")
            && (subrole.contains("Banner") || subrole.contains("Alert"))
    }

    private static let containers: Set = ["AXWindow", "AXGroup", "AXScrollArea", "AXOpaqueProviderGroup", "AXList",
                                          "AXScrollBar", "AXSplitGroup", "AXLayoutArea"]

    /// Returns false when there is anything besides notifications.
    private func collect(into banners: inout [BannerNode]) -> Bool {
        if isBanner {
            var nested: [BannerNode] = []
            for child in children { _ = child.collect(into: &nested) }
            banners += nested.isEmpty ? [self] : nested
            return true
        }
        guard Self.containers.contains(role), !isCenter else { return false }
        return children.allSatisfy { $0.collect(into: &banners) }
    }

    private var texts: [BannerNode] {
        role == "AXStaticText" ? [self] : children.flatMap(\.texts)
    }

    private var hasButton: Bool { role.hasSuffix("Button") || children.contains(where: \.hasButton) }

    /// Nil when it cannot be shown for certain: the text is not clear, or it asks something. An alert stays until the
    /// user answers it, and only macOS has its buttons, such as Snooze, or Allow for a permission.
    var content: Notice.Content? {
        guard !subrole.contains("Alert"), !hasButton else { return nil }
        var content = Notice.Content()
        let texts = texts.filter { !$0.value.isEmpty }
        func text(_ identifier: String) -> String {
            texts.first { $0.identifier == identifier }?.value ?? ""
        }
        content.title = text("title")
        content.subtitle = text("subtitle")
        content.body = text("body")
        if content.title.isEmpty, content.body.isEmpty {
            // Older versions do not name the texts, but keep their order.
            guard texts.allSatisfy({ $0.identifier.isEmpty }), (1...3).contains(texts.count) else { return nil }
            content.title = texts[0].value
            if texts.count == 3 { content.subtitle = texts[1].value }
            if texts.count > 1 { content.body = texts[texts.count - 1].value }
        }

        // The description is "App, Title, Subtitle, Body".
        let first = content.title.isEmpty ? content.body : content.title
        if let range = description.range(of: ", " + first) { content.app = String(description[..<range.lowerBound]) }
        content.bundleID = stacking.split(separator: ",").first { $0.hasPrefix("bundleIdentifier=") }
            .map { String($0.dropFirst("bundleIdentifier=".count)) }

        content.app = content.app.limited(to: 100)
        content.title = content.title.limited(to: 300)
        content.subtitle = content.subtitle.limited(to: 300)
        content.body = content.body.limited(to: 600)
        return content
    }
}

private extension String {
    /// Another app wrote this text, so it can be any length and hold line breaks.
    nonisolated func limited(to count: Int) -> String {
        prefix(count).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

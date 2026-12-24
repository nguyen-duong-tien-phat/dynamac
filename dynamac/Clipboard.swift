import CryptoKit
import ImageIO
import SwiftUI

/// One copied text or image.
nonisolated struct Clip: Identifiable, Sendable {
    /// The same content has the same id.
    let id: SHA256Digest
    let type: NSPasteboard.PasteboardType
    /// What goes back on the clipboard.
    let data: Data
    /// The first words of a text, or the size of an image.
    let label: String
    let thumbnail: CGImage?

    init?(text: String) {
        data = Data(text.utf8)
        // Cut first, so a long text is not split into words for one line.
        label = text.drop(while: \.isWhitespace).prefix(200).split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        guard data.count <= 1_000_000, !label.isEmpty else { return nil }
        id = SHA256.hash(data: data)
        type = .string
        thumbnail = nil
    }

    init?(image data: Data, type: NSPasteboard.PasteboardType) {
        guard data.count <= 20_000_000,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int,
              let height = info[kCGImagePropertyPixelHeight] as? Int,
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceShouldCacheImmediately: true,
                  kCGImageSourceThumbnailMaxPixelSize: 96,
              ] as CFDictionary) else { return nil }
        id = SHA256.hash(data: data)
        self.type = type
        self.data = data
        label = "Image, \(width) × \(height)"
        self.thumbnail = thumbnail
    }
}

/// The Module for what was copied. In memory only: nothing here may be saved or logged.
@Observable
final class Clipboard: Module {
    static let maxCount = 30
    static let maxBytes = 60_000_000
    private static let enabledKey = "keepClipboardHistory"

    private(set) var clips: [Clip] = []
    /// macOS would refuse, or ask about, every read.
    private(set) var isBlocked = false
    /// The Clip that was just put back on the clipboard.
    private(set) var copiedID: Clip.ID?

    var isEnabled: Bool {
        didSet {
            defaults.set(isEnabled, forKey: Self.enabledKey)
            apply()
        }
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let pasteboard: NSPasteboard.Name
    @ObservationIgnored private let interval: Duration
    @ObservationIgnored private var isStarted = false
    /// Nil while the history is off.
    @ObservationIgnored private var reader: ClipboardReader?
    @ObservationIgnored private var pollTask: Task<Void, Never>?

    init(defaults: UserDefaults = .standard, pasteboard: NSPasteboard.Name = .general,
         interval: Duration = .milliseconds(500)) {
        self.defaults = defaults
        self.pasteboard = pasteboard
        self.interval = interval
        isEnabled = defaults.object(forKey: Self.enabledKey) as? Bool ?? true
    }

    // Without this the implicit main-actor deinit crashes in the Swift runtime back-deployed to macOS 14.
    nonisolated deinit {}

    func start() {
        isStarted = true
        apply()
    }

    private func apply() {
        pollTask?.cancel()
        reader = nil
        clips = []
        isBlocked = false
        guard isStarted, isEnabled else { return }

        reader = ClipboardReader(pasteboard)
        // The clipboard sends no notification when it changes.
        pollTask = Task { [weak self, interval] in
            while (try? await Task.sleep(for: interval, tolerance: interval / 2)) != nil {
                guard let self else { return }
                await poll()
            }
        }
    }

    func poll() async {
        guard let reader else { return }
        let (clip, blocked) = await reader.poll()
        // It may have been turned off during the read.
        guard reader === self.reader else { return }
        if blocked != isBlocked { isBlocked = blocked }
        if let clip { add(clip) }
    }

    private func add(_ clip: Clip) {
        var kept = [clip] + clips.filter { $0.id != clip.id }.prefix(Self.maxCount - 1)
        while kept.reduce(0, { $0 + $1.data.count }) > Self.maxBytes { kept.removeLast() }
        clips = kept
    }

    func copy(_ clip: Clip) async {
        guard let reader, await reader.write(clip) else { return }
        copiedID = clip.id
        AccessibilityNotification.Announcement("Copied").post()
        try? await Task.sleep(for: .seconds(1.2))
        if copiedID == clip.id { copiedID = nil }
    }

    func remove(_ clip: Clip) {
        clips.removeAll { $0.id == clip.id }
    }

    func clear() {
        clips.removeAll()
    }

    // MARK: Module

    let title = "Clipboard"
    let symbol = "list.clipboard.fill"
    let cardHeight: CGFloat = 164

    var wantsPill: Bool { !clips.isEmpty }
    /// Never the content, because the Pill can stay on screen.
    var pillText: String { clips.count == 1 ? "1 copied item" : "\(clips.count) copied items" }

    var pill: AnyView {
        AnyView(HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(.accent)
            Text(pillText).frame(maxWidth: .infinity, alignment: .leading)
        })
    }

    var card: AnyView { AnyView(ClipboardCard(clipboard: self)) }
    var cardAccessory: AnyView {
        clips.isEmpty ? AnyView(EmptyView()) : AnyView(
            ClearAllButton(hint: "Removes everything from the clipboard history", action: clear))
    }
}

/// Does all pasteboard work off the main thread: a read waits for the app that copied, or for an alert from macOS.
private actor ClipboardReader {
    /// Marks set by password managers and other apps on what should not be kept. See nspasteboard.org.
    private static let skipped: Set<NSPasteboard.PasteboardType> = [
        .init("org.nspasteboard.ConcealedType"), .init("org.nspasteboard.TransientType"),
        .init("org.nspasteboard.AutoGeneratedType"), .init("com.agilebits.onepassword"),
        .fileURL, // Files are for the Shelf.
    ]

    private let pasteboard: NSPasteboard
    private var seen: Int

    /// What is on the pasteboard already is not read.
    init(_ name: NSPasteboard.Name) {
        pasteboard = NSPasteboard(name: name)
        seen = pasteboard.changeCount
    }

    /// The newly copied Clip, if any, and whether macOS stands in the way of reading.
    func poll() -> (Clip?, Bool) {
        let count = pasteboard.changeCount
        if #available(macOS 15.4, *), [.ask, .alwaysDeny].contains(pasteboard.accessBehavior) {
            seen = count
            return (nil, true)
        }
        guard count != seen else { return (nil, false) }
        let types = pasteboard.types ?? []
        // An app clears the pasteboard before it writes, so look again at the next poll.
        guard !types.isEmpty else { return (nil, false) }
        seen = count
        guard Self.skipped.isDisjoint(with: types) else { return (nil, false) }

        let clip = autoreleasepool { read(types) }
        // Another app may have written since, or marked its content only now.
        guard pasteboard.changeCount == count, Self.skipped.isDisjoint(with: pasteboard.types ?? []) else {
            return (nil, false)
        }
        return (clip, false)
    }

    private func read(_ types: [NSPasteboard.PasteboardType]) -> Clip? {
        // A browser adds the address of a copied image as text. Other apps add a picture of the copied text.
        if !types.contains(.URL) || pasteboard.availableType(from: [.png, .tiff]) == nil,
           let clip = pasteboard.string(forType: .string).flatMap(Clip.init(text:)) { return clip }
        guard let type = pasteboard.availableType(from: [.png, .tiff]),
              let data = pasteboard.data(forType: type) else { return nil }
        return Clip(image: data, type: type)
    }

    func write(_ clip: Clip) -> Bool {
        // The new count, so the next poll does not take this for a new copy.
        seen = pasteboard.clearContents()
        return pasteboard.setData(clip.data, forType: clip.type)
    }
}

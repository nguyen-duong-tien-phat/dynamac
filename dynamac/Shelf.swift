import SwiftUI

nonisolated struct ShelfItem: Identifiable, Equatable, Sendable {
    /// The original location. Dynamac never copies, moves or deletes the file.
    let url: URL
    var size: Int?
    var isMissing: Bool

    var id: URL { url }
    var name: String { url.lastPathComponent }

    init(url: URL) {
        self.url = url
        size = nil
        isMissing = false
        refresh()
    }

    /// Keeps the last known size when the file has gone missing.
    mutating func refresh() {
        isMissing = !FileManager.default.fileExists(atPath: url.path)
        // A new URL, because URL caches resource values.
        let values = try? URL(filePath: url.path).resourceValues(forKeys: [.fileSizeKey])
        size = values?.fileSize ?? size
    }
}

/// In memory only, so quitting clears it.
@Observable
final class Shelf: FileReceiver {
    private(set) var items: [ShelfItem] = []
    var isTargeted = false

    // Without this the implicit main-actor deinit crashes in the Swift runtime back-deployed to macOS 14.
    nonisolated deinit {}

    func add(_ urls: [URL]) {
        for url in urls.map(\.standardizedFileURL) where !items.contains(where: { $0.url == url }) {
            items.append(ShelfItem(url: url))
        }
    }

    func remove(_ item: ShelfItem) {
        items.removeAll { $0.id == item.id }
    }

    func clear() {
        items.removeAll()
    }

    /// Checks the files off the main thread, because a disconnected network volume can be slow to answer.
    func refresh() async {
        let current = items
        let checked = await Task.detached {
            current.map { item in
                var item = item
                item.refresh()
                return item
            }
        }.value
        let byID = Dictionary(uniqueKeysWithValues: checked.map { ($0.id, $0) })
        let updated = items.map { byID[$0.id] ?? $0 }
        if updated != items { items = updated }
    }

    // MARK: Module

    let title = "Shelf"
    let symbol = "tray.full.fill"
    let cardHeight: CGFloat = 164

    var wantsPill: Bool { !items.isEmpty }
    var pillText: String {
        items.isEmpty ? "Shelf is empty" : items.count == 1 ? items[0].name : "\(items.count) files on the Shelf"
    }

    var pill: AnyView {
        AnyView(HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(.accent)
            Text(pillText).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
        })
    }

    var card: AnyView { AnyView(ShelfCard(shelf: self)) }
    var cardAccessory: AnyView {
        items.isEmpty ? AnyView(EmptyView()) : AnyView(
            ClearAllButton(hint: "Removes every file from the Shelf. The files themselves are not deleted.",
                           action: clear))
    }
}

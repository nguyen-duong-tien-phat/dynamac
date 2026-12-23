import SwiftUI

struct ShelfCard: View {
    let shelf: Shelf

    var body: some View {
        Group {
            if shelf.isTargeted {
                dropZone("Release to add", color: .accent, fill: .accent.opacity(0.15))
            } else if shelf.items.isEmpty {
                dropZone("Drop files here", color: .white.opacity(0.7), fill: .clear)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(shelf.items) { item in
                            ShelfRow(item: item) { shelf.remove(item) }
                        }
                    }
                }
            }
        }
        .task {
            while !Task.isCancelled {
                await shelf.refresh()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func dropZone(_ text: String, color: Color, fill: Color) -> some View {
        VStack(spacing: 6) {
            Image(systemName: "square.and.arrow.up").font(.system(size: 22))
            Text(text).font(.system(size: 12, weight: shelf.isTargeted ? .semibold : .regular))
        }
        .foregroundStyle(color)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(fill, in: .rect(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(color.opacity(shelf.isTargeted ? 1 : 0.45), style: .init(lineWidth: 1.5, dash: [5, 4]))
        }
        .accessibilityElement(children: .combine)
    }
}

struct ShelfClearButton: View {
    let shelf: Shelf

    var body: some View {
        if !shelf.items.isEmpty {
            Button("Clear all", action: shelf.clear)
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.accent)
                .accessibilityHint("Removes every file from the Shelf. The files themselves are not deleted.")
        }
    }
}

/// The Finder icon of a file or app. Drawing one takes long enough to drop frames, so it happens off the main thread.
struct FileIcon: View {
    let path: String
    let size: CGFloat
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            if let image { Image(decorative: image, scale: 2).resizable() }
        }
        .frame(width: size, height: size)
        .task(id: path) { image = await Self.draw(path, pixels: Int(size * 2)) }
    }

    @concurrent private nonisolated static func draw(_ path: String, pixels: Int) async -> CGImage? {
        let icon = NSWorkspace.shared.icon(forFile: path)
        let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        guard let context else { return nil }
        var rect = CGRect(x: 0, y: 0, width: pixels, height: pixels)
        guard let image = icon.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
        return context.makeImage()
    }
}

private struct ShelfRow: View {
    let item: ShelfItem
    let remove: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                FileIcon(path: item.url.path, size: 24)
                Text(item.name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if item.isMissing {
                    Text("MISSING")
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 4)
                        .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(.white.opacity(0.5)) }
                }
                if let size = item.size {
                    Text(size.formatted(.byteCount(style: .file)))
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            .opacity(item.isMissing ? 0.4 : 1)
            .accessibilityElement(children: .combine)
            .overlay {
                if !item.isMissing { FileDragHandle(url: item.url).accessibilityHidden(true) }
            }
            .help(item.url.path)

            Button(action: remove) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(item.name)")
        }
        .font(.system(size: 12))
        .padding(.horizontal, 6)
        .frame(height: 36)
        .background(.white.opacity(isHovered ? 0.08 : 0), in: .rect(cornerRadius: 8))
        .onHover { isHovered = $0 }
    }
}

/// Starts the drag out in AppKit, because SwiftUI's onDrag cannot limit it to copying:
/// Finder would move the original on a plain drop.
private struct FileDragHandle: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> FileDragView { FileDragView() }
    func updateNSView(_ view: FileDragView, context: Context) { view.url = url }
}

final class FileDragView: NSView, NSDraggingSource {
    var url: URL?
    private var isDragging = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { isDragging = false }

    override func mouseDragged(with event: NSEvent) {
        guard !isDragging, let url else { return }
        isDragging = true
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        let point = convert(event.locationInWindow, from: nil)
        item.setDraggingFrame(NSRect(x: point.x - 16, y: point.y - 16, width: 32, height: 32),
                              contents: NSWorkspace.shared.icon(forFile: url.path))
        beginDraggingSession(with: [item], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession,
                         sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }

    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }
}

import SwiftUI

final class IslandPanel: NSPanel {
    /// True from a mouse down inside the Island until the button is released anywhere.
    private var pressedInside = false
    var isPressed: Bool { pressedInside && NSEvent.pressedMouseButtons & 1 != 0 }

    init(island: Island) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = "Dynamac Island"
        level = .statusBar
        // Transient: Mission Control hides it. A stationary one would cover the Spaces at the top.
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        // A menu bar app is never the active one.
        allowsToolTipsWhenApplicationIsInactive = true
        isReleasedWhenClosed = false
        animationBehavior = .none
        appearance = NSAppearance(named: .darkAqua)
        contentView = IslandContainerView(island: island)
    }

    // AppKit would otherwise push the panel down, below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown { pressedInside = true }
        super.sendEvent(event)
    }
}

/// Reports pointer movement and file drags to the Island.
private final class IslandContainerView: NSView {
    private let island: Island
    private let host: FirstMouseHostingView

    init(island: Island) {
        self.island = island
        host = FirstMouseHostingView(rootView: IslandView(island: island))
        super.init(frame: .zero)

        host.sizingOptions = []
        host.safeAreaRegions = []
        addSubview(host)

        registerForDraggedTypes([.fileURL])
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    // The window changes size at once while SwiftUI animates, so a host that followed the window would move the
    // Island. Its host keeps one size, pinned to the window's top centre, and the window only crops it.
    override func resizeSubviews(withOldSize oldSize: NSSize) {
        let size = island.maxSize
        host.frame = CGRect(x: bounds.midX - size.width / 2, y: bounds.maxY - size.height,
                            width: size.width, height: size.height)
    }

    override func mouseEntered(with event: NSEvent) { island.pointerMoved() }
    override func mouseMoved(with event: NSEvent) { island.pointerMoved() }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        let operation = operation(for: sender)
        if operation != [] { island.fileDragEntered() }
        return operation
    }

    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation { operation(for: sender) }
    override func draggingExited(_ sender: (any NSDraggingInfo)?) { island.fileDragExited() }
    override func draggingEnded(_ sender: any NSDraggingInfo) { island.fileDragExited() }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        let urls = fileURLs(in: sender)
        island.receive(urls)
        return !urls.isEmpty
    }

    private func operation(for sender: any NSDraggingInfo) -> NSDragOperation {
        guard island.takesFiles, sender.draggingPasteboard.availableType(from: [.fileURL]) != nil else { return [] }
        // Never offer .move: a source could then delete its original.
        return [.copy, .link, .generic].first { sender.draggingSourceOperationMask.contains($0) } ?? []
    }

    private func fileURLs(in sender: any NSDraggingInfo) -> [URL] {
        sender.draggingPasteboard.readObjects(
            forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }
}

/// The panel never becomes key, so every click is a "first" click.
private final class FirstMouseHostingView: NSHostingView<IslandView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

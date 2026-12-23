import SwiftUI

/// Owns the panel, the three states and the active Module.
@Observable
final class Island {
    static let animationDuration: TimeInterval = 0.35
    private static let restingKey = "restingState"

    let modules: [any Module]
    private(set) var selectedIndex = 0
    private(set) var machine: IslandMachine
    private(set) var geometry: IslandGeometry

    @ObservationIgnored private var panel: IslandPanel!
    @ObservationIgnored private var pollTimer: Timer?
    @ObservationIgnored private var shrinkTask: Task<Void, Never>?
    @ObservationIgnored private let pointer: () -> CGPoint
    @ObservationIgnored private let defaults: UserDefaults

    var state: IslandState { machine.state }
    var selected: any Module { modules[selectedIndex] }

    /// The Module in the Pill, which a click also opens: the first that wants it, or the first Module.
    var pillIndex: Int { modules.firstIndex { $0.wantsPill } ?? 0 }

    var cardHeight: CGFloat { IslandView.switcherHeight + selected.cardHeight }

    var restsAsPill: Bool {
        get { machine.resting == .pill }
        set {
            defaults.set(newValue ? "pill" : "dot", forKey: Self.restingKey)
            update { machine.setResting(newValue ? .pill : .dot) }
        }
    }

    init(modules: [any Module], defaults: UserDefaults = .standard,
         pointer: @escaping () -> CGPoint = { NSEvent.mouseLocation }) {
        self.modules = modules
        self.defaults = defaults
        self.pointer = pointer
        machine = IslandMachine(resting: defaults.string(forKey: Self.restingKey) == "pill" ? .pill : .dot)
        geometry = NSScreen.screens.first?.islandGeometry
            ?? IslandGeometry(screenFrame: .zero, notch: nil, menuBarHeight: 0)

        panel = IslandPanel(island: self)
        panel.setFrame(targetFrame, display: true)
        panel.orderFrontRegardless()

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.screenChanged() }
        }
    }

    // Without this the implicit main-actor deinit crashes in the Swift runtime back-deployed to macOS 14.
    nonisolated deinit {}

    var panelFrame: CGRect { panel.frame }
    private var targetFrame: CGRect { geometry.frame(for: state, cardHeight: cardHeight) }

    // MARK: Events

    func pointerMoved() {
        if pointerInside { update { machine.hover() } }
    }

    func openCard() {
        update {
            selectedIndex = pillIndex
            machine.open()
        }
    }

    func close() {
        update { machine.close() }
    }

    func select(_ index: Int) {
        update { selectedIndex = index }
    }

    func fileDragEntered() {
        guard let index = modules.firstIndex(where: { $0 is any FileReceiver }) else { return }
        fileReceiver?.isTargeted = true
        update {
            selectedIndex = index
            machine.open()
        }
    }

    func fileDragExited() {
        fileReceiver?.isTargeted = false
    }

    func receive(_ urls: [URL]) {
        fileReceiver?.add(urls)
    }

    private var fileReceiver: (any FileReceiver)? {
        modules.lazy.compactMap { $0 as? any FileReceiver }.first
    }

    private func screenChanged() {
        guard let screen = NSScreen.screens.first else { return }
        shrinkTask?.cancel()
        geometry = screen.islandGeometry
        machine.close()
        updatePolling()
        panel.setFrame(targetFrame, display: true)
        panel.orderFrontRegardless()
    }

    // MARK: Window

    private var pointerInside: Bool {
        // CGRect.contains leaves out the top edge, which is where the pointer stops on a notch screen.
        targetFrame.insetBy(dx: -1, dy: -1).contains(pointer())
    }

    /// The panel is only ever as big as the Island, so it cannot take clicks meant for other apps.
    /// It grows before the animation starts and shrinks after it ends.
    private func update(_ change: () -> Void) {
        let old = targetFrame
        let animation: Animation? = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? nil : .spring(duration: Self.animationDuration, bounce: 0)

        withAnimation(animation) {
            change()
        }
        updatePolling()
        guard targetFrame != old else { return }

        panel.setFrame(panel.frame.union(targetFrame), display: true)
        shrinkTask?.cancel()
        shrinkTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.animationDuration + 0.1))
            guard !Task.isCancelled, let self else { return }
            panel.setFrame(targetFrame, display: true)
            pointerMoved()
        }
    }

    // Mouse-exited events can be missed when a window resizes, so while open the pointer is polled instead.
    private func updatePolling() {
        if state == machine.resting {
            pollTimer?.invalidate()
            pollTimer = nil
        } else if pollTimer == nil {
            let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.poll() }
            }
            RunLoop.main.add(timer, forMode: .common)
            pollTimer = timer
        }
    }

    private func poll() {
        // VoiceOver opens the Card without moving the pointer; it closes with the escape gesture.
        let held = panel.isPressed || NSWorkspace.shared.isVoiceOverEnabled
        var next = machine
        next.tick(pointerInside: pointerInside, held: held, now: ProcessInfo.processInfo.systemUptime)
        guard next != machine else { return }
        update { machine = next }
    }
}

import SwiftUI

/// Owns the panel, its state, the active Module and the notification that shows.
@Observable
final class Island {
    static let animationDuration: TimeInterval = 0.35
    private static let restingKey = "restingState"
    private static let followsPointerKey = "followsPointer"
    private static let tabOrderKey = "tabOrder"

    /// Every Module, in the order the user chose.
    private(set) var allModules: [any Module]
    /// The ones that are turned on, never empty.
    private(set) var modules: [any Module]
    private(set) var selectedIndex = 0
    private(set) var machine: IslandMachine
    private(set) var geometry: IslandGeometry
    private(set) var notice: Notice?
    /// Kept after its time, so the row does not go empty while it leaves. `hasLevel` says whether it shows.
    private(set) var level: LevelChange?
    private(set) var hasLevel = false
    @ObservationIgnored private var levelTask: Task<Void, Never>?
    /// `notice` follows it. The Island does not redraw while the time runs.
    @ObservationIgnored private(set) var notices = NoticeQueue()
    @ObservationIgnored var onOpenNotice: (Notice) -> Void = { _ in }
    /// A click before this was meant for what the notification covered.
    @ObservationIgnored private var noticeTakesClicksAt: TimeInterval = 0

    @ObservationIgnored private var panel: IslandPanel!
    @ObservationIgnored private var pollTimer: Timer?
    @ObservationIgnored private var polledAt: TimeInterval = 0
    @ObservationIgnored private var shrinkTask: Task<Void, Never>?
    @ObservationIgnored private let pointer: () -> CGPoint
    /// The main display first.
    @ObservationIgnored private let screens: () -> [IslandGeometry]
    @ObservationIgnored private var pointerMonitors: [Any] = []
    @ObservationIgnored private let defaults: UserDefaults

    var state: IslandState { machine.state }
    var selected: any Module { modules[selectedIndex] }

    /// The Module in the Pill, which a click also opens: the first that wants it, or the first Module.
    var pillIndex: Int { modules.firstIndex { $0.wantsPill } ?? 0 }

    var cardHeight: CGFloat { cardHeight(of: selected) }

    /// Without the part beside the notch, which the tabs use as well.
    func cardHeight(of module: any Module) -> CGFloat {
        max(module.cardHeight, TabBar.height(tabs: modules.count) - geometry.topInset)
    }

    /// The size that no state goes beyond.
    var maxSize: CGSize {
        geometry.size(for: .card, cardHeight: modules.map(cardHeight(of:)).max() ?? 0, hasNotice: true, hasLevel: true)
    }

    var restsAsPill: Bool {
        get { machine.resting == .pill }
        set {
            defaults.set(newValue ? "pill" : "dot", forKey: Self.restingKey)
            update { machine.setResting(newValue ? .pill : .dot) }
        }
    }

    /// True to show on the display the pointer is on, false to stay on the main one.
    var followsPointer: Bool {
        didSet {
            defaults.set(followsPointer, forKey: Self.followsPointerKey)
            watchPointer()
            goToScreen()
        }
    }

    init(modules: [any Module], defaults: UserDefaults = .standard,
         screens: @escaping () -> [IslandGeometry] = { NSScreen.screens.map(\.islandGeometry) },
         pointer: @escaping () -> CGPoint = { NSEvent.mouseLocation }) {
        for module in modules {
            module.isEnabled = defaults.object(forKey: module.enabledKey) as? Bool ?? true
        }
        if !modules.contains(where: \.isEnabled) { modules[0].isEnabled = true }
        let order = defaults.stringArray(forKey: Self.tabOrderKey) ?? []
        // A Module that is new since the user chose goes last.
        let sorted = modules.map { (order.firstIndex(of: $0.title) ?? order.count, $0) }
            .sorted { $0.0 < $1.0 }.map(\.1)
        allModules = sorted
        self.modules = sorted.filter(\.isEnabled)
        self.defaults = defaults
        self.pointer = pointer
        self.screens = screens
        followsPointer = defaults.bool(forKey: Self.followsPointerKey)
        machine = IslandMachine(resting: defaults.string(forKey: Self.restingKey) == "pill" ? .pill : .dot)
        geometry = screens().first ?? IslandGeometry(screenFrame: .zero, notch: nil, menuBarHeight: 0)

        panel = IslandPanel(island: self)
        panel.setFrame(targetFrame, display: true)
        panel.orderFrontRegardless()

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.goToScreen() }
        }
        watchPointer()
        if followsPointer { goToScreen() }
    }

    // Without this the implicit main-actor deinit crashes in the Swift runtime back-deployed to macOS 14.
    nonisolated deinit {}

    var panelFrame: CGRect { panel.frame }
    private var targetFrame: CGRect {
        geometry.frame(for: state, cardHeight: cardHeight, hasNotice: notice != nil, hasLevel: hasLevel)
    }

    // MARK: Tabs

    /// The last tab that is left stays on.
    func setEnabled(_ module: any Module, _ isEnabled: Bool) {
        guard isEnabled || modules.count > 1 else { return }
        module.isEnabled = isEnabled
        defaults.set(isEnabled, forKey: module.enabledKey)
        arrange(allModules)
    }

    func moveTabs(from source: IndexSet, to destination: Int) {
        var moved = allModules
        moved.move(fromOffsets: source, toOffset: destination)
        defaults.set(moved.map(\.title), forKey: Self.tabOrderKey)
        arrange(moved)
    }

    private func arrange(_ all: [any Module]) {
        let current = selected
        update {
            allModules = all
            modules = all.filter(\.isEnabled)
            selectedIndex = modules.firstIndex { $0 === current } ?? 0
        }
    }

    // MARK: Events

    func pointerMoved() {
        // The Dot is not there to hover while a notice takes its place.
        guard notice == nil || state == .card else { return }
        if isPointerInside() { update { machine.hover() } }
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

    var takesFiles: Bool { fileReceiver != nil }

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

    // MARK: Displays

    private func watchPointer() {
        pointerMonitors.forEach(NSEvent.removeMonitor)
        pointerMonitors = []
        guard followsPointer else { return }
        let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        // The first sees events of other apps, the second those of Dynamac itself.
        pointerMonitors = [
            NSEvent.addGlobalMonitorForEvents(matching: events) { [weak self] _ in self?.followPointer() },
            NSEvent.addLocalMonitorForEvents(matching: events) { [weak self] in
                self?.followPointer()
                return $0
            },
        ].compactMap { $0 }
    }

    /// Runs for every movement of the pointer, so it first rules out the usual case. An open Card stays until it closes.
    func followPointer() {
        guard followsPointer, state != .card, !NSMouseInRect(pointer(), geometry.screenFrame, false) else { return }
        goToScreen()
    }

    private func goToScreen() {
        let screens = screens()
        let withPointer = followsPointer ? screens.first { NSMouseInRect(pointer(), $0.screenFrame, false) } : nil
        guard let screen = withPointer ?? screens.first else { return }
        shrinkTask?.cancel()
        leftBehind = nil
        geometry = screen
        machine.close()
        updatePolling()
        panel.setFrame(targetFrame, display: true)
        panel.orderFrontRegardless()
    }

    // MARK: Volume and brightness

    /// Shows until a moment after the last key.
    func show(_ level: LevelChange) {
        self.level = level
        if !hasLevel { update { hasLevel = true } }
        levelTask?.cancel()
        levelTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, let self else { return }
            update { self.hasLevel = false }
        }
    }

    // MARK: Notifications

    /// Takes the place of the Dot or Pill, or goes below the Card, which stays as it is.
    func show(_ notice: Notice) {
        update { notices.add(notice) }
    }

    func removeAllNotices() {
        update { notices = NoticeQueue() }
    }

    func openNotice() {
        guard let notice, now >= noticeTakesClicksAt else { return }
        dismissNotice()
        onOpenNotice(notice)
    }

    func dismissNotice() {
        guard now >= noticeTakesClicksAt else { return }
        update { notices.next() }
    }

    private func noticeStarted() {
        guard let notice else { return }
        noticeTakesClicksAt = isPointerOverNotice ? now + 0.5 : now
        guard NSWorkspace.shared.isVoiceOverEnabled else { return }
        NSAccessibility.post(element: panel!, notification: .announcementRequested, userInfo: [
            .announcement: notice.content.spoken, .priority: NSAccessibilityPriorityLevel.medium.rawValue,
        ])
    }

    private var isPointerOverNotice: Bool {
        guard notice != nil else { return false }
        var frame = targetFrame
        if state == .card { frame.size.height = NoticeView.height }
        return frame.insetBy(dx: -1, dy: -1).contains(pointer())
    }

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    // MARK: Window

    /// Where the pointer was left when the notice under it went away. The Card would close from under the user.
    @ObservationIgnored private var leftBehind: CGRect?

    private func isPointerInside() -> Bool {
        let pointer = pointer()
        // CGRect.contains leaves out the top edge, which is where the pointer stops on a notch screen.
        if targetFrame.insetBy(dx: -1, dy: -1).contains(pointer) {
            leftBehind = nil
            return true
        }
        if state == .card, leftBehind?.contains(pointer) == true { return true }
        leftBehind = nil
        return false
    }

    /// The panel is only ever as big as the Island, so it cannot take clicks meant for other apps.
    /// It grows before the animation starts and shrinks after it ends.
    private func update(_ change: () -> Void) {
        let old = targetFrame, oldNotice = notice
        let animation: Animation? = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? nil : .spring(duration: Self.animationDuration, bounce: 0)

        withAnimation(animation) {
            change()
            if notice != notices.current { notice = notices.current }
        }
        updatePolling()
        if notice?.id != oldNotice?.id { noticeStarted() }
        if state == .card, oldNotice != nil, notice == nil { leftBehind = old }
        guard targetFrame != old else { return }

        panel.setFrame(panel.frame.union(targetFrame), display: true)
        shrinkTask?.cancel()
        shrinkTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.animationDuration + 0.1))
            guard !Task.isCancelled, let self else { return }
            panel.setFrame(targetFrame, display: true)
            followPointer()
            pointerMoved()
        }
    }

    // Mouse-exited events can be missed when a window resizes, so while open the pointer is polled instead.
    private func updatePolling() {
        if state == machine.resting, notice == nil {
            pollTimer?.invalidate()
            pollTimer = nil
        } else if pollTimer == nil {
            let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.poll() }
            }
            RunLoop.main.add(timer, forMode: .common)
            pollTimer = timer
            polledAt = now
        }
    }

    private func poll() {
        // VoiceOver opens the Card without moving the pointer; it closes with the escape gesture.
        let held = panel.isPressed || NSWorkspace.shared.isVoiceOverEnabled
        var next = machine
        next.tick(pointerInside: isPointerInside(), held: held, now: now)
        notices.tick(now - polledAt, isHovered: isPointerOverNotice)
        polledAt = now
        guard next != machine || notices.current != notice else { return }
        update { machine = next }
    }
}

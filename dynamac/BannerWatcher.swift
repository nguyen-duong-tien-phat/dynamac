import AppKit
import ApplicationServices

/// Where notifications come from. BannerWatcher is the real one.
protocol BannerSource: AnyObject {
    /// An arrival with the same id again only adds what was missing.
    func start(_ onArrival: @escaping (Notice) -> Void)
    /// Gives macOS its banners back before it returns.
    func stop()
    /// Does what a click on the banner does. `failed` runs when it is no longer there.
    func open(_ id: Notice.ID, failed: @escaping () -> Void)
}

/// Reads macOS's notification banners through Accessibility and moves them off the screen.
///
/// A new window is moved before it is read, because reading can take longer than a frame. What turns out not to be a
/// readable banner goes straight back, and a banner is only reported while it is really off the screen. So every
/// notification shows in exactly one place. All Accessibility calls run on one thread of their own.
nonisolated final class BannerWatcher: BannerSource, @unchecked Sendable {
    private static let bundleID = "com.apple.notificationcenterui"
    /// How far down a hidden window goes. Added to its own position, so that can be told from the position alone.
    private static let hiddenOffset: CGFloat = 10_000
    private static let maxElements = 200

    /// Tells a notification that was already reported, without keeping its text.
    private struct ReportKey: Hashable {
        let name: String
        let text: Int

        init(name: String, content: Notice.Content) {
            self.name = name
            text = [content.title, content.subtitle, content.body].hashValue
        }
    }

    // Everything below is only used on the thread.
    private var onArrival: ((Notice) -> Void)?
    private var app: AXUIElement?
    private var observer: AXObserver?
    private var exit: (any DispatchSourceProcess)?
    private var known: [AXUIElement: Notice] = [:]
    /// macOS's name for the notification in each element, which differs even when the text does not.
    private var names: [AXUIElement: String] = [:]
    private var reported: [ReportKey: Notice.ID] = [:]
    private var lastID = 0
    private var scanNumber = 0
    /// Off the screen, but nothing in it was recognised yet.
    private var isNewWindow = false
    private var failures = 0

    // MARK: Thread

    private static let runLoop = startThread()

    private static func startThread() -> CFRunLoop {
        nonisolated(unsafe) var runLoop: CFRunLoop!
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread {
            runLoop = CFRunLoopGetCurrent()
            RunLoop.current.add(NSMachPort(), forMode: .default) // Keeps the loop alive while it has nothing to do.
            ready.signal()
            while true { CFRunLoopRun() }
        }
        thread.name = "Dynamac notifications"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
        return runLoop
    }

    private func onThread(after delay: TimeInterval = 0, _ block: @escaping () -> Void) {
        guard delay == 0 else {
            DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + delay) { self.onThread(block) }
            return
        }
        CFRunLoopPerformBlock(Self.runLoop, CFRunLoopMode.defaultMode.rawValue, block)
        CFRunLoopWakeUp(Self.runLoop)
    }

    // MARK: BannerSource

    @MainActor func start(_ onArrival: @escaping (Notice) -> Void) {
        nonisolated(unsafe) let onArrival = onArrival
        onThread {
            self.onArrival = { notice in DispatchQueue.main.async { onArrival(notice) } }
            // For every element, so a Notification Center that hangs cannot hold this thread for long.
            AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.25)
            self.attach()
        }
    }

    @MainActor func stop() {
        let done = DispatchSemaphore(value: 0)
        onThread {
            self.showWindows()
            self.detach()
            self.onArrival = nil
            done.signal()
        }
        _ = done.wait(timeout: .now() + 1)
    }

    @MainActor func open(_ id: Notice.ID, failed: @escaping () -> Void) {
        nonisolated(unsafe) let failed = failed
        onThread {
            let element = self.known.first { $0.value.id == id }?.key
            let result = element.map { AXUIElementPerformAction($0, kAXPressAction as CFString) }
            // Without an answer in time the press still happens.
            if result != .success, result != .cannotComplete { DispatchQueue.main.async { failed() } }
        }
    }

    // MARK: Notification Center's process

    private func attach() {
        guard onArrival != nil, observer == nil else { return }
        guard let process = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).first,
              observe(process.processIdentifier) else {
            detach()
            // It starts again by itself, and may not answer at once.
            failures += 1
            onThread(after: min(60, pow(2, Double(failures - 1)))) { self.attach() }
            return
        }
        failures = 0
        let exit = DispatchSource.makeProcessSource(identifier: process.processIdentifier, eventMask: .exit)
        exit.setEventHandler { [weak self] in
            self?.onThread {
                self?.detach()
                self?.attach()
            }
        }
        exit.resume()
        self.exit = exit
        scan()
    }

    private func observe(_ pid: pid_t) -> Bool {
        let app = AXUIElementCreateApplication(pid)
        self.app = app
        let callback: AXObserverCallback = { _, _, name, context in
            Unmanaged<BannerWatcher>.fromOpaque(context!).takeUnretainedValue().changed(name as String)
        }
        guard AXObserverCreate(pid, callback, &observer) == .success, let observer else { return false }
        let context = Unmanaged.passUnretained(self).toOpaque()
        for name in [kAXCreatedNotification, kAXLayoutChangedNotification, kAXWindowMovedNotification] {
            AXObserverAddNotification(observer, app, name as CFString, context)
        }
        guard AXObserverAddNotification(observer, app, kAXWindowCreatedNotification as CFString, context) == .success
        else { return false }
        CFRunLoopAddSource(Self.runLoop, AXObserverGetRunLoopSource(observer), .defaultMode)
        return true
    }

    private func detach() {
        if let observer { CFRunLoopRemoveSource(Self.runLoop, AXObserverGetRunLoopSource(observer), .defaultMode) }
        observer = nil
        app = nil
        exit?.cancel()
        exit = nil
        scanNumber += 1
        known = [:]
        names = [:]
    }

    // MARK: Banners

    private func changed(_ name: String) {
        if name == kAXCreatedNotification {
            isNewWindow = true
            for window in windows() { _ = hide(window) }
        }
        scan()
    }

    /// `attempt` counts the tries after one event, because a new window can be empty for a moment.
    private func scan(attempt: Int = 0) {
        scanNumber += 1
        let number = scanNumber
        var present: Set<AXUIElement> = []
        var isEmpty = true
        for window in windows() {
            var elements: [AXUIElement] = []
            let node = read(window, into: &elements)
            switch node?.window {
            case .banners(let banners):
                isEmpty = false
                isNewWindow = false
                present.formUnion(banners.map { elements[$0.node.index] })
                guard hide(window) else { continue }
                for banner in banners {
                    report(banner.content, named: banner.node.identifier, from: elements[banner.node.index])
                }
            case .empty:
                break
            case .other, nil:
                isEmpty = false
                isNewWindow = false
                show(window)
            }
        }
        known = known.filter { present.contains($0.key) }
        names = names.filter { present.contains($0.key) }
        let delays = [0.02, 0.05, 0.1, 0.3]
        guard isEmpty else { return }
        guard attempt < delays.count else {
            if isNewWindow { showWindows() }
            isNewWindow = false
            return
        }
        onThread(after: delays[attempt]) {
            if number == self.scanNumber { self.scan(attempt: attempt + 1) }
        }
    }

    private func report(_ content: Notice.Content, named name: String, from element: AXUIElement) {
        let old = known[element], isSame = names[element] == name
        guard !isSame || old?.content != content else { return }
        // In a burst, macOS puts the next notification in the place of the last one.
        let isUpdate = isSame && old.map { content.completes($0.content) } ?? false
        // Opening and closing Notification Center shows a banner that is still there once more, as a new element.
        let again = isUpdate ? nil : reported[ReportKey(name: name, content: content)]
        if !isUpdate, again == nil { lastID += 1 }
        let notice = Notice(id: isUpdate ? old!.id : again ?? lastID, content: content)
        known[element] = notice
        names[element] = name
        if reported.count >= Self.maxElements { reported = [:] }
        reported[ReportKey(name: name, content: content)] = notice.id
        if again == nil { onArrival?(notice) }
    }

    // MARK: Accessibility

    private func windows() -> [AXUIElement] {
        guard let app else { return [] }
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value)
        return value as? [AXUIElement] ?? []
    }

    private static let attributes = [
        kAXRoleAttribute, kAXSubroleAttribute, kAXIdentifierAttribute, kAXValueAttribute, kAXDescriptionAttribute,
        "AXStackingIdentifier", kAXChildrenAttribute,
    ] as CFArray

    /// Nil when it cannot be read, or is bigger than any set of banners.
    private func read(_ element: AXUIElement, into elements: inout [AXUIElement]) -> BannerNode? {
        var values: CFArray?
        guard elements.count < Self.maxElements,
              AXUIElementCopyMultipleAttributeValues(element, Self.attributes, [], &values) == .success,
              let values = values as? [Any], values.count == 7 else { return nil }
        func text(_ index: Int) -> String { values[index] as? String ?? "" }
        var node = BannerNode(role: text(0), subrole: text(1), identifier: text(2), value: text(3),
                              description: text(4), stacking: text(5), index: elements.count)
        elements.append(element)
        // It sends many events while it opens, and its list can be long.
        guard !node.isCenter else { return nil }
        for child in values[6] as? [AXUIElement] ?? [] {
            guard let child = read(child, into: &elements) else { return nil }
            node.children.append(child)
        }
        return node
    }

    private func position(of window: AXUIElement) -> CGPoint? {
        var value: CFTypeRef?
        var point = CGPoint.zero
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID(),
              AXValueGetValue(value as! AXValue, .cgPoint, &point) else { return nil }
        return point
    }

    private func move(_ window: AXUIElement, to point: CGPoint) {
        var point = point
        guard let value = AXValueCreate(.cgPoint, &point) else { return }
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
    }

    private static func isHidden(_ position: CGPoint) -> Bool { position.y > hiddenOffset / 2 }

    /// Returns true when the window is off the screen.
    private func hide(_ window: AXUIElement) -> Bool {
        guard let old = position(of: window) else { return false }
        if Self.isHidden(old) { return true }
        move(window, to: CGPoint(x: old.x, y: old.y + Self.hiddenOffset))
        guard let new = position(of: window), Self.isHidden(new) else {
            move(window, to: old)
            return false
        }
        return true
    }

    private func showWindows() {
        for window in windows() { show(window) }
    }

    private func show(_ window: AXUIElement) {
        guard let position = position(of: window), Self.isHidden(position) else { return }
        move(window, to: CGPoint(x: position.x, y: position.y - Self.hiddenOffset))
    }
}

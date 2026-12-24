import SwiftUI

/// Whether notifications show in the Island: the setting, the permission it needs, and the source behind it.
@Observable
final class Notices {
    private static let enabledKey = "showNotifications"
    private static let askedKey = "askedForAccessibility"

    /// What the user allowed in System Settings, under Accessibility.
    private(set) var isAllowed = false

    var isEnabled: Bool {
        didSet {
            defaults.set(isEnabled, forKey: Self.enabledKey)
            apply()
        }
    }

    @ObservationIgnored var onArrival: (Notice) -> Void = { _ in }
    /// Also runs with the notifications turned off.
    @ObservationIgnored var onPermission: (Bool) -> Void = { _ in }
    /// Nothing may show in the Island any more: macOS shows it all.
    @ObservationIgnored var onStop: () -> Void = {}

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let source: any BannerSource
    @ObservationIgnored private let permission: (_ ask: Bool) -> Bool
    @ObservationIgnored private var isStarted = false
    @ObservationIgnored private var isRunning = false

    init(defaults: UserDefaults = .standard, source: any BannerSource = BannerWatcher(),
         permission: @escaping (_ ask: Bool) -> Bool = Notices.accessibilityPermission) {
        self.defaults = defaults
        self.source = source
        self.permission = permission
        isEnabled = defaults.object(forKey: Self.enabledKey) as? Bool ?? true
    }

    // Without this the implicit main-actor deinit crashes in the Swift runtime back-deployed to macOS 14.
    nonisolated deinit {}

    nonisolated static func accessibilityPermission(ask: Bool) -> Bool {
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: ask] as CFDictionary)
    }

    nonisolated static func openSystemSettings() {
        NSWorkspace.shared.open(
            URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    func start() {
        isStarted = true
        // Sent when any app is allowed or refused, a moment before the answer for this app changes.
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                for delay in [0.2, 1] {
                    try? await Task.sleep(for: .seconds(delay))
                    self?.apply()
                }
            }
        }
        apply()
    }

    func stop() {
        isStarted = false
        apply()
    }

    /// Reads the permission again and starts or stops to match.
    func apply() {
        guard isStarted || isRunning else { return }
        let ask = isStarted && isEnabled && !defaults.bool(forKey: Self.askedKey)
        if ask { defaults.set(true, forKey: Self.askedKey) }
        let allowed = permission(ask)
        if allowed != isAllowed { isAllowed = allowed }
        onPermission(allowed)

        let shouldRun = isStarted && isEnabled && allowed
        guard shouldRun != isRunning else { return }
        isRunning = shouldRun
        if shouldRun {
            source.start { [weak self] notice in
                if let self, isRunning { onArrival(notice) }
            }
        } else {
            source.stop()
            onStop()
        }
    }

    /// Needs no permission, and macOS does not hear of it. A second one before the first has gone changes nothing.
    func showSample() {
        guard isEnabled else { return }
        onArrival(.sample)
    }

    func open(_ notice: Notice) {
        guard notice.id != Notice.sample.id else { return } // There is no banner behind it.
        source.open(notice.id) {
            // The banner has already left, so its app is the closest there is.
            guard let url = notice.content.appURL else { return }
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }
}

extension Notice.Content {
    nonisolated var appURL: URL? {
        if let url = bundleID.flatMap(NSWorkspace.shared.urlForApplication(withBundleIdentifier:)) { return url }
        // On macOS 26 a banner only says the name.
        guard !app.isEmpty, !app.contains("/") else { return nil }
        return NSWorkspace.shared.runningApplications.first { $0.localizedName == app }?.bundleURL
            ?? ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities"]
            .map { URL(filePath: "\($0)/\(app).app") }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// "App · Title", or the one of them there is.
    var heading: String {
        let app = app.isEmpty ? bundleID.map(appName) ?? "" : app
        return [app, title].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var spoken: String { [heading, subtitle, body].filter { !$0.isEmpty }.joined(separator: ", ") }
}

struct NoticeView: View {
    static let height: CGFloat = 62

    let content: Notice.Content
    let open: () -> Void
    let dismiss: () -> Void
    @State private var app: URL?
    @State private var hasNoApp = false

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    if let app {
                        FileIcon(path: app.path, size: 32)
                    } else if hasNoApp {
                        Image(systemName: "bell.fill").font(.system(size: 16)).foregroundStyle(.accent)
                    }
                }
                .frame(width: 32, height: 32)
                .task {
                    // Finding an app takes long enough to drop a frame.
                    app = await Task.detached { [content] in content.appURL }.value
                    hasNoApp = app == nil
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(content.heading).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    if !content.subtitle.isEmpty {
                        Text(content.subtitle).font(.system(size: 11, weight: .medium)).lineLimit(1)
                    }
                    if !content.body.isEmpty {
                        Text(content.body)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondaryText)
                            .lineLimit(content.subtitle.isEmpty ? 2 : 1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: .infinity)
            .asButton(content.spoken, action: open)
            .accessibilityHint("Opens the notification")

            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondaryText)
                .frame(width: 18, height: 18)
                .asButton("Dismiss", action: dismiss)
        }
        .padding(.leading, 12)
        .padding(.trailing, 10)
        .frame(height: Self.height)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, dismiss)
    }
}

private extension View {
    /// A Button takes twice as long to appear, which dropped frames when a notice came under an open Card.
    func asButton(_ label: String, action: @escaping () -> Void) -> some View {
        contentShape(Rectangle())
            .onTapGesture(perform: action)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, action)
    }
}

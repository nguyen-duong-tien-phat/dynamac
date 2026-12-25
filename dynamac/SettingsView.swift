import ServiceManagement
import SwiftUI

final class SettingsWindow: NSWindow {
    private let notices: Notices

    init(island: Island, notices: Notices, levels: Levels, updater: Updater) {
        self.notices = notices
        super.init(contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                   backing: .buffered, defer: false)
        title = "Dynamac Settings"
        titlebarAppearsTransparent = true
        isOpaque = false
        backgroundColor = .clear
        isReleasedWhenClosed = false
        appearance = NSAppearance(named: .darkAqua)
        // Follow the user to the Space they opened Settings from.
        collectionBehavior = .moveToActiveSpace
        let host = NSHostingView(rootView: SettingsView(island: island, notices: notices, levels: levels,
                                                         updater: updater))
        // The view draws under the title bar itself.
        host.safeAreaRegions = []
        contentView = host
        setContentSize(NSSize(width: 480, height: 490))
        center()
    }

    /// An agent app is never active by itself, so ordering front alone would leave the window behind others.
    func show() {
        notices.apply()
        NSApp.activate(ignoringOtherApps: true)
        makeKeyAndOrderFront(nil)
        orderFrontRegardless()
    }

    override func close() {
        Self.closeColorPanel()
        super.close()
    }

    /// Without Settings it would change nothing.
    static func closeColorPanel() {
        if NSColorPanel.sharedColorPanelExists { NSColorPanel.shared.close() }
    }
}

private struct SettingsView: View {
    private enum Tab: String, CaseIterable {
        case general = "General", tabs = "Tabs", notifications = "Notifications", feedback = "Feedback"
    }

    let island: Island
    @Bindable var notices: Notices
    @Bindable var levels: Levels
    @Bindable var updater: Updater
    @State private var tab = Tab.general
    /// Kept here, so that a look at another tab does not lose the text.
    @State private var feedback = Feedback()

    private static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 2) {
                ForEach(Tab.allCases, id: \.self, content: tabButton)
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 10)
            .frame(width: 120)

            Divider()

            VStack(spacing: 0) {
                switch tab {
                case .general:
                    SettingsRow("Resting state") {
                        SegmentedSwitcher(titles: ["Dot", "Pill"], selection: island.restsAsPill ? 1 : 0) {
                            island.restsAsPill = $0 == 1
                        }
                    }
                    SettingsRow("Show on") {
                        SegmentedSwitcher(titles: ["Main display", "Active display"],
                                          selection: island.followsPointer ? 1 : 0) {
                            island.followsPointer = $0 == 1
                        }
                    }
                    if island.followsPointer {
                        note("Dynamac moves to the display your pointer is on.").padding(.bottom, 8)
                    }
                    SettingsRow("Theme colour") { TintPicker() }
                    SettingsRow("Show volume and brightness") {
                        Toggle("Show volume and brightness", isOn: $levels.isEnabled)
                    }
                    if levels.isEnabled, !notices.isAllowed { accessibilityNote }
                    LaunchAtLoginRow()
                    SettingsRow("Update automatically") {
                        Toggle("Update automatically", isOn: $updater.isAutomatic)
                    }
                    SettingsRow("Version \(Self.version)") { updateStatus }
                    if updater.isAutomatic {
                        note("Dynamac asks GitHub for a new version once a day and installs it when you quit.")
                    }
                case .tabs:
                    TabList(island: island)
                    note("Drag to change the order. The first tab also shows in the Pill, but an empty Shelf or "
                        + "Clipboard lets the next one through.")
                    note("Turning a tab off stops it. The Shelf and the clipboard history are emptied.")
                case .notifications:
                    SettingsRow("Show notifications in the Island") {
                        Toggle("Show notifications in the Island", isOn: $notices.isEnabled)
                    }
                    note("The Island takes the place of macOS banners. They still go to Notification Center.")
                    if notices.isEnabled, !notices.isAllowed { accessibilityNote }
                    Button("Show a test notification", action: notices.showSample)
                        .buttonStyle(CapsuleButtonStyle())
                        .disabled(!notices.isEnabled)
                        .opacity(notices.isEnabled ? 1 : 0.35)
                        .accessibilityHint("Shows a sample in the Island")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 12)
                case .feedback:
                    SettingsRow("About") {
                        SegmentedSwitcher(titles: ["A bug", "An idea"], selection: feedback.isIdea ? 1 : 0) {
                            feedback.isIdea = $0 == 1
                        }
                    }
                    TextEditor(text: $feedback.text)
                        .scrollContentBackground(.hidden)
                        .scrollIndicators(.never)
                        .padding(8)
                        .background(.white.opacity(0.08), in: .rect(cornerRadius: 8))
                        .overlay(alignment: .topLeading) {
                            if feedback.text.isEmpty {
                                Text(feedback.isIdea ? "What would you like Dynamac to do?" : "What happened, and what did you expect?")
                                    .foregroundStyle(.white.opacity(0.5))
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 8)
                                    .allowsHitTesting(false)
                                    .accessibilityHidden(true)
                            }
                        }
                        .accessibilityLabel("Your feedback")
                        .frame(height: 130)
                        .padding(.vertical, 12)
                        .onChange(of: feedback.text) { _, text in
                            if text.count > Feedback.maxLength { feedback.text = String(text.prefix(Feedback.maxLength)) }
                        }
                    Button("Open in Gmail") { NSWorkspace.shared.open(feedback.url) }
                        .buttonStyle(CapsuleButtonStyle(isProminent: true))
                        .disabled(feedback.isEmpty)
                        .opacity(feedback.isEmpty ? 0.35 : 1)
                        .accessibilityHint("Opens the finished email in your browser")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    note("Your browser opens with the email filled in, so you only press Send. Your Dynamac and macOS "
                        + "versions are added at the end.")
                    note("No Gmail? Write to \(Feedback.address)").textSelection(.enabled)
                }
                Spacer()
            }
            .toggleStyle(.switch)
            .labelsHidden()
            .tint(.theme)
            .padding(16)
        }
        .overlay(alignment: .top) { Divider() }
        .padding(.top, 36)
        .frame(width: 480, height: 490)
        .background {
            ZStack {
                BackdropBlur()
                LinearGradient(colors: [Color(red: 14 / 255, green: 10 / 255, blue: 28 / 255).opacity(0.97),
                                        Color(red: 14 / 255, green: 10 / 255, blue: 28 / 255).opacity(0.82)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .font(.system(size: 13))
        .foregroundStyle(.white)
    }

    @ViewBuilder private var updateStatus: some View {
        switch updater.state {
        case .checking: Text("Checking…").foregroundStyle(.secondaryText)
        case .downloading(let version): Text("Downloading \(version)…").foregroundStyle(.secondaryText)
        case .ready(let version): link("Restart to update to \(version)", action: updater.restart)
        case .manual(let version): link("Get version \(version)") { NSWorkspace.shared.open(Updater.releases) }
        case .idle: link("Check for updates", action: check)
        case .upToDate: link("Up to date. Check again", action: check)
        case .failed: link("Could not update. Try again", action: check)
        }
    }

    private func check() { Task { await updater.check() } }

    private func link(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.system(size: 12))
            .foregroundStyle(.theme)
    }

    @ViewBuilder private var accessibilityNote: some View {
        note("Not working yet: macOS shows them until you allow Dynamac under Accessibility.")
        Button("Open Accessibility Settings", action: Notices.openSystemSettings)
            .buttonStyle(.plain)
            .font(.system(size: 12))
            .foregroundStyle(.theme)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(.white.opacity(0.6))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
    }

    private func tabButton(_ item: Tab) -> some View {
        Button { tab = item } label: {
            Text(item.rawValue)
                .font(.system(size: 12, weight: item == tab ? .semibold : .regular))
                .foregroundStyle(item == tab ? .onAccent : .white.opacity(0.7))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(item == tab ? AnyShapeStyle(.theme) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(item == tab ? .isSelected : [])
    }
}

/// All tabs, to turn on or off and to drag into another order.
private struct TabList: View {
    private static let rowHeight: CGFloat = 40
    let island: Island

    var body: some View {
        List {
            ForEach(island.allModules, id: \.tabID, content: row)
                .onMove(perform: island.moveTabs)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDisabled(true)
        .environment(\.defaultMinListRowHeight, Self.rowHeight)
        .frame(height: CGFloat(island.allModules.count) * Self.rowHeight)
        .padding(.horizontal, -8) // The List's own margin.
    }

    private func row(_ module: any Module) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal").foregroundStyle(.white.opacity(0.35)).accessibilityHidden(true)
            Image(systemName: module.symbol).frame(width: 20).accessibilityHidden(true)
            Text(module.title).accessibilityHidden(true)
            Spacer()
            Toggle(module.title, isOn: Binding { module.isEnabled } set: { island.setEnabled(module, $0) })
                .disabled(module.isEnabled && island.modules.count == 1)
                .accessibilityActions {
                    if let index = island.allModules.firstIndex(where: { $0 === module }) {
                        if index > 0 {
                            Button("Move up") { island.moveTabs(from: [index], to: index - 1) }
                        }
                        if index < island.allModules.count - 1 {
                            Button("Move down") { island.moveTabs(from: [index], to: index + 2) }
                        }
                    }
                }
        }
        .frame(height: Self.rowHeight)
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .overlay(alignment: .bottom) { Divider() }
    }
}

private struct SettingsRow<Control: View>: View {
    let title: String
    let control: Control

    init(_ title: String, @ViewBuilder control: () -> Control) {
        self.title = title
        self.control = control()
    }

    var body: some View {
        HStack {
            Text(title).accessibilityHidden(true)
            Spacer()
            control
        }
        .frame(height: 40)
        .overlay(alignment: .bottom) { Divider() }
    }
}

private struct LaunchAtLoginRow: View {
    // The system owns this setting and the user can change it there, so it is read back, never stored.
    @State private var status = SMAppService.mainApp.status
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsRow("Launch at login") {
                Toggle("Launch at login", isOn: Binding {
                    status == .enabled || status == .requiresApproval
                } set: { set($0) })
            }
            if status == .requiresApproval {
                Text("Waiting for your approval in System Settings.").foregroundStyle(.white.opacity(0.6))
                Button("Open Login Items", action: SMAppService.openSystemSettingsLoginItems)
                    .buttonStyle(.plain)
                    .foregroundStyle(.theme)
            }
            if let error {
                Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.system(size: 12))
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            status = SMAppService.mainApp.status
        }
    }

    private func set(_ enabled: Bool) {
        error = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            self.error = "Could not change this: \(error.localizedDescription)"
        }
        status = SMAppService.mainApp.status
    }
}

/// The presets, and one more for any colour, which opens the colour panel of macOS.
private struct TintPicker: View {
    var body: some View {
        let current = Theme.shared.tint
        HStack(spacing: 6) {
            ForEach(Theme.Tint.presets, id: \.name) { name, tint in
                swatch(name, isSelected: tint == current) {
                    Circle().fill(tint.color)
                } select: {
                    Theme.shared.tint = tint
                }
            }
            swatch("Custom colour", isSelected: current.preset == nil) {
                Circle().fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
                    .overlay { if current.preset == nil { Circle().fill(current.color).padding(3) } }
            } select: {
                let panel = NSColorPanel.shared
                panel.showsAlpha = false
                panel.color = NSColor(current.color)
                panel.makeKeyAndOrderFront(nil)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Theme colour")
        .onReceive(NotificationCenter.default.publisher(for: NSColorPanel.colorDidChangeNotification)) { _ in
            // Opening the panel sets its colour too.
            guard NSColorPanel.shared.isVisible, let tint = Theme.Tint(NSColorPanel.shared.color) else { return }
            Theme.shared.tint = tint
        }
        .onDisappear { SettingsWindow.closeColorPanel() }
    }

    private func swatch(_ name: String, isSelected: Bool, @ViewBuilder fill: () -> some View,
                        select: @escaping () -> Void) -> some View {
        Button(action: select) {
            fill()
                .frame(width: 16, height: 16)
                .padding(3)
                .overlay { Circle().strokeBorder(.white, lineWidth: isSelected ? 1.5 : 0) }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The small switcher for a choice between a few words.
private struct SegmentedSwitcher: View {
    let titles: [String]
    let selection: Int
    let select: (Int) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(titles.indices, id: \.self) { index in
                let isSelected = index == selection
                Button { select(index) } label: {
                    Text(titles[index])
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(isSelected ? 1 : 0.7))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 2)
                        .background(.white.opacity(isSelected ? 0.2 : 0), in: .rect(cornerRadius: 5))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(.white.opacity(0.12), in: .rect(cornerRadius: 7))
    }
}

/// Blurs what is behind the window. SwiftUI materials only blur content inside it.
private struct BackdropBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

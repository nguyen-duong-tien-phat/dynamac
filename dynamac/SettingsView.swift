import ServiceManagement
import SwiftUI

final class SettingsWindow: NSWindow {
    private let notices: Notices

    init(island: Island, playing: Playing, clipboard: Clipboard, notices: Notices) {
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
        let host = NSHostingView(rootView: SettingsView(island: island, playing: playing,
                                                       clipboard: clipboard, notices: notices))
        // The view draws under the title bar itself.
        host.safeAreaRegions = []
        contentView = host
        setContentSize(NSSize(width: 480, height: 350))
        center()
    }

    /// An agent app is never active by itself, so ordering front alone would leave the window behind others.
    func show() {
        notices.apply()
        NSApp.activate(ignoringOtherApps: true)
        makeKeyAndOrderFront(nil)
        orderFrontRegardless()
    }
}

private struct SettingsView: View {
    private enum Tab: String, CaseIterable {
        case general = "General", sources = "Sources"
    }

    @Bindable var island: Island
    @Bindable var playing: Playing
    @Bindable var clipboard: Clipboard
    @Bindable var notices: Notices
    @State private var tab = Tab.general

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
                    SettingsRow("Keep clipboard history") {
                        Toggle("Keep clipboard history", isOn: $clipboard.isEnabled)
                    }
                    LaunchAtLoginRow()
                case .sources:
                    SettingsRow("Show what is playing") {
                        Toggle("Show what is playing", isOn: $playing.isEnabled)
                    }
                    note("Audio and video from any app, such as Safari, Chrome or Spotify.")
                        .padding(.bottom, 12)
                    SettingsRow("Show notifications in the Island") {
                        Toggle("Show notifications in the Island", isOn: $notices.isEnabled)
                    }
                    note("The Island takes the place of macOS banners. They still go to Notification Center.")
                    if notices.isEnabled, !notices.isAllowed {
                        note("Not working yet: macOS shows them until you allow Dynamac under Accessibility.")
                        Button("Open Accessibility Settings", action: Notices.openSystemSettings)
                            .buttonStyle(.plain)
                            .font(.system(size: 12))
                            .foregroundStyle(.accent)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 8)
                    }
                    Button("Show a test notification", action: notices.showSample)
                        .buttonStyle(CapsuleButtonStyle())
                        .disabled(!notices.isEnabled)
                        .opacity(notices.isEnabled ? 1 : 0.35)
                        .accessibilityHint("Shows a sample in the Island")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 12)
                }
                Spacer()
            }
            .toggleStyle(.switch)
            .labelsHidden()
            .tint(.accent)
            .padding(16)
        }
        .overlay(alignment: .top) { Divider() }
        .padding(.top, 36)
        .frame(width: 480, height: 350)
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
                .background(item == tab ? AnyShapeStyle(.accent) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(item == tab ? .isSelected : [])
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
                    .foregroundStyle(.accent)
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

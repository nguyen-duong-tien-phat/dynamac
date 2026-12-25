//
//  dynamacApp.swift
//  dynamac
//
//  Created by Nguyễn Dương Tiến Phát on 17/12/26.
//

import SwiftUI

@main
struct dynamacApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra {
            Button("Settings…") { delegate.settingsWindow?.show() }
                .keyboardShortcut(",")
            Divider()
            Button("Quit Dynamac") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        } label: {
            Image(.menuBarGlyph).accessibilityLabel("Dynamac")
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) var settingsWindow: SettingsWindow?
    private var island: Island?
    private var playing: Playing?
    private var notices: Notices?
    private var updater: Updater?
    private var quitSignal: (any DispatchSourceSignal)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // The unit tests run inside the app and must not read what is playing or the clipboard.
        guard NSClassFromString("XCTestCase") == nil else { return }

        SettingsMigration.run()
        let playing = Playing()
        self.playing = playing
        let clipboard = Clipboard()
        let island = Island(modules: [playing, Shelf(), CalendarModule(), clipboard])
        self.island = island
        let notices = Notices()
        self.notices = notices
        notices.onArrival = { [weak island] in island?.show($0) }
        notices.onStop = { [weak island] in island?.removeAllNotices() }
        let updater = Updater()
        self.updater = updater
        updater.onReady = { [weak island] in island?.show($0) }
        island.onOpenNotice = { [weak notices, weak updater] in
            if $0.id == Updater.noticeID { updater?.restart() } else { notices?.open($0) }
        }
        let levels = Levels()
        levels.onChange = { [weak island] in island?.show($0) }
        notices.onPermission = { levels.isAllowed = $0 }
        settingsWindow = SettingsWindow(island: island, notices: notices, levels: levels, updater: updater)
        playing.start()
        clipboard.start()
        notices.start()
        updater.start()
        quitOnSignal()
    }

    /// Opening the app again is the way to Settings when the notch hides the menu bar icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        settingsWindow?.show()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        playing?.stop()
        notices?.stop()
        updater?.install()
    }

    /// `kill` would otherwise end the app at once, with macOS's banners still off the screen.
    private func quitOnSignal() {
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { NSApplication.shared.terminate(nil) }
        source.resume()
        quitSignal = source
    }
}

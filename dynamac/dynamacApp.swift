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

    func applicationDidFinishLaunching(_ notification: Notification) {
        // The unit tests run inside the app and must not read what is playing.
        guard NSClassFromString("XCTestCase") == nil else { return }

        let playing = Playing()
        self.playing = playing
        let island = Island(modules: [playing, Shelf()])
        self.island = island
        settingsWindow = SettingsWindow(island: island, playing: playing)
        playing.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        playing?.stop()
    }
}

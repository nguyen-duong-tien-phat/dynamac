//
//  dynamacApp.swift
//  dynamac
//
//  Created by Nguyễn Dương Tiến Phát on 17/12/26.
//

import SwiftUI

@main
struct dynamacApp: App {
    var body: some Scene {
        MenuBarExtra("Dynamac", systemImage: "star") {
            Button("Quit") { NSApplication.shared.terminate(nil) }
        }
    }
}

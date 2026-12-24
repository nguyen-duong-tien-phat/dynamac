import SwiftUI

/// The Module for whatever audio or video is playing on the Mac.
@Observable
final class Playing: Module {
    enum Status: Equatable {
        case nothing, unavailable
        case track(Playback)
    }

    private(set) var status = Status.nothing
    private(set) var artwork: NSImage?

    let enabledKey = "showPlaying"
    var isEnabled = true {
        didSet { apply() }
    }

    @ObservationIgnored private let source: PlayingSource
    @ObservationIgnored private var isStarted = false

    init(source: PlayingSource = PlayingSource()) {
        self.source = source
    }

    // Without this the implicit main-actor deinit crashes in the Swift runtime back-deployed to macOS 14.
    nonisolated deinit {}

    func start() {
        isStarted = true
        source.onEvent = { [weak self] in self?.handle($0) }
        apply()
    }

    func stop() {
        isStarted = false
        source.stop()
    }

    private func apply() {
        status = .nothing
        artwork = nil
        guard isStarted else { return }
        isEnabled ? source.start() : source.stop()
    }

    func handle(_ event: PlayingSource.Event) {
        switch event {
        case .message(.playback(let playback)):
            status = .track(playback)
        case .message(.artwork(let data)):
            artwork = data.flatMap { NSImage(data: $0) }
        case .message(.nothing):
            if status != .unavailable { status = .nothing }
            artwork = nil
        case .unavailable:
            status = .unavailable
        }
    }

    func send(_ command: Playback.Command) {
        source.send("\(command)")
    }

    func seek(to position: TimeInterval) {
        if case .track(var playback) = status {
            playback.position = position
            playback.readAt = .now
            status = .track(playback)
        }
        source.send("seek \(position)")
    }

    // MARK: Module

    let title = "Playing"
    let symbol = "waveform"
    let cardHeight: CGFloat = 96

    /// Also with nothing playing.
    var wantsPill: Bool { true }

    var isActive: Bool {
        if case .track(let playback) = status { playback.isPlaying } else { false }
    }

    var pillText: String {
        switch status {
        case .nothing: "Nothing playing"
        case .unavailable: "Playing is not available"
        case .track(let playback): playback.title.isEmpty ? appName(playback.appID) : playback.title
        }
    }

    var dot: AnyView { isActive ? AnyView(Waveform()) : AnyView(DotMark()) }
    var pill: AnyView { AnyView(PlayingPill(playing: self)) }
    var card: AnyView { AnyView(PlayingCard(playing: self)) }
}

func appURL(_ bundleID: String) -> URL? {
    NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
}

func appName(_ bundleID: String) -> String {
    appURL(bundleID).map { $0.deletingPathExtension().lastPathComponent } ?? "Unknown app"
}

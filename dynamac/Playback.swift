import Foundation

nonisolated struct Playback: Equatable, Sendable {
    /// Command numbers of MediaRemote.
    enum Command: Int {
        case play = 0, pause = 1, next = 4, previous = 5, seek = 24
    }

    var appID: String
    var title: String
    var artist: String
    /// Zero when unknown, as for a live stream.
    var duration: TimeInterval
    var position: TimeInterval
    /// When `position` was true.
    var readAt: Date
    var rate: Double
    var isPlaying: Bool
    /// What the app says it can handle, or nil when that is unknown.
    var commands: Set<Int>?

    func position(at date: Date) -> TimeInterval {
        let elapsed = isPlaying ? max(0, date.timeIntervalSince(readAt)) * rate : 0
        return duration > 0 ? min(duration, position + elapsed) : position + elapsed
    }

    func allows(_ command: Command) -> Bool {
        commands?.contains(command.rawValue) ?? true
    }
}

/// One line from the helper. The titles in it come from web pages, so nothing in it is trusted.
nonisolated enum PlayingMessage: Equatable, Sendable {
    case nothing
    case playback(Playback)
    /// An encoded image, or nil when there is no artwork.
    case artwork(Data?)

    private struct Wire: Decodable {
        var app, title, artist, artwork: String?
        var duration, elapsed, rate, timestamp: Double?
        var playing: Bool?
        var commands: [Int]?
    }

    init?(line: Data) {
        guard let wire = try? JSONDecoder().decode(Wire.self, from: line) else { return nil }
        if let artwork = wire.artwork {
            self = .artwork(artwork.isEmpty ? nil : Data(base64Encoded: artwork))
            return
        }
        guard let app = wire.app else {
            self = .nothing
            return
        }
        let day: TimeInterval = 86_400
        self = .playback(Playback(
            appID: Self.clean(app), title: Self.clean(wire.title), artist: Self.clean(wire.artist),
            duration: Self.clamp(wire.duration, to: 0...30 * day),
            position: Self.clamp(wire.elapsed, to: 0...30 * day),
            readAt: wire.timestamp.map { Date(timeIntervalSince1970: Self.clamp($0, to: 0...4e9)) } ?? .now,
            rate: Self.clamp(wire.rate, to: 0...16),
            isPlaying: wire.playing ?? false,
            commands: wire.commands.map { Set($0.prefix(100)) }))
    }

    private static func clean(_ text: String?) -> String {
        (text ?? "").prefix(300).split(whereSeparator: \.isNewline).joined(separator: " ")
    }

    private static func clamp(_ value: Double?, to range: ClosedRange<Double>) -> Double {
        guard let value, value.isFinite else { return 0 }
        return min(range.upperBound, max(range.lowerBound, value))
    }
}

/// Splits the helper's output into lines and drops any line that is too long.
nonisolated struct LineBuffer: Sendable {
    static let maxLength = 512 * 1024

    private var pending = Data()
    private var isSkipping = false

    mutating func append(_ data: Data) -> [Data] {
        var lines: [Data] = []
        var rest = data[...]
        while let end = rest.firstIndex(of: UInt8(ascii: "\n")) {
            take(rest[..<end])
            if !isSkipping { lines.append(pending) }
            pending = Data()
            isSkipping = false
            rest = rest[(end + 1)...]
        }
        take(rest)
        return lines
    }

    private mutating func take(_ part: Data) {
        if pending.count + part.count > Self.maxLength {
            isSkipping = true
            pending = Data()
        }
        if !isSkipping { pending.append(part) }
    }
}

/// Seconds as "1:24" or "1:02:05".
nonisolated func formatTime(_ seconds: TimeInterval) -> String {
    let total = seconds.isFinite ? Int(max(0, seconds)) : 0
    let (hours, minutes, rest) = (total / 3600, total / 60 % 60, total % 60)
    return hours > 0
        ? String(format: "%d:%02d:%02d", hours, minutes, rest)
        : String(format: "%d:%02d", minutes, rest)
}

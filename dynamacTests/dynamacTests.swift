import AppKit
import XCTest
@testable import Dynamac

final class IslandGeometryTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)

    func testNotchDotIsWiderThanTheNotchAndTouchesTheTop() {
        let geometry = IslandGeometry(screenFrame: screen, notch: CGSize(width: 200, height: 32), menuBarHeight: 32)
        XCTAssertEqual(geometry.frame(for: .dot, cardHeight: 128), CGRect(x: 640, y: 950, width: 232, height: 32))
        XCTAssertEqual(geometry.size(for: .pill, cardHeight: 128), CGSize(width: 300, height: 68))
        XCTAssertEqual(geometry.frame(for: .card, cardHeight: 128).maxY, screen.maxY)
    }

    func testDotSitsInsideTheMenuBarWithoutANotch() {
        let offset = CGRect(x: 100, y: -50, width: 1920, height: 1080)
        let geometry = IslandGeometry(screenFrame: offset, notch: nil, menuBarHeight: 30)
        XCTAssertEqual(geometry.frame(for: .dot, cardHeight: 128), CGRect(x: 1032, y: 1003, width: 56, height: 24))
        XCTAssertEqual(geometry.frame(for: .pill, cardHeight: 128), CGRect(x: 910, y: 991, width: 300, height: 36))
        XCTAssertEqual(geometry.frame(for: .card, cardHeight: 128).maxY, 1027)
    }
}

final class IslandMachineTests: XCTestCase {
    func testHoverClickAndLeave() {
        var machine = IslandMachine(resting: .dot)
        machine.hover()
        XCTAssertEqual(machine.state, .pill)
        machine.open()
        machine.hover()
        XCTAssertEqual(machine.state, .card)

        machine.tick(pointerInside: false, held: false, now: 10)
        machine.tick(pointerInside: false, held: false, now: 10.3)
        XCTAssertEqual(machine.state, .card)
        machine.tick(pointerInside: true, held: false, now: 10.35)
        machine.tick(pointerInside: false, held: false, now: 10.5)
        XCTAssertEqual(machine.state, .card, "coming back restarts the delay")
        machine.tick(pointerInside: false, held: false, now: 10.95)
        XCTAssertEqual(machine.state, .dot)
    }

    func testHeldStaysOpen() {
        var machine = IslandMachine(resting: .pill)
        machine.open()
        machine.tick(pointerInside: false, held: true, now: 0)
        machine.tick(pointerInside: false, held: true, now: 9)
        XCTAssertEqual(machine.state, .card)
        machine.tick(pointerInside: false, held: false, now: 10)
        machine.tick(pointerInside: false, held: false, now: 10.5)
        XCTAssertEqual(machine.state, .pill)
    }

    func testRestingStateAppliesImmediatelyButNotOverAnOpenCard() {
        var machine = IslandMachine(resting: .dot)
        machine.setResting(.pill)
        XCTAssertEqual(machine.state, .pill)
        machine.open()
        machine.setResting(.dot)
        XCTAssertEqual(machine.state, .card)
        machine.close()
        XCTAssertEqual(machine.state, .dot)
    }
}

/// Drives the real panel with a made-up pointer.
final class IslandTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "dynamacTests")
        defaults.removePersistentDomain(forName: "dynamacTests")
    }

    func testPanelFollowsThePointerAndNeverStaysBig() async throws {
        var pointer = CGPoint(x: -9999, y: -9999)
        let island = Island(modules: [Playing(defaults: defaults), Shelf()], defaults: defaults) { pointer }
        let dotFrame = island.panelFrame
        island.pointerMoved()
        XCTAssertEqual(island.state, .dot)

        pointer = CGPoint(x: dotFrame.midX, y: dotFrame.midY)
        island.pointerMoved()
        XCTAssertEqual(island.state, .pill)
        island.openCard()
        XCTAssertEqual(island.state, .card)
        XCTAssertEqual(island.panelFrame.size, island.geometry.size(for: .card, cardHeight: island.cardHeight))

        pointer = CGPoint(x: -9999, y: -9999)
        try await Task.sleep(for: .seconds(1.5))
        XCTAssertEqual(island.state, .dot)
        XCTAssertEqual(island.panelFrame, dotFrame)
    }

    /// Samples what is on screen while the Island resizes: its top edge must not move.
    func testTopEdgeStaysPutWhileAnimating() async throws {
        let island = Island(modules: [Playing(defaults: defaults), Shelf()], defaults: defaults) { .zero }
        try await Task.sleep(for: .seconds(0.4)) // A new window takes a moment to draw for the first time.
        let steps: [(String, () -> Void)] = [
            ("open", island.openCard), ("to Shelf", { island.select(1) }),
            ("to Playing", { island.select(0) }), ("close", island.close),
            ("open again", island.openCard),
        ]
        for (name, step) in steps {
            step()
            var gaps: [Int] = []
            let end = Date.now.addingTimeInterval(0.35)
            while Date.now < end {
                try await Task.sleep(for: .milliseconds(16))
                gaps.append(try topGap(of: island))
            }
            XCTAssertLessThanOrEqual(gaps.max() ?? 99, 1, "\(name): \(gaps)")
        }
    }

    /// Transparent pixel rows above the Island, at the middle of its window.
    private func topGap(of island: Island) throws -> Int {
        let window = try XCTUnwrap(NSApp.windows.last { $0 is IslandPanel && $0.frame == island.panelFrame })
        typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        // Hidden from Swift by the SDK, but still the way to read our own window without a permission.
        let symbol = try XCTUnwrap(dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage"))
        let image = try XCTUnwrap(unsafeBitCast(symbol, to: Capture.self)(
            .null, 1 << 3, UInt32(window.windowNumber), 1 << 0 | 1 << 4)?.takeRetainedValue())
        let bitmap = NSBitmapImageRep(cgImage: image)
        return (0..<bitmap.pixelsHigh).first {
            (bitmap.colorAt(x: bitmap.pixelsWide / 2, y: $0)?.alphaComponent ?? 0) > 0.3
        } ?? bitmap.pixelsHigh
    }

    func testFileDragOpensTheShelf() {
        let shelf = Shelf()
        let island = Island(modules: [Playing(defaults: defaults), shelf], defaults: defaults) { .zero }
        island.fileDragEntered()
        XCTAssertEqual(island.state, .card)
        XCTAssertTrue(island.selected === shelf)
        XCTAssertTrue(shelf.isTargeted)
        island.receive([URL(filePath: "/tmp/a")])
        island.fileDragExited()
        XCTAssertFalse(shelf.isTargeted)
        XCTAssertEqual(shelf.items.count, 1)
    }

    func testPlayingComesBeforeTheShelfUnlessOff() {
        let playing = Playing(defaults: defaults), shelf = Shelf()
        let island = Island(modules: [playing, shelf], defaults: defaults) { .zero }
        shelf.add([URL(filePath: "/tmp/a")])
        island.openCard()
        XCTAssertTrue(island.selected === playing)
        island.close()
        playing.isEnabled = false
        island.openCard()
        XCTAssertTrue(island.selected === shelf)
    }

    func testSettingsPersist() {
        Island(modules: [Shelf()], defaults: defaults).restsAsPill = true
        XCTAssertTrue(Island(modules: [Shelf()], defaults: defaults).restsAsPill)
        Playing(defaults: defaults).isEnabled = false
        XCTAssertFalse(Playing(defaults: defaults).isEnabled)
    }
}

final class ShelfTests: XCTestCase {
    func testDedupeMissingAndRemove() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "a.txt")
        try Data("hello".utf8).write(to: file)

        let shelf = Shelf()
        shelf.add([file, folder.appending(path: "../\(folder.lastPathComponent)/a.txt"), file])
        XCTAssertEqual(shelf.items.count, 1)
        XCTAssertEqual(shelf.items[0].size, 5)
        XCTAssertFalse(shelf.items[0].isMissing)

        try FileManager.default.removeItem(at: file)
        await shelf.refresh()
        XCTAssertTrue(shelf.items[0].isMissing)
        XCTAssertEqual(shelf.items[0].size, 5)

        try Data("hello again".utf8).write(to: file)
        await shelf.refresh()
        XCTAssertFalse(shelf.items[0].isMissing)
        shelf.remove(shelf.items[0])
        XCTAssertTrue(shelf.items.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    }

    func testDragOutOnlyAllowsCopying() {
        let view = FileDragView()
        let session = NSDraggingSession()
        XCTAssertEqual(view.draggingSession(session, sourceOperationMaskFor: .outsideApplication), .copy)
    }
}

final class PlaybackTests: XCTestCase {
    func testTimeFormat() {
        XCTAssertEqual(formatTime(0), "0:00")
        XCTAssertEqual(formatTime(84.9), "1:24")
        XCTAssertEqual(formatTime(3725), "1:02:05")
        XCTAssertEqual(formatTime(-3), "0:00")
        XCTAssertEqual(formatTime(.nan), "0:00")
    }

    func testPositionAdvancesOnlyWhilePlaying() {
        let start = Date(timeIntervalSince1970: 0)
        var playback = Playback(appID: "", title: "", artist: "", duration: 100, position: 10,
                                readAt: start, rate: 2, isPlaying: true)
        XCTAssertEqual(playback.position(at: start + 5), 20)
        XCTAssertEqual(playback.position(at: start + 500), 100)
        playback.isPlaying = false
        XCTAssertEqual(playback.position(at: start + 5), 10)
    }

    func testParsingAPlayback() throws {
        let line = #"{"app":"com.apple.Safari","title":"A\nB","artist":"C","duration":60,"elapsed":5,"rate":1,"#
            + #""timestamp":100,"playing":true,"commands":[0,1,24]}"#
        guard case .playback(let playback) = PlayingMessage(line: Data(line.utf8)) else { return XCTFail() }
        XCTAssertEqual(playback, Playback(appID: "com.apple.Safari", title: "A B", artist: "C", duration: 60,
                                          position: 5, readAt: Date(timeIntervalSince1970: 100), rate: 1,
                                          isPlaying: true, commands: [0, 1, 24]))
        XCTAssertTrue(playback.allows(.seek))
        XCTAssertFalse(playback.allows(.next))
    }

    func testParsingRejectsOrLimitsBadInput() {
        for bad in ["", "nonsense", "[1]", #"{"app":7}"#, #"{"app":"a","duration":1e999}"#] {
            XCTAssertNil(PlayingMessage(line: Data(bad.utf8)), bad)
        }
        XCTAssertEqual(PlayingMessage(line: Data("{}".utf8)), .nothing)
        XCTAssertEqual(PlayingMessage(line: Data(#"{"artwork":""}"#.utf8)), .artwork(nil))
        XCTAssertEqual(PlayingMessage(line: Data(#"{"artwork":"%%"}"#.utf8)), .artwork(nil))

        let long = #"{"app":"a","title":"\#(String(repeating: "x", count: 5000))","duration":-4,"elapsed":1e300}"#
        guard case .playback(let playback) = PlayingMessage(line: Data(long.utf8)) else { return XCTFail() }
        XCTAssertEqual(playback.title.count, 300)
        XCTAssertEqual(playback.duration, 0)
        XCTAssertLessThan(playback.position, 1e7)
        XCTAssertTrue(playback.allows(.next), "unknown commands stay enabled")
    }

    func testLineBufferJoinsPartsAndDropsHugeLines() {
        var buffer = LineBuffer()
        XCTAssertEqual(buffer.append(Data("ab".utf8)), [])
        XCTAssertEqual(buffer.append(Data("c\nd\ne".utf8)), [Data("abc".utf8), Data("d".utf8)])
        XCTAssertEqual(buffer.append(Data(count: LineBuffer.maxLength + 1)), [])
        XCTAssertEqual(buffer.append(Data("tail\nnext\n".utf8)), [Data("next".utf8)])
    }
}

/// Uses a shell in place of the real helper, so nothing here reads or controls real media.
final class PlayingSourceTests: XCTestCase {
    private let defaults = UserDefaults(suiteName: "dynamacTests")!

    private func playing(_ script: String) -> (Playing, PlayingSource) {
        defaults.removePersistentDomain(forName: "dynamacTests")
        let source = PlayingSource(executable: URL(filePath: "/bin/sh"), arguments: ["-c", script],
                                   firstRetryDelay: 0.05)
        return (Playing(defaults: defaults, source: source), source)
    }

    private func wait(_ condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertTrue(condition())
    }

    func testReadsSendsAndStopsWhenTurnedOff() async throws {
        // Echoes the command it receives back as a title.
        let (playing, source) = playing(#"echo junk; while read c; do echo "{\"app\":\"x\",\"title\":\"$c\"}"; done"#)
        playing.start()
        playing.send(.pause)
        try await wait { playing.pillText == "pause" }
        playing.seek(to: 12.5)
        try await wait { playing.pillText == "seek 12.5" }

        let pid = try XCTUnwrap(source.processIdentifier)
        playing.isEnabled = false
        XCTAssertEqual(playing.status, .off)
        XCTAssertNil(source.processIdentifier)
        try await wait { kill(pid, 0) != 0 }
        playing.isEnabled = true
        XCTAssertNotNil(source.processIdentifier)
        playing.stop()
    }

    func testRestartsAndReportsAHelperThatKeepsDying() async throws {
        let (playing, source) = playing(#"echo '{"app":"x","title":"t"}'; exit 2"#)
        playing.start()
        try await wait { playing.status == .unavailable }
        playing.stop()
        XCTAssertNil(source.processIdentifier)
    }
}

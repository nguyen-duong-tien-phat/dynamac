import SwiftUI
import XCTest
@testable import Dynamac

final class IslandGeometryTests: XCTestCase {
    func testDotAndPillAreExactlyAsWideAsTheNotch() {
        // Measured on a MacBook Air: the notch is half a point right of the middle.
        let screen = CGRect(x: 0, y: 0, width: 1470, height: 956)
        let notch = CGRect(x: 646, y: 924, width: 179, height: 32)
        let geometry = IslandGeometry(screenFrame: screen, notch: notch, menuBarHeight: 33)
        XCTAssertEqual(geometry.frame(for: .dot, cardHeight: 128), notch)
        XCTAssertEqual(geometry.frame(for: .pill, cardHeight: 128), CGRect(x: 646, y: 896, width: 179, height: 60))
        XCTAssertEqual(geometry.frame(for: .card, cardHeight: 128, hasNotice: true),
                       CGRect(x: 545.5, y: 956 - 32 - 128 - 62, width: 380, height: 32 + 128 + 62))
        XCTAssertEqual(geometry.size(for: .dot, cardHeight: 128, hasNotice: true), CGSize(width: 380, height: 94))
    }

    func testOnlyTheDotFloatsWithoutANotch() {
        let offset = CGRect(x: 100, y: -50, width: 1920, height: 1080)
        let geometry = IslandGeometry(screenFrame: offset, notch: nil, menuBarHeight: 30)
        XCTAssertEqual(geometry.frame(for: .dot, cardHeight: 128), CGRect(x: 1032, y: 1003, width: 56, height: 27))
        XCTAssertEqual(geometry.frame(for: .pill, cardHeight: 128), CGRect(x: 910, y: 1003, width: 300, height: 27))
        XCTAssertEqual(geometry.frame(for: .card, cardHeight: 128).maxY, 1030)
        XCTAssertEqual(geometry.topGap(for: .dot), 3)
        XCTAssertEqual(geometry.topGap(for: .pill), 0)
        XCTAssertEqual(geometry.topGap(for: .dot, hasNotice: true), 0)
        XCTAssertEqual(geometry.topGap(for: .dot, hasLevel: true), 0)
    }
}

final class TabTests: XCTestCase {
    private final class FakeModule: Module {
        let title = "Fake", symbol = "star", wantsPill = false, cardHeight: CGFloat = 96, pillText = ""
        let enabledKey = "showFake"
        var isEnabled = true
        var pill: AnyView { AnyView(EmptyView()) }
        var card: AnyView { AnyView(Color.clear) }
    }

    func testTheCardGrowsWithItsTabs() {
        let defaults = UserDefaults(suiteName: "dynamacTests.TabTests")!
        let plain = IslandGeometry(screenFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080), notch: nil,
                                   menuBarHeight: 30)
        var notched = plain
        notched.notch = CGRect(x: 860, y: 1048, width: 200, height: 32)
        // Beside a notch the tabs start at the top of the screen, so the Card needs less below it.
        for (geometry, count, height) in [(plain, 1, 96), (plain, 4, 136), (plain, 5, 166), (plain, 8, 256),
                                          (notched, 1, 96), (notched, 4, 104), (notched, 8, 224)]
            as [(IslandGeometry, Int, CGFloat)] {
            let island = Island(modules: (0..<count).map { _ in FakeModule() }, defaults: defaults,
                                screens: { [geometry] }, pointer: { .zero })
            XCTAssertEqual(TabBar.height(tabs: count), CGFloat(count) * 30 + 16)
            XCTAssertEqual(island.cardHeight, height)
            XCTAssertEqual(island.cardHeight(of: CalendarModule()), max(210, height))
            XCTAssertEqual(island.maxSize.height, island.geometry.topInset + height + NoticeView.height + LevelRow.height)
        }
    }

    func testTheBlockIsOnePieceInsideTheCardForEveryTab() {
        for count in [1, 4, 5, 8] {
            // The shortest Card, where the last tab touches the bottom, and a taller one.
            for extra in [0, 10, 74] as [CGFloat] {
                let card = CGRect(x: 0, y: 0, width: 380, height: TabBar.height(tabs: count) + extra)
                // Includes the places between two tabs, and an overshoot at both ends.
                for step in -1...(count * 10) {
                    let path = CardBlock(selection: CGFloat(step) / 10).path(in: card)
                    let name = "\(count) tabs, extra \(extra), step \(step)"
                    XCTAssertTrue(card.insetBy(dx: -0.01, dy: -0.01).contains(path.boundingRect), name)
                    guard step >= 0, step % 10 == 0, step / 10 < count else { continue }
                    for tab in 0..<count {
                        let y = TabBar.margin + (CGFloat(tab) + 0.5) * TabBar.tabHeight
                        XCTAssertEqual(path.contains(CGPoint(x: 1, y: y)), tab == step / 10, name)
                        // From the active icon to the panel there is no gap.
                        let joint = CGPoint(x: TabBar.width - 0.5, y: y)
                        XCTAssertEqual(path.contains(joint), tab == step / 10, name)
                        XCTAssertTrue(path.contains(CGPoint(x: TabBar.width + 0.5, y: y)), name)
                    }
                }
            }
        }
    }

    func testTheJointsAreRoundedAndTheFirstAndLastTabsRunIntoTheEdges() {
        let card = CGRect(x: 0, y: 0, width: 380, height: 136)
        func block(_ tab: CGFloat) -> Path { CardBlock(selection: tab).path(in: card) }
        XCTAssertTrue(block(1).contains(CGPoint(x: 41, y: 37)), "concave above")
        XCTAssertTrue(block(1).contains(CGPoint(x: 41, y: 69)), "concave below")
        XCTAssertFalse(block(1).contains(CGPoint(x: 1, y: 39)), "convex on the left")
        XCTAssertTrue(block(0).contains(CGPoint(x: 43, y: 0.5)))
        XCTAssertTrue(block(3).contains(CGPoint(x: 43, y: 135.5)))
        // The Card itself has square corners at the top.
        XCTAssertTrue(block(0).contains(CGPoint(x: 0.5, y: 0.5)))
        XCTAssertTrue(block(1).contains(CGPoint(x: 42.5, y: 0.5)))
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
        defaults = UserDefaults(suiteName: "dynamacTests.IslandTests")
        defaults.removePersistentDomain(forName: "dynamacTests.IslandTests")
    }

    func testPanelFollowsThePointerAndNeverStaysBig() async throws {
        var pointer = CGPoint(x: -9999, y: -9999)
        let island = Island(modules: [Playing(), Shelf()], defaults: defaults) { pointer }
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

    /// Samples what is on screen while the Island resizes: its top edge only goes between the Dot's gap and the screen's.
    func testTopEdgeStaysPutWhileAnimating() async throws {
        let island = Island(modules: [Playing(), Shelf(), CalendarModule(),
                                      Clipboard()], defaults: defaults) { .zero }
        try await Task.sleep(for: .seconds(0.4)) // A new window takes a moment to draw for the first time.
        let steps: [(String, () -> Void)] = [
            ("open", island.openCard), ("to Shelf", { island.select(1) }),
            ("to Calendar", { island.select(2) }), ("to Clipboard", { island.select(3) }),
            ("to Playing", { island.select(0) }), ("close", island.close),
            ("open again", island.openCard),
            ("notice below", { island.show(notice(1)) }), ("to Shelf with it", { island.select(1) }),
            ("notice on its own", island.close), ("back under the Card", island.openCard),
            ("notice gone", island.dismissNotice), ("close again", island.close),
        ]
        for (name, step) in steps {
            step()
            var gaps: [Int] = []
            let end = Date.now.addingTimeInterval(0.35)
            while Date.now < end {
                try await Task.sleep(for: .milliseconds(16))
                gaps.append(try topGap(of: island))
            }
            let dotGap = Int(island.geometry.topGap(for: .dot) * 2)
            XCTAssertLessThanOrEqual(gaps.max() ?? 99, dotGap + 1, "\(name): \(gaps)")
            if island.state != .dot || island.notice != nil {
                XCTAssertLessThanOrEqual(gaps.last ?? 99, 1, "\(name): \(gaps)")
            }
        }
    }

    func testFollowsThePointerToAnotherDisplay() {
        let main = IslandGeometry(screenFrame: CGRect(x: 0, y: 0, width: 1470, height: 956),
                                  notch: CGRect(x: 646, y: 924, width: 179, height: 32), menuBarHeight: 33)
        let left = IslandGeometry(screenFrame: CGRect(x: -1920, y: 0, width: 1920, height: 1080),
                                  notch: nil, menuBarHeight: 30)
        var screens = [main, left], pointer = CGPoint(x: -500, y: 1080) // The very top of the left display.
        func make() -> Island {
            Island(modules: [Shelf()], defaults: defaults, screens: { screens }, pointer: { pointer })
        }
        let island = make()
        island.followPointer()
        XCTAssertEqual(island.geometry, main, "stays on the main display by default")

        island.followsPointer = true
        XCTAssertEqual(island.geometry, left)
        XCTAssertEqual(island.panelFrame, left.frame(for: .dot, cardHeight: 0))
        XCTAssertEqual(make().geometry, left, "the choice is kept")

        island.openCard()
        pointer = CGPoint(x: 700, y: 400)
        island.followPointer()
        XCTAssertEqual(island.geometry, left, "an open Card stays")
        island.close()
        island.followPointer()
        XCTAssertEqual(island.geometry, main)

        pointer = CGPoint(x: -500, y: 500)
        island.followPointer()
        screens = [main] // The left display is unplugged.
        NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        XCTAssertEqual(island.geometry, main)

        screens = [main, left]
        island.followPointer()
        XCTAssertEqual(island.geometry, left)
        island.followsPointer = false
        XCTAssertEqual(island.geometry, main)
    }

    func testOnlyTheActiveTabIsBlack() async throws {
        var pointer = CGPoint.zero
        let island = Island(modules: [Playing(), Shelf()], defaults: defaults) { pointer }
        pointer = CGPoint(x: island.panelFrame.midX, y: island.panelFrame.midY) // Keeps the Card open.
        island.openCard()
        island.select(1)
        try await Task.sleep(for: .seconds(0.4 + Island.animationDuration))
        let bitmap = try picture(of: island), scale = CGFloat(bitmap.pixelsWide) / island.panelFrame.width
        let blue = [0.5, 1.5].map { tab in
            bitmap.colorAt(x: Int(5 * scale), y: Int((TabBar.margin + tab * TabBar.tabHeight) * scale))?
                .blueComponent ?? -1
        }
        XCTAssertEqual(blue[0], 43 / 255, accuracy: 0.05)
        XCTAssertEqual(blue[1], 0, accuracy: 0.01)
    }

    /// Transparent pixel rows above the Island, at the middle of its window.
    private func topGap(of island: Island) throws -> Int {
        let bitmap = try picture(of: island)
        return (0..<bitmap.pixelsHigh).first {
            (bitmap.colorAt(x: bitmap.pixelsWide / 2, y: $0)?.alphaComponent ?? 0) > 0.3
        } ?? bitmap.pixelsHigh
    }

    private func picture(of island: Island) throws -> NSBitmapImageRep {
        let window = try XCTUnwrap(NSApp.windows.last { $0 is IslandPanel && $0.frame == island.panelFrame })
        typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        // Hidden from Swift by the SDK, but still the way to read our own window without a permission.
        let symbol = try XCTUnwrap(dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage"))
        let image = try XCTUnwrap(unsafeBitCast(symbol, to: Capture.self)(
            .null, 1 << 3, UInt32(window.windowNumber), 1 << 0 | 1 << 4)?.takeRetainedValue())
        return NSBitmapImageRep(cgImage: image)
    }

    func testFileDragOpensTheShelf() {
        let shelf = Shelf()
        let island = Island(modules: [Playing(), shelf], defaults: defaults) { .zero }
        island.fileDragEntered()
        XCTAssertEqual(island.state, .card)
        XCTAssertTrue(island.selected === shelf)
        XCTAssertTrue(shelf.isTargeted)
        island.receive([URL(filePath: "/tmp/a")])
        island.fileDragExited()
        XCTAssertFalse(shelf.isTargeted)
        XCTAssertEqual(shelf.items.count, 1)
    }

    func testPlayingComesFirstUnlessTurnedOffOrMoved() {
        let playing = Playing(), shelf = Shelf()
        let calendar = CalendarModule()
        let island = Island(modules: [playing, shelf, calendar], defaults: defaults) { .zero }
        shelf.add([URL(filePath: "/tmp/a")])
        island.openCard()
        XCTAssertTrue(island.selected === playing)
        island.close()
        island.setEnabled(playing, false)
        island.openCard()
        XCTAssertTrue(island.selected === shelf)
        shelf.clear()
        island.openCard()
        XCTAssertTrue(island.selected === calendar)
        island.setEnabled(playing, true)
        island.moveTabs(from: [2], to: 0)
        XCTAssertTrue(island.selected === calendar, "the open tab stays open")
        XCTAssertEqual(island.pillIndex, 0)
        XCTAssertEqual(island.modules.map(\.title), ["Calendar", "Playing", "Shelf"])
    }

    func testTabsAreKeptAndOneAlwaysStays() {
        func make() -> Island { Island(modules: [Playing(), Shelf(), CalendarModule()], defaults: defaults) { .zero } }
        let island = make(), shelf = island.modules[1] as! Shelf
        shelf.add([URL(filePath: "/tmp/a")])
        island.openCard()
        island.select(1)
        island.setEnabled(shelf, false)
        XCTAssertEqual(island.modules.map(\.title), ["Playing", "Calendar"])
        XCTAssertEqual(island.selectedIndex, 0)
        XCTAssertTrue(shelf.items.isEmpty)
        XCTAssertFalse(island.takesFiles)
        island.close()
        island.fileDragEntered()
        XCTAssertEqual(island.state, .dot)

        island.moveTabs(from: [0], to: 3)
        XCTAssertEqual(make().allModules.map(\.title), ["Shelf", "Calendar", "Playing"])
        XCTAssertEqual(make().modules.map(\.title), ["Calendar", "Playing"])

        island.modules.forEach { island.setEnabled($0, false) }
        XCTAssertEqual(island.modules.map(\.title), ["Playing"])
        defaults.set(false, forKey: "showPlaying")
        XCTAssertEqual(make().modules.count, 1, "never without a tab, whatever is saved")

        defaults.set(["Calendar"], forKey: "tabOrder")
        XCTAssertEqual(make().allModules.map(\.title), ["Calendar", "Playing", "Shelf"], "new tabs go last")
    }

    func testSettingsPersist() {
        Island(modules: [Shelf()], defaults: defaults).restsAsPill = true
        XCTAssertTrue(Island(modules: [Shelf()], defaults: defaults).restsAsPill)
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
    private func playing(_ script: String) -> (Playing, PlayingSource) {
        let source = PlayingSource(executable: URL(filePath: "/bin/sh"), arguments: ["-c", script],
                                   firstRetryDelay: 0.05)
        return (Playing(source: source), source)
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
        XCTAssertEqual(playing.status, .nothing)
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

final class MonthGridTests: XCTestCase {
    private func calendar(firstWeekday: Int) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    /// The month, its first and last day, and how it fills the grid.
    private func grid(_ year: Int, _ month: Int, offset: Int = 0, firstWeekday: Int = 2) -> [String] {
        let calendar = calendar(firstWeekday: firstWeekday)
        let date = calendar.date(from: DateComponents(year: year, month: month, day: 28, hour: 15))!
        let grid = MonthGrid(around: date, offset: offset, calendar: calendar)
        return [grid.month, grid.days.first!, grid.days.last!].map { $0.formatted(.iso8601.year().month().day()) }
            + ["\(grid.leading) empty", "\(grid.weeks) weeks"]
    }

    func testFirstWeekday() {
        XCTAssertEqual(grid(2026, 12, firstWeekday: 1), ["2026-12-01", "2026-12-01", "2026-12-31", "2 empty", "5 weeks"])
        XCTAssertEqual(grid(2026, 12, firstWeekday: 2), ["2026-12-01", "2026-12-01", "2026-12-31", "1 empty", "5 weeks"])
    }

    func testFourAndSixWeekMonths() {
        XCTAssertEqual(grid(2027, 2), ["2027-02-01", "2027-02-01", "2027-02-28", "0 empty", "4 weeks"])
        XCTAssertEqual(grid(2026, 8), ["2026-08-01", "2026-08-01", "2026-08-31", "5 empty", "6 weeks"])
    }

    func testLeapFebruary() {
        XCTAssertEqual(grid(2028, 2)[2], "2028-02-29")
    }

    func testMovingAcrossYears() {
        XCTAssertEqual(grid(2026, 12, offset: 1)[0], "2027-01-01")
        XCTAssertEqual(grid(2026, 1, offset: -1)[0], "2025-12-01")
        XCTAssertEqual(grid(2026, 12, offset: -14)[0], "2025-10-01")
    }
}

/// Uses its own pasteboard, never the user's, and calls `poll` itself.
final class ClipboardTests: XCTestCase {
    private var pasteboard: NSPasteboard!
    private var clipboard: Clipboard!

    override func setUp() {
        pasteboard = .withUniqueName()
        write("before the start")
        clipboard = Clipboard(pasteboard: pasteboard.name, interval: .seconds(3600))
        clipboard.start()
    }

    override func tearDown() {
        pasteboard.releaseGlobally()
    }

    private func write(_ text: String, marked mark: String? = nil) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        if let mark { pasteboard.setString("", forType: .init(mark)) }
    }

    private func copy(_ text: String, marked mark: String? = nil) async {
        write(text, marked: mark)
        await clipboard.poll()
    }

    private func image(width: Int, height: Int) throws -> Data {
        let bitmap = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    }

    func testNewestFirstWithoutDuplicatesUpToTheLimit() async {
        await clipboard.poll()
        XCTAssertTrue(clipboard.clips.isEmpty, "what was there before is not read")
        await copy("  one\n two ")
        await copy("three")
        await clipboard.poll()
        XCTAssertEqual(clipboard.clips.map(\.label), ["three", "one two"])
        await copy("  one\n two ")
        XCTAssertEqual(clipboard.clips.map(\.label), ["one two", "three"])
        clipboard.remove(clipboard.clips[0])
        XCTAssertEqual(clipboard.pillText, "1 copied item")

        for number in 0..<40 { await copy("\(number)") }
        XCTAssertEqual(clipboard.clips.count, Clipboard.maxCount)
        XCTAssertEqual(clipboard.clips.first?.label, "39")
        XCTAssertEqual(clipboard.pillText, "30 copied items")
        clipboard.clear()
        XCTAssertFalse(clipboard.wantsPill)
    }

    func testSkipsWhatIsMarkedFilesBlanksAndHugeText() async {
        for mark in ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType",
                     "org.nspasteboard.AutoGeneratedType", "com.agilebits.onepassword"] {
            await copy("secret", marked: mark)
            XCTAssertTrue(clipboard.clips.isEmpty, mark)
        }
        pasteboard.clearContents()
        pasteboard.writeObjects([URL(filePath: "/tmp/a") as NSURL])
        await clipboard.poll()
        await copy(" \n ")
        await copy(String(repeating: "x", count: 1_000_001))
        XCTAssertTrue(clipboard.clips.isEmpty)
    }

    func testWaitsForAnAppThatClearsBeforeItWrites() async {
        pasteboard.clearContents()
        await clipboard.poll()
        pasteboard.setString("late", forType: .string)
        await clipboard.poll()
        XCTAssertEqual(clipboard.clips.map(\.label), ["late"])
    }

    func testCopyingBackIsNotRecordedAgain() async throws {
        await copy(" one ")
        await copy("two")
        await clipboard.copy(clipboard.clips[1])
        XCTAssertEqual(pasteboard.string(forType: .string), " one ")
        await clipboard.poll()
        XCTAssertEqual(clipboard.clips.map(\.label), ["two", "one"])
    }

    func testImages() async throws {
        let data = try image(width: 400, height: 200)
        // The way Safari copies an image: with its address as text.
        pasteboard.clearContents()
        pasteboard.setData(data, forType: .png)
        pasteboard.setString("https://example.com/a.png", forType: .URL)
        pasteboard.setString("https://example.com/a.png", forType: .string)
        await clipboard.poll()
        let clip = try XCTUnwrap(clipboard.clips.first)
        XCTAssertEqual(clip.label, "Image, 400 × 200")
        XCTAssertEqual(clip.thumbnail?.width, 96)
        XCTAssertEqual(clip.data, data)

        await copy("text")
        await clipboard.copy(clip)
        XCTAssertEqual(pasteboard.data(forType: .png), data)
        XCTAssertNil(Clip(image: Data("not an image".utf8), type: .png))
    }

    func testTheOldestGoWhenTheHistoryIsTooBig() async throws {
        let data = try image(width: 8, height: 8)
        for number in 1...4 {
            // Bytes after the end of a PNG are ignored.
            pasteboard.clearContents()
            pasteboard.setData(data + Data(repeating: UInt8(number), count: 19_000_000), forType: .png)
            await clipboard.poll()
        }
        XCTAssertEqual(clipboard.clips.count, 3)
        XCTAssertEqual(clipboard.clips.last?.data.last, 2)
    }

    func testOffClearsAndStopsReading() async {
        await copy("one")
        clipboard.isEnabled = false
        XCTAssertTrue(clipboard.clips.isEmpty)
        await copy("while off")
        clipboard.isEnabled = true
        await clipboard.poll()
        XCTAssertTrue(clipboard.clips.isEmpty)
        await copy("two")
        XCTAssertEqual(clipboard.clips.map(\.label), ["two"])
    }

    func testPollsByItself() async throws {
        clipboard = Clipboard(pasteboard: pasteboard.name, interval: .milliseconds(20))
        clipboard.start()
        write("one")
        for _ in 0..<100 where clipboard.clips.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(clipboard.clips.map(\.label), ["one"])
    }
}

final class BannerNodeTests: XCTestCase {
    private func text(_ value: String, _ identifier: String = "") -> BannerNode {
        BannerNode(role: "AXStaticText", identifier: identifier, value: value)
    }

    private func banner(_ children: [BannerNode], subrole: String = "AXNotificationCenterBanner",
                        description: String = "", stacking: String = "") -> BannerNode {
        BannerNode(role: "AXGroup", subrole: subrole, description: description, stacking: stacking, children: children)
    }

    private func window(_ children: BannerNode...) -> BannerNode {
        BannerNode(role: "AXWindow", children: [BannerNode(role: "AXGroup", children: [
            BannerNode(role: "AXScrollArea", children: children),
        ])])
    }

    private func contents(_ node: BannerNode) -> [Notice.Content]? {
        if case .banners(let banners) = node.window { banners.map(\.content) } else { nil }
    }

    func testNamedTexts() {
        let node = window(banner(
            [text("now", "date"), text("Lunch, at 12?", "title"), text("Team", "subtitle"), text("See\nyou", "body")],
            description: "Messages, Lunch, at 12?, Team, See you",
            stacking: "bundleIdentifier=com.apple.MobileSMS,threadIdentifier=a=b"))
        XCTAssertEqual(contents(node), [Notice.Content(app: "Messages", bundleID: "com.apple.MobileSMS",
                                                       title: "Lunch, at 12?", subtitle: "Team", body: "See you")])
    }

    func testTextsWithoutNamesGoByTheirOrder() {
        XCTAssertEqual(contents(window(banner([text("T"), text("S"), text("B")]))),
                       [Notice.Content(title: "T", subtitle: "S", body: "B")])
        XCTAssertEqual(contents(window(banner([text("T"), text("B")]))), [Notice.Content(title: "T", body: "B")])
    }

    func testAGroupGivesTheBannersInIt() {
        let group = banner([banner([text("1")]), banner([text("2")])], subrole: "AXNotificationCenterBannerStack")
        XCTAssertEqual(contents(window(group))?.map(\.title), ["1", "2"])
    }

    func testAnythingUnknownStaysWhereItIs() {
        let good = banner([text("T", "title")])
        for (name, node) in [
            "an alert": window(banner([text("T", "title")], subrole: "AXNotificationCenterAlert")),
            "a question": window(banner([text("T", "title"), BannerNode(role: "AXButton")])),
            "no text": window(banner([])), "too many texts": window(banner(["1", "2", "3", "4"].map { text($0) })),
            "unknown names": window(banner([text("T", "headline")])),
            "one unreadable of two": window(good, banner([])),
            "a button beside it": window(good, BannerNode(role: "AXButton")),
            "a widget beside it": window(good, BannerNode(role: "AXGroup", identifier: "widget-local:1")),
            "Notification Center": window(BannerNode(role: "AXGroup", identifier: "AXNotificationListItems", children: [good])),
        ] {
            guard case .other = node.window else { return XCTFail(name) }
        }
        let place = BannerNode(role: "AXGroup", identifier: "widgets-overlay-view")
        XCTAssertEqual(contents(window(good, place))?.count, 1, "the empty place for widgets is always there")
        guard case .empty = window(place).window else { return XCTFail("empty") }
    }

    func testOnlyAddingWhatWasMissingIsAnUpdate() {
        let new = Notice.Content(title: "T", body: "B")
        XCTAssertTrue(new.completes(Notice.Content(title: "T")))
        XCTAssertFalse(new.completes(Notice.Content(title: "T", body: "A")), "the next of a burst")
        XCTAssertFalse(new.completes(Notice.Content(title: "T", subtitle: "S", body: "B")))
    }

    func testLongTextIsCut() {
        XCTAssertEqual(contents(window(banner([text(String(repeating: "x", count: 5000), "body")])))?.first?.body.count, 600)
    }
}

private func notice(_ id: Int) -> Notice {
    Notice(id: id, content: Notice.Content(title: "\(id)"))
}

final class NoticeQueueTests: XCTestCase {
    func testOneAfterTheOtherAndShorterInABurst() {
        var queue = NoticeQueue()
        queue.add(notice(1))
        XCTAssertEqual(queue.timeLeft, NoticeQueue.time)
        for id in 2...3 { queue.add(notice(id)) }
        var shown: [Int] = [], times: [TimeInterval] = []
        while let current = queue.current {
            shown.append(current.id)
            times.append(queue.timeLeft)
            queue.tick(queue.timeLeft, isHovered: false)
        }
        XCTAssertEqual(shown, [1, 2, 3])
        XCTAssertEqual(times, [NoticeQueue.shortTime, NoticeQueue.shortTime, NoticeQueue.time])
    }

    func testTheTimeStandsStillUnderThePointer() {
        var queue = NoticeQueue()
        queue.add(notice(1))
        queue.tick(4.9, isHovered: false)
        queue.tick(60, isHovered: true)
        XCTAssertEqual(queue.timeLeft, IslandMachine.closeDelay, "not gone at once after the pointer leaves")
        queue.tick(0.5, isHovered: false)
        XCTAssertNil(queue.current)
    }

    func testAnUpdateKeepsItsPlaceAndTime() {
        var queue = NoticeQueue()
        for id in 1...2 { queue.add(notice(id)) }
        queue.tick(1, isHovered: false)
        for id in 1...2 { queue.add(Notice(id: id, content: .init(title: "new"))) }
        XCTAssertEqual(queue.current?.content.title, "new")
        XCTAssertEqual(queue.waiting.map(\.content.title), ["new"])
        XCTAssertEqual(queue.timeLeft, NoticeQueue.shortTime - 1)
    }

    func testTooManyDropsTheOldest() {
        var queue = NoticeQueue()
        for id in 0...7 { queue.add(notice(id)) }
        XCTAssertEqual(queue.current?.id, 0)
        XCTAssertEqual(queue.waiting.map(\.id), [3, 4, 5, 6, 7])
    }
}

/// Stands in for Notification Center.
private final class FakeBanners: BannerSource {
    var onArrival: ((Notice) -> Void)?
    // Without this the implicit main-actor deinit crashes in the Swift runtime back-deployed to macOS 14.
    nonisolated deinit {}
    var opened = 0
    func start(_ onArrival: @escaping (Notice) -> Void) { self.onArrival = onArrival }
    func stop() { onArrival = nil }
    func open(_ id: Notice.ID, failed: @escaping () -> Void) { opened += 1 }
}

final class NoticesTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "dynamacTests.NoticesTests")
        defaults.removePersistentDomain(forName: "dynamacTests.NoticesTests")
    }

    func testOnByDefaultAsksOnceAndStartsWhenAllowed() {
        let source = FakeBanners()
        var allowed = false, asked: [Bool] = []
        let notices = Notices(defaults: defaults, source: source) { asked.append($0); return allowed }
        XCTAssertTrue(notices.isEnabled)
        notices.start()
        XCTAssertNil(source.onArrival, "nothing is touched without the permission")
        notices.apply()
        XCTAssertEqual(asked, [true, false])
        allowed = true
        notices.apply()
        XCTAssertTrue(notices.isAllowed)
        XCTAssertNotNil(source.onArrival)
        notices.isEnabled = false
        XCTAssertNil(source.onArrival)

        let relaunched = Notices(defaults: defaults, source: source) { asked.append($0); return allowed }
        XCTAssertFalse(relaunched.isEnabled)
        relaunched.isEnabled = true
        relaunched.start()
        XCTAssertNotNil(source.onArrival)
        allowed = false
        var stopped = false
        relaunched.onStop = { stopped = true }
        relaunched.apply()
        XCTAssertTrue(stopped)
        XCTAssertNil(source.onArrival)
        XCTAssertEqual(asked.filter { $0 }.count, 1)
    }

    private func makeIsland(resting: String = "dot", pointer: @escaping () -> CGPoint = { CGPoint(x: -9999, y: -9999) }) -> Island {
        defaults.set(resting, forKey: "restingState")
        return Island(modules: [Playing(), Shelf()], defaults: defaults, pointer: pointer)
    }

    func testReturnsToTheRestingStateWithTheTopEdgeInPlace() async throws {
        let island = makeIsland(resting: "pill"), before = island.panelFrame
        island.show(notice(1))
        XCTAssertEqual(island.notice?.id, 1)
        XCTAssertEqual(island.panelFrame.maxY, before.maxY)
        XCTAssertEqual(island.panelFrame.size, island.geometry.size(for: .pill, cardHeight: 0, hasNotice: true))
        try await Task.sleep(for: .seconds(4))
        XCTAssertNotNil(island.notice)
        try await Task.sleep(for: .seconds(2.2))
        XCTAssertEqual(island.state, .pill)
        XCTAssertEqual(island.panelFrame, before)
        XCTAssertNil(island.notice)
    }

    func testTheCardStaysAsItIsWhileANoticeComesAndGoes() async throws {
        var pointer = CGPoint(x: -9999, y: -9999)
        let island = makeIsland { pointer }
        pointer = CGPoint(x: island.panelFrame.midX, y: island.panelFrame.midY)
        island.openCard()
        island.select(1)
        try await Task.sleep(for: .seconds(0.6))
        let card = island.panelFrame
        island.show(notice(1))
        XCTAssertEqual(island.state, .card)
        XCTAssertEqual(island.selectedIndex, 1)
        XCTAssertEqual(island.panelFrame.maxY, card.maxY)
        XCTAssertEqual(island.panelFrame.height, card.height + NoticeView.height)
        XCTAssertGreaterThanOrEqual(island.maxSize.height, island.panelFrame.height)

        // The cross goes away under the pointer, and the Card stays.
        pointer = CGPoint(x: card.midX, y: card.minY - 20)
        island.dismissNotice()
        try await Task.sleep(for: .seconds(1.2))
        XCTAssertEqual(island.state, .card)
        XCTAssertEqual(island.panelFrame, card)
        pointer = CGPoint(x: -9999, y: -9999)
        try await Task.sleep(for: .seconds(0.8))
        XCTAssertEqual(island.state, .dot)
    }

    func testANoticeGoesOnWhenTheCardOpensAndCloses() async throws {
        let island = makeIsland()
        island.show(notice(1))
        try await Task.sleep(for: .seconds(1))
        let left = island.notices.timeLeft
        XCTAssertLessThan(left, 4.5)
        island.fileDragEntered()
        XCTAssertEqual(island.state, .card)
        XCTAssertEqual(island.notice?.id, 1)
        XCTAssertEqual(island.panelFrame.height, island.geometry.topInset + island.cardHeight + NoticeView.height)
        island.select(0)
        XCTAssertEqual(island.notice?.id, 1)
        try await Task.sleep(for: .seconds(1.2)) // The pointer is elsewhere, and a notice does not keep the Card open.
        XCTAssertEqual(island.state, .dot)
        XCTAssertEqual(island.notice?.id, 1)
        XCTAssertLessThan(island.notices.timeLeft, left)
        try await Task.sleep(for: .seconds(0.5))
        XCTAssertEqual(island.panelFrame.size, island.geometry.size(for: .dot, cardHeight: 0, hasNotice: true))
    }


    func testClickingAndDismissing() {
        let island = makeIsland()
        var opened: [Int] = []
        island.onOpenNotice = { opened.append($0.id) }
        for id in 1...2 { island.show(notice(id)) }
        island.openNotice()
        XCTAssertEqual(island.notices.current?.id, 2)
        island.dismissNotice()
        XCTAssertEqual(opened, [1])
        XCTAssertEqual(island.state, .dot)
        island.show(notice(4))
        island.removeAllNotices()
        XCTAssertEqual(island.state, .dot)
    }

    func testAClickMeantForThePillDoesNotOpenWhatJustArrived() {
        var pointer = CGPoint.zero
        let island = makeIsland { pointer }
        pointer = CGPoint(x: island.panelFrame.midX, y: island.panelFrame.midY)
        island.show(notice(1))
        island.openNotice()
        XCTAssertEqual(island.notices.current?.id, 1)
    }

    func testTheSampleNeedsNoPermissionAndNeverPilesUp() {
        let source = FakeBanners(), island = makeIsland()
        let notices = Notices(defaults: defaults, source: source) { _ in false }
        notices.onArrival = island.show
        island.onOpenNotice = notices.open
        notices.start()
        for _ in 1...5 { notices.showSample() }
        XCTAssertEqual(island.notices.current, .sample)
        XCTAssertTrue(island.notices.waiting.isEmpty)
        island.openNotice()
        XCTAssertEqual(island.state, .dot)
        XCTAssertEqual(source.opened, 0)

        island.openCard()
        for _ in 1...5 { notices.showSample() }
        XCTAssertEqual(island.state, .card)
        XCTAssertEqual(island.notice, .sample)
        XCTAssertTrue(island.notices.waiting.isEmpty)
        island.removeAllNotices()
        notices.isEnabled = false
        notices.showSample()
        XCTAssertNil(island.notice)
    }

    func testSettingsAreCopiedFromTheSandboxOnce() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).plist")
        defer { try? FileManager.default.removeItem(at: file) }
        let old: NSDictionary = ["restingState": "pill", "showPlaying": false, "NSWindow Frame x": "1 2"]
        try old.write(to: file)
        defaults.set(true, forKey: "showPlaying")
        SettingsMigration.run(from: file, to: defaults)
        XCTAssertEqual(defaults.string(forKey: "restingState"), "pill")
        XCTAssertTrue(defaults.bool(forKey: "showPlaying"), "a newer choice wins")
        XCTAssertNil(defaults.object(forKey: "NSWindow Frame x"))
        defaults.set("dot", forKey: "restingState")
        SettingsMigration.run(from: file, to: defaults)
        XCTAssertEqual(defaults.string(forKey: "restingState"), "dot")
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    }
}

final class LevelTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "dynamacTests.LevelTests")
        defaults.removePersistentDomain(forName: "dynamacTests.LevelTests")
    }

    private final class FakeKeys: MediaKeySource {
        // Without this the implicit main-actor deinit crashes in the Swift runtime back-deployed to macOS 14.
        nonisolated deinit {}
        var press: ((MediaKey.Press) -> Bool)?
        func start(_ onPress: @escaping (MediaKey.Press) -> Bool) { press = onPress }
        func stop() { press = nil }
    }

    private final class FakeSource: LevelSource {
        // Without this the implicit main-actor deinit crashes in the Swift runtime back-deployed to macOS 14.
        nonisolated deinit {}
        var level: LevelChange? = LevelChange(kind: .volume, value: 0.5)
        var changes = 0
        func change(_ key: MediaKey, fine: Bool) -> LevelChange? {
            changes += 1
            return level
        }
    }

    func testReadsOnlyVolumeAndBrightnessKeys() {
        func press(_ key: Int, _ state: Int, _ modifiers: NSEvent.ModifierFlags = []) -> MediaKey.Press? {
            MediaKey.press(subtype: 8, data: key << 16 | state, modifiers: modifiers)
        }
        XCTAssertEqual(press(0, 0xA00), .init(key: .volumeUp, isDown: true))
        XCTAssertEqual(press(1, 0xA01), .init(key: .volumeDown, isDown: true, isRepeat: true))
        XCTAssertEqual(press(7, 0xB00), .init(key: .mute, isDown: false))
        XCTAssertEqual(press(2, 0xA00, [.option, .shift]), .init(key: .brightnessUp, isDown: true, isFine: true))
        XCTAssertEqual(press(3, 0xA00, .capsLock), .init(key: .brightnessDown, isDown: true))
        XCTAssertNil(press(0, 0xA00, .option), "opens System Settings")
        XCTAssertNil(press(2, 0xA00, .control), "is for another display")
        XCTAssertNil(press(16, 0xA00), "play and pause")
        XCTAssertNil(MediaKey.press(subtype: 7, data: 0xA00, modifiers: []), "a mouse button")
    }

    func testSteps() {
        XCTAssertEqual(LevelChange.step(from: 0.5, up: true, fine: false), 0.5625)
        XCTAssertEqual(LevelChange.step(from: 0.52, up: false, fine: false), 0.4375)
        XCTAssertEqual(LevelChange.step(from: 0.5, up: true, fine: true), 0.515625)
        XCTAssertEqual(LevelChange.step(from: 1, up: true, fine: false), 1)
        XCTAssertEqual(LevelChange.step(from: 0.01, up: false, fine: false), 0)
    }

    func testAKeyGoesEitherToDynamacOrToMacOS() {
        let keys = FakeKeys(), source = FakeSource()
        let levels = Levels(defaults: defaults, keys: keys, source: source)
        var shown: [LevelChange] = []
        levels.onChange = { shown.append($0) }
        XCTAssertNil(keys.press, "not without the permission")
        levels.isAllowed = true
        XCTAssertEqual(keys.press?(.init(key: .volumeUp, isDown: true)), true)
        XCTAssertEqual(keys.press?(.init(key: .volumeUp, isDown: false)), true)
        XCTAssertEqual(shown.count, 1)
        XCTAssertEqual(keys.press?(.init(key: .mute, isDown: true)), true)
        XCTAssertEqual(keys.press?(.init(key: .mute, isDown: true, isRepeat: true)), true)
        XCTAssertEqual(source.changes, 2, "a held mute key does not flicker")

        source.level = nil // Such as an HDMI display.
        XCTAssertEqual(keys.press?(.init(key: .brightnessUp, isDown: true)), false)
        XCTAssertEqual(keys.press?(.init(key: .brightnessUp, isDown: false)), false)
        XCTAssertEqual(shown.count, 2)

        levels.isEnabled = false
        XCTAssertNil(keys.press)
        XCTAssertFalse(Levels(defaults: defaults, keys: keys, source: source).isEnabled)
    }

    func testTicksFollowTheLevel() {
        XCTAssertEqual(Ticks.count(in: 87), 15)
        XCTAssertEqual(Ticks.count(in: 0), 0)
        func lit(_ value: Double) -> [Double] { (0..<18).map { Ticks.lit($0, of: 18, value) } }
        XCTAssertEqual(lit(0).reduce(0, +), 0)
        XCTAssertEqual(lit(0.5), Array(repeating: 1, count: 9) + Array(repeating: 0, count: 9))
        XCTAssertEqual(lit(0.0625)[1], 0.125)
        XCTAssertEqual(lit(1).reduce(0, +), 18)
    }

    func testFeedbackOpensAFilledInEmail() throws {
        let text = "Âm lượng + độ sáng & 100%\nDòng hai?"
        let url = Feedback(isIdea: true, text: text).url
        XCTAssertEqual(url.host(), "mail.google.com")
        XCTAssertFalse(url.absoluteString.contains("+"), "Gmail would read it as a space")
        let items = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        let values = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(values["to"], Feedback.address)
        XCTAssertEqual(values["su"], "Dynamac: idea")
        XCTAssertTrue(try XCTUnwrap(values["body"]).hasPrefix(text + "\n\nDynamac "))
        XCTAssertTrue(Feedback(text: " \n").isEmpty)
        let long = Feedback(text: String(repeating: "ộ", count: 5000)).url
        XCTAssertLessThan(long.absoluteString.count, 15000)
    }

    func testTheThemeIsKeptAndStartsAsCoral() {
        func theme() -> Theme { Theme(defaults: defaults) }
        XCTAssertEqual(theme().tint, .coral)
        defaults.set("Blue", forKey: "theme") // As version 1.2 saved it.
        XCTAssertEqual(theme().tint.rgb, [91, 184, 255])
        theme().tint = Theme.Tint(rgb: [10, 200, 180])
        XCTAssertEqual(theme().tint.rgb, [10, 200, 180])
        XCTAssertNil(theme().tint.preset)
        defaults.set("1 2", forKey: "theme")
        XCTAssertEqual(theme().tint, .coral)
        XCTAssertEqual(Theme.Tint.coral.color(0), Color(red: 1, green: 1, blue: 1))
    }

    func testACustomColourIsNeverTooDark() throws {
        for preset in Theme.Tint.presets {
            XCTAssertEqual(try XCTUnwrap(Theme.Tint(NSColor(preset.tint.color))).preset, preset.name)
        }
        for dark in [NSColor.black, NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1), NSColor(srgbRed: 0.3, green: 0, blue: 0, alpha: 1)] {
            let rgb = try XCTUnwrap(Theme.Tint(dark)).rgb
            XCTAssertGreaterThan(0.2126 * rgb[0] + 0.7152 * rgb[1] + 0.0722 * rgb[2], 80, "\(rgb)")
        }
    }

    func testTheIslandShowsALevelAndNeverClosesTheTab() async throws {
        let island = Island(modules: [Playing(), Shelf()], defaults: defaults) { .zero }
        let dot = island.panelFrame
        island.show(LevelChange(kind: .volume, value: 0.5))
        XCTAssertTrue(island.hasLevel)
        XCTAssertEqual(island.state, .dot)
        XCTAssertEqual(island.panelFrame.size, island.geometry.size(for: .pill, cardHeight: 0))
        try await Task.sleep(for: .seconds(1))
        island.show(LevelChange(kind: .volume, value: 0.5625))
        try await Task.sleep(for: .seconds(1))
        XCTAssertTrue(island.hasLevel, "counts from the last key")
        try await Task.sleep(for: .seconds(1.2))
        XCTAssertFalse(island.hasLevel)
        XCTAssertEqual(island.panelFrame, dot)

        island.openCard()
        island.select(1)
        island.show(LevelChange(kind: .brightness, value: 1))
        XCTAssertEqual(island.state, .card)
        XCTAssertEqual(island.selectedIndex, 1)
        XCTAssertEqual(island.panelFrame.height,
                       island.geometry.topInset + island.cardHeight + LevelRow.height, accuracy: 0.5)
    }
}

final class UpdateTests: XCTestCase {
    func testOnlyAHigherVersionIsNewer() {
        XCTAssertTrue(Update.isNewer("1.10", than: "1.9"))
        XCTAssertTrue(Update.isNewer("1.2.1", than: "1.2"))
        XCTAssertFalse(Update.isNewer("1.2", than: "1.2"))
        XCTAssertFalse(Update.isNewer("1.1", than: "1.2"))
        for odd in ["", "2", "9.9/../../x", "9.9 ", "v9.9", "9.9-beta"] {
            XCTAssertFalse(Update.isNewer(odd, than: "1.2"), odd)
        }
    }

    func testAnAppOfSomeoneElseIsRefused() throws {
        func requirement(_ text: String) throws -> SecRequirement {
            var requirement: SecRequirement?
            SecRequirementCreateWithString(text as CFString, [], &requirement)
            return try XCTUnwrap(requirement)
        }
        let app = URL(filePath: "/System/Applications/Calculator.app")
        XCTAssertNoThrow(try Update.verify(app, requirement: requirement("anchor apple")))
        XCTAssertThrowsError(try Update.verify(app, requirement: requirement(
            "identifier \"finn.dynamac\" and certificate leaf = H\"e3c0199461f0fff22351c1bbf248357086e1e3c9\"")))
        XCTAssertThrowsError(try Update.verify(URL(filePath: "/nowhere.app"), requirement: requirement("anchor apple")))
        XCTAssertNil(Update.ownRequirement, "a build without a certificate never updates itself")
    }
}

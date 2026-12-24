import Foundation

enum IslandState {
    case dot, pill, card
}

/// Decides when the Island moves between Dot, Pill and Card. Holds no timers, so it can be tested.
struct IslandMachine: Equatable {
    nonisolated static let closeDelay: TimeInterval = 0.4

    private(set) var state: IslandState
    private(set) var resting: IslandState
    private var outsideSince: TimeInterval?

    init(resting: IslandState) {
        self.resting = resting
        state = resting
    }

    mutating func hover() {
        outsideSince = nil
        if state == .dot { state = .pill }
    }

    mutating func open() {
        outsideSince = nil
        state = .card
    }

    mutating func close() {
        outsideSince = nil
        state = resting
    }

    mutating func setResting(_ newValue: IslandState) {
        resting = newValue
        if state != .card { state = newValue }
    }

    /// Called repeatedly while the Island is open. `held` keeps it open, e.g. during a scrub or a drag out.
    mutating func tick(pointerInside: Bool, held: Bool, now: TimeInterval) {
        guard state != resting, !pointerInside, !held else {
            outsideSince = nil
            return
        }
        let since = outsideSince ?? now
        outsideSince = since
        if now - since >= Self.closeDelay { close() }
    }
}

import SwiftUI

/// One capability shown in the Island. The Island knows nothing else about its Modules.
protocol Module: AnyObject {
    var title: String { get }
    /// SF Symbol for the tab.
    var symbol: String { get }
    /// True when the Module may take the Pill. The first Module that wants it gets it.
    var wantsPill: Bool { get }
    /// Height of `card`, which sits under the switcher row.
    var cardHeight: CGFloat { get }
    /// The mark in the Dot.
    var dot: AnyView { get }
    /// One line for the Pill, also read by VoiceOver.
    var pillText: String { get }
    var pill: AnyView { get }
    var card: AnyView { get }
    /// Shown at the right end of the switcher row.
    var cardAccessory: AnyView { get }
}

extension Module {
    var dot: AnyView { AnyView(DotMark()) }
    var cardAccessory: AnyView { AnyView(EmptyView()) }
}

struct DotMark: View {
    var body: some View { Circle().fill(.accent).frame(width: 6, height: 6) }
}

/// A Module that takes files dropped on the Island.
protocol FileReceiver: Module {
    var isTargeted: Bool { get set }
    func add(_ urls: [URL])
}

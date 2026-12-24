import SwiftUI

/// The days a month view shows. Always 6 weeks, so the Card keeps its height from month to month.
struct MonthGrid {
    /// The first day of the month.
    let month: Date
    let days: [Date]

    /// The month `offset` months away from the one `date` is in.
    init(around date: Date, offset: Int = 0, calendar: Calendar) {
        let start = calendar.dateInterval(of: .month, for: date)!.start
        month = calendar.date(byAdding: .month, value: offset, to: start)!
        let leading = (calendar.component(.weekday, from: month) - calendar.firstWeekday + 7) % 7
        days = (0..<42).map { [month] in calendar.date(byAdding: .day, value: $0 - leading, to: month)! }
    }
}

/// The Module for the month and its dates. Named so because Foundation has a Calendar.
@Observable
final class CalendarModule: Module {
    private(set) var today = Date.now

    init() {
        let changes: [(NotificationCenter, Notification.Name)] = [
            (.default, .NSCalendarDayChanged), (.default, .NSSystemTimeZoneDidChange),
            (.default, .NSSystemClockDidChange), (.default, NSLocale.currentLocaleDidChangeNotification),
            (NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification),
        ]
        for (center, name) in changes {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.today = .now }
            }
        }
    }

    // Without this the implicit main-actor deinit crashes in the Swift runtime back-deployed to macOS 14.
    nonisolated deinit {}

    // MARK: Module

    let title = "Calendar"
    let symbol = "calendar"
    let cardHeight: CGFloat = 204

    /// There is always a date to show.
    var wantsPill: Bool { true }
    var pillText: String { today.formatted(.dateTime.weekday(.wide).day().month(.wide)) }

    var pill: AnyView {
        AnyView(HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(.accent)
            Text(pillText).frame(maxWidth: .infinity, alignment: .leading)
        })
    }

    var card: AnyView { AnyView(CalendarCard(calendar: self)) }
}

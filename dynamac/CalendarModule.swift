import SwiftUI

/// The days of one month, and where they go in a grid of weeks.
struct MonthGrid {
    /// The first day of the month.
    let month: Date
    let days: [Date]
    /// Empty places before the first day.
    let leading: Int
    var weeks: Int { (leading + days.count + 6) / 7 }

    /// The month `offset` months away from the one `date` is in.
    init(around date: Date, offset: Int = 0, calendar: Calendar) {
        let start = calendar.dateInterval(of: .month, for: date)!.start
        month = calendar.date(byAdding: .month, value: offset, to: start)!
        leading = (calendar.component(.weekday, from: month) - calendar.firstWeekday + 7) % 7
        days = calendar.range(of: .day, in: .month, for: month)!.map { [month] in
            calendar.date(byAdding: .day, value: $0 - 1, to: month)!
        }
    }
}

/// The Module for the month and its dates. Named so because Foundation has a Calendar.
@Observable
final class CalendarModule: Module {
    private(set) var today = Date.now

    let enabledKey = "showCalendar"
    var isEnabled = true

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
    let cardHeight: CGFloat = 210

    /// There is always a date to show.
    var wantsPill: Bool { true }
    var pillText: String { today.formatted(.dateTime.weekday(.wide).day().month(.wide)) }

    var pill: AnyView {
        AnyView(HStack(spacing: 8) {
            Image(systemName: symbol).foregroundStyle(.accent)
            Text(pillText).frame(maxWidth: .infinity, alignment: .leading)
        })
    }

    var card: AnyView { AnyView(CalendarCard(calendar: self)) }
}

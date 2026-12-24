import SwiftUI

struct CalendarCard: View {
    let calendar: CalendarModule
    /// Months away from the current one. The view is new each time the tab opens, so it starts there.
    @State private var offset = 0

    var body: some View {
        let system = Calendar.current
        let grid = MonthGrid(around: calendar.today, offset: offset, calendar: system)
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Text(grid.month.formatted(.dateTime.month(.wide).year()))
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.leading, 8)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if offset != 0 {
                    Button("Today") { offset = 0 }.buttonStyle(CapsuleButtonStyle())
                }
                monthButton("chevron.left", "Previous month", by: -1)
                monthButton("chevron.right", "Next month", by: 1)
            }
            .frame(height: 26)
            .padding(.bottom, 4)

            // One drawing: 49 separate texts take long enough to build to drop frames when the tab opens.
            Canvas { context, size in
                let column = size.width / 7
                func center(_ index: Int, y: CGFloat) -> CGPoint {
                    CGPoint(x: (CGFloat(index % 7) + 0.5) * column, y: y)
                }
                for index in 0..<7 {
                    let name = system.shortStandaloneWeekdaySymbols[(index + system.firstWeekday - 1) % 7]
                    context.draw(Text(name).font(.system(size: 10, weight: .medium)).foregroundStyle(.secondaryText),
                                 at: center(index, y: 8))
                }
                for (index, date) in grid.days.enumerated() {
                    let point = center(index, y: 28 + CGFloat(index / 7) * 24)
                    if system.isDate(date, inSameDayAs: calendar.today) {
                        context.fill(Path(ellipseIn: CGRect(x: point.x - 11, y: point.y - 11, width: 22, height: 22)),
                                     with: .color(.accent))
                    }
                    context.draw(day(date, in: grid, system), at: point)
                }
            }
            .frame(height: 160)
            .accessibilityChildren {
                ForEach(grid.days.filter { isInMonth($0, grid, system) }, id: \.self) { date in
                    Text(date.formatted(date: .complete, time: .omitted)
                        + (system.isDate(date, inSameDayAs: calendar.today) ? ", today" : ""))
                }
            }
        }
    }

    private func isInMonth(_ date: Date, _ grid: MonthGrid, _ system: Calendar) -> Bool {
        system.isDate(date, equalTo: grid.month, toGranularity: .month)
    }

    private func day(_ date: Date, in grid: MonthGrid, _ system: Calendar) -> Text {
        let isToday = system.isDate(date, inSameDayAs: calendar.today)
        let opacity = !isInMonth(date, grid, system) ? 0.4 : system.isDateInWeekend(date) ? 0.75 : 1
        return Text(verbatim: "\(system.component(.day, from: date))")
            .font(.system(size: 12, weight: isToday ? .bold : .medium).monospacedDigit())
            .foregroundStyle(isToday ? .onAccent : .white.opacity(opacity))
    }

    private func monthButton(_ symbol: String, _ label: String, by months: Int) -> some View {
        HoverHighlight {
            Button { offset += months } label: {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 26, height: 26)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
        }
    }
}

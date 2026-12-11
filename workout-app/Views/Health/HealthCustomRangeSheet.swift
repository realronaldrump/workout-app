import SwiftUI

struct HealthCustomRangeSheet: View {
    @Binding var range: DateInterval
    let earliestSelectableDate: Date?
    let onApply: () -> Void

    init(
        range: Binding<DateInterval>,
        earliestSelectableDate: Date? = nil,
        onApply: @escaping () -> Void
    ) {
        _range = range
        self.earliestSelectableDate = earliestSelectableDate
        self.onApply = onApply
    }

    var body: some View {
        CalendarRangeEditor(
            title: "Custom range",
            start: range.start,
            end: range.end,
            earliest: earliestSelectableDate,
            latest: Date()
        ) { start, lastDay in
            let end = Calendar.current.date(bySettingHour: 23, minute: 59, second: 59, of: lastDay) ?? lastDay
            range = DateInterval(start: start, end: end)
            onApply()
        }
    }
}

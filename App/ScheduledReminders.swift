import EventKit
import Foundation

/// EventKit exposes only the first unfinished occurrence of a repeating reminder.
/// Display its scheduled date and expand its recurrence inside the visible cache ranges.
enum ScheduledReminders {
    static func items(
        from reminders: [EKReminder],
        ranges: [ClosedRange<CalendarDay>],
        local: Calendar
    ) -> [CalendarDay: [AgendaEvent]] {
        var byDay: [CalendarDay: [AgendaEvent]] = [:]
        for reminder in reminders {
            guard let due = reminder.dueDateComponents else { continue }
            let allDay = due.hour == nil && due.minute == nil && due.second == nil
            let dates = occurrences(
                for: due, rules: reminder.isCompleted ? [] : (reminder.recurrenceRules ?? []),
                ranges: ranges, local: local
            )
            for date in dates {
                let day = CalendarDay(date, in: local)
                byDay[day, default: []].append(AgendaEvent(reminder: reminder, date: date, allDay: allDay))
            }
        }
        return byDay
    }

    static func occurrences(
        for due: DateComponents,
        rules: [EKRecurrenceRule],
        ranges: [ClosedRange<CalendarDay>],
        local: Calendar
    ) -> Set<Date> {
        guard due.year != nil, due.month != nil, due.day != nil else { return [] }
        let allDay = due.hour == nil && due.minute == nil && due.second == nil
        var calendar = local
        if !allDay, let timeZone = due.timeZone { calendar.timeZone = timeZone }
        var components = due
        components.calendar = calendar
        components.timeZone = calendar.timeZone
        guard let start = calendar.date(from: components) else { return [] }

        var dates: Set<Date> = []
        for range in ranges {
            let interval = range.lowerBound.start(in: local)..<range.upperBound.addingDays(1).start(in: local)
            if interval.contains(start) { dates.insert(start) }
            guard start < interval.upperBound else { continue }
            if #available(macOS 15, iOS 18, *) {
                for rule in rules {
                    guard let recurrence = recurrence(from: rule, calendar: calendar) else { continue }
                    for date in recurrence.recurrences(of: start, in: interval) where date >= start && interval.contains(date) {
                        dates.insert(date)
                    }
                }
            }
        }
        return dates
    }

    @available(macOS 15, iOS 18, *)
    private static func recurrence(from rule: EKRecurrenceRule, calendar: Calendar) -> Calendar.RecurrenceRule? {
        typealias Recurrence = Calendar.RecurrenceRule
        let frequency: Recurrence.Frequency
        switch rule.frequency {
        case .daily: frequency = .daily
        case .weekly: frequency = .weekly
        case .monthly: frequency = .monthly
        case .yearly: frequency = .yearly
        @unknown default: return nil
        }

        var calendar = calendar
        if (1...7).contains(rule.firstDayOfTheWeek) { calendar.firstWeekday = rule.firstDayOfTheWeek }
        let names: [Locale.Weekday] = [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday]
        let weekdays: [Recurrence.Weekday] = (rule.daysOfTheWeek ?? []).compactMap { day in
            let index = day.dayOfTheWeek.rawValue - 1
            guard names.indices.contains(index) else { return nil }
            return day.weekNumber == 0 ? .every(names[index]) : .nth(day.weekNumber, names[index])
        }
        let end: Recurrence.End
        if let date = rule.recurrenceEnd?.endDate {
            end = .afterDate(date)
        } else if let count = rule.recurrenceEnd?.occurrenceCount, count > 0 {
            end = .afterOccurrences(count)
        } else {
            end = .never
        }

        return Recurrence(
            calendar: calendar, frequency: frequency, interval: max(1, rule.interval), end: end,
            matchingPolicy: .strict,
            months: (rule.monthsOfTheYear ?? []).map { .init($0.intValue) },
            daysOfTheYear: (rule.daysOfTheYear ?? []).map(\.intValue),
            daysOfTheMonth: (rule.daysOfTheMonth ?? []).map(\.intValue),
            weeks: (rule.weeksOfTheYear ?? []).map(\.intValue),
            weekdays: weekdays,
            setPositions: (rule.setPositions ?? []).map(\.intValue)
        )
    }
}

import CoreGraphics
import EventKit
import Foundation
import Observation
import WidgetKit

struct AgendaEvent: Identifiable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let allDay: Bool
    let calendarTitle: String
    let color: ScheduleColor
    let isReminder: Bool
    let isCompleted: Bool

    init(_ event: EKEvent) {
        id = "\(event.calendarItemIdentifier):\(event.startDate.timeIntervalSinceReferenceDate)"
        title = event.title?.isEmpty == false ? event.title : "无标题日程"
        start = event.startDate
        end = event.endDate
        allDay = event.isAllDay
        calendarTitle = event.calendar.title
        color = ScheduleColor(event.calendar.cgColor)
        isReminder = false
        isCompleted = false
    }

    init(reminder: EKReminder, date: Date, allDay: Bool) {
        id = "reminder:\(reminder.calendarItemIdentifier):\(date.timeIntervalSinceReferenceDate)"
        title = reminder.title?.isEmpty == false ? reminder.title : "无标题提醒事项"
        start = date
        end = date
        self.allDay = allDay
        calendarTitle = reminder.calendar?.title ?? "提醒事项"
        color = ScheduleColor(reminder.calendar?.cgColor)
        isReminder = true
        isCompleted = reminder.isCompleted
    }

    static func ordered(_ lhs: Self, _ rhs: Self) -> Bool {
        if lhs.allDay != rhs.allDay { return lhs.allDay }
        return (lhs.start, lhs.end, lhs.id) < (rhs.start, rhs.end, rhs.id)
    }

    func timeLabel(on date: CalendarDay) -> String {
        if allDay { return "全天" }
        if isReminder { return Self.clock(start) }
        let calendar = CalendarDay.gregorian()
        let startOfDay = date.start(in: calendar)
        let endOfDay = date.addingDays(1).start(in: calendar)
        let startLabel = start < startOfDay ? "00:00" : Self.clock(start)
        let endLabel = end >= endOfDay ? "24:00" : Self.clock(end)
        return "\(startLabel)–\(endLabel)"
    }

    private static func clock(_ date: Date) -> String {
        let components = CalendarDay.gregorian().dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", components.hour!, components.minute!)
    }
}

private extension ScheduleColor {
    init(_ color: CGColor?) {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let components = color?.converted(to: space, intent: .defaultIntent, options: nil)?.components,
              components.count >= 3 else {
            self = .fallback
            return
        }
        func component(_ value: CGFloat) -> UInt8 {
            UInt8((min(1, max(0, value)) * 255).rounded())
        }
        self.init(red: component(components[0]), green: component(components[1]), blue: component(components[2]))
    }
}

@MainActor
@Observable
final class SystemCalendar {
    enum Access: Equatable {
        case available, requestable, restricted
    }

    struct Source: Identifiable {
        let id: String
        let title: String
        let account: String
        let color: ScheduleColor
    }

    private struct DaySchedule {
        let events: [AgendaEvent]
        let dots: [ScheduleColor]
    }

    private let store = EKEventStore()
    private let selectedCalendarsKey = "selectedCalendarIDs"
    private var selectedIDs: Set<String>?
    private var activeIDs: Set<String> = []
    private var eventsByDay: [CalendarDay: [AgendaEvent]] = [:]
    private var remindersByDay: [CalendarDay: [AgendaEvent]] = [:]
    private var scheduleByDay: [CalendarDay: DaySchedule] = [:]
    private var reminderFetch: Any?
    private var reminderFetchID = UUID()
    private var cachedDays: ClosedRange<CalendarDay>?
    private var extraMonth: CalendarDay?

    private(set) var sources: [Source] = []
    private(set) var access: Access = .requestable
    private(set) var isRequesting = false
    private(set) var reminderAccess: Access = .requestable
    private(set) var isRequestingReminders = false
    private(set) var isLoadingReminders = false

    init() {
        if let ids = UserDefaults.standard.stringArray(forKey: selectedCalendarsKey) {
            selectedIDs = Set(ids)
        }
    }

    func requestAccess(showing date: CalendarDay) async {
        guard access == .requestable, !isRequesting else { return }
        isRequesting = true
        defer { isRequesting = false }
        do {
            _ = try await store.requestFullAccessToEvents()
        } catch {
            NSLog("Muli could not request calendar access: %@", error.localizedDescription)
        }
        refresh(showing: date)
    }

    func requestReminderAccess(showing date: CalendarDay) async {
        guard reminderAccess == .requestable, !isRequestingReminders else { return }
        isRequestingReminders = true
        defer { isRequestingReminders = false }
        do {
            _ = try await store.requestFullAccessToReminders()
        } catch {
            NSLog("Muli could not request reminder access: %@", error.localizedDescription)
        }
        refresh(showing: date)
    }

    private func authorization(for entity: EKEntityType) -> Access {
        switch EKEventStore.authorizationStatus(for: entity) {
        case .fullAccess: .available
        case .notDetermined, .writeOnly: .requestable
        default: .restricted
        }
    }

    func refresh(showing date: CalendarDay, today: CalendarDay = .today) {
        access = authorization(for: .event)
        reminderAccess = authorization(for: .reminder)

        let local = CalendarDay.gregorian()
        let cacheFirst = today.monthStart.addingMonths(-3).monthGridRange.lowerBound
        let cacheLast = today.monthStart.addingMonths(3).monthGridRange.upperBound
        let cacheRange = cacheFirst...cacheLast
        cachedDays = cacheRange
        extraMonth = nil
        var ranges = [cacheRange]
        let visible = date.monthGridRange
        if visible.lowerBound < cacheFirst || visible.upperBound > cacheLast {
            extraMonth = date.monthStart
            if visible.overlaps(cacheRange) {
                ranges = [min(cacheFirst, visible.lowerBound)...max(cacheLast, visible.upperBound)]
            } else {
                ranges.append(visible)
            }
        }

        refreshEvents(in: ranges, local: local)
        refreshReminders(in: ranges, local: local)
        publishSchedule()
    }

    private func refreshEvents(in ranges: [ClosedRange<CalendarDay>], local: Calendar) {
        eventsByDay = [:]
        guard access == .available else {
            sources = []
            activeIDs = []
            return
        }

        let calendars = store.calendars(for: .event)
        sources = calendars.map {
            Source(id: $0.calendarIdentifier, title: $0.title, account: $0.source.title, color: ScheduleColor($0.cgColor))
        }.sorted {
            ($0.account, $0.title, $0.id) < ($1.account, $1.title, $1.id)
        }
        let enabled = calendars.filter { calendar in
            if let selectedIDs { return selectedIDs.contains(calendar.calendarIdentifier) }
            return calendar.type != .subscription
        }
        activeIDs = Set(enabled.map(\.calendarIdentifier))
        guard !enabled.isEmpty else { return }

        for range in ranges {
            eventsByDay.merge(load(from: range.lowerBound, through: range.upperBound,
                                   calendars: enabled, local: local)) { _, visibleEvents in visibleEvents }
        }
    }

    private func refreshReminders(in ranges: [ClosedRange<CalendarDay>], local: Calendar) {
        if let reminderFetch { store.cancelFetchRequest(reminderFetch) }
        reminderFetch = nil
        let fetchID = UUID()
        reminderFetchID = fetchID
        guard reminderAccess == .available else {
            remindersByDay = [:]
            isLoadingReminders = false
            return
        }

        remindersByDay = remindersByDay.filter { day, _ in ranges.contains { $0.contains(day) } }
        isLoadingReminders = true
        let predicate = store.predicateForReminders(in: nil)
        reminderFetch = store.fetchReminders(matching: predicate) { [weak self] reminders in
            let results = ScheduledReminders.items(from: reminders ?? [], ranges: ranges, local: local)
            Task { @MainActor in
                guard let self, self.reminderFetchID == fetchID else { return }
                self.reminderFetch = nil
                self.remindersByDay = results
                self.isLoadingReminders = false
                self.publishSchedule()
            }
        }
    }

    func showMonth(containing date: CalendarDay, today: CalendarDay) {
        guard let cachedDays, date.monthStart != extraMonth else { return }
        let grid = date.monthGridRange
        if !cachedDays.contains(grid.lowerBound) || !cachedDays.contains(grid.upperBound) {
            refresh(showing: date, today: today)
        }
    }

    func events(on date: CalendarDay) -> [AgendaEvent] {
        scheduleByDay[date]?.events ?? []
    }

    func dots(on date: CalendarDay) -> [ScheduleColor] { scheduleByDay[date]?.dots ?? [] }

    func isEnabled(_ source: Source) -> Bool { activeIDs.contains(source.id) }

    func setEnabled(_ enabled: Bool, for source: Source, showing date: CalendarDay) {
        var ids = activeIDs
        if enabled { ids.insert(source.id) } else { ids.remove(source.id) }
        selectedIDs = ids
        UserDefaults.standard.set(ids.sorted(), forKey: selectedCalendarsKey)
        refresh(showing: date)
    }

    private func load(
        from first: CalendarDay,
        through last: CalendarDay,
        calendars: [EKCalendar],
        local: Calendar
    ) -> [CalendarDay: [AgendaEvent]] {
        let rangeStart = first.start(in: local)
        let rangeEnd = last.addingDays(1).start(in: local)
        let predicate = store.predicateForEvents(withStart: rangeStart, end: rangeEnd, calendars: calendars)
        let events = store.events(matching: predicate).map(AgendaEvent.init)

        var byDay: [CalendarDay: [AgendaEvent]] = [:]
        for event in events where event.start < rangeEnd && max(event.end, event.start) >= rangeStart {
            var date = max(first, CalendarDay(event.start, in: local))
            while date <= last {
                let dayStart = date.start(in: local)
                if event.end <= dayStart && event.start < dayStart { break }
                byDay[date, default: []].append(event)
                date = date.addingDays(1)
            }
        }
        return byDay
    }

    private func colors(for events: [AgendaEvent]) -> [ScheduleColor] {
        var colors: [ScheduleColor] = []
        for event in events where !colors.contains(event.color) {
            colors.append(event.color)
            if colors.count == 3 { break }
        }
        return colors
    }

    private func publishSchedule() {
        let days = Set(eventsByDay.keys).union(remindersByDay.keys)
        var schedules: [CalendarDay: DaySchedule] = [:]
        var dots: [String: [ScheduleColor]] = [:]
        for day in days {
            let events = (eventsByDay[day, default: []] + remindersByDay[day, default: []]).sorted(by: AgendaEvent.ordered)
            let colors = colors(for: events)
            schedules[day] = DaySchedule(events: events, dots: colors)
            dots[day.id] = colors
        }
        scheduleByDay = schedules
        guard dots != SharedState.eventDots else { return }
        SharedState.saveEventDots(dots)
        WidgetCenter.shared.reloadTimelines(ofKind: SharedState.widgetKind)
    }
}

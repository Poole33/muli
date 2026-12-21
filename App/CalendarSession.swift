import Foundation
import Observation
import WidgetKit

@MainActor
@Observable
final class CalendarSession {
    var today = CalendarDay.today
    private var selection: CalendarDay?
    var appearance = SharedState.appearance {
        didSet {
            guard appearance != oldValue else { return }
            SharedState.saveAppearance(appearance)
            WidgetCenter.shared.reloadTimelines(ofKind: SharedState.widgetKind)
        }
    }
    var festivalPreferences = SharedState.festivalPreferences {
        didSet {
            guard festivalPreferences != oldValue else { return }
            SharedState.saveFestivalPreferences(festivalPreferences)
            WidgetCenter.shared.reloadTimelines(ofKind: SharedState.widgetKind)
        }
    }
    let systemCalendar = SystemCalendar()
    let holidayUpdates = HolidayUpdates()
    var sheet: Sheet?
    private var calendarRefreshTask: Task<Void, Never>?

    enum Sheet: Identifiable {
        case date(CalendarDay, syncWidget: Bool)
        case settings

        var id: String {
            switch self {
            case .date: "date"
            case .settings: "settings"
            }
        }
    }

    var selected: CalendarDay { selection ?? today }

    func select(_ date: CalendarDay, syncWidget: Bool = false) {
        guard date.isSupported else { return }
        let previousMonth = selected.monthStart
        selection = date == today ? nil : date
        if selected.monthStart != previousMonth {
            systemCalendar.showMonth(containing: selected, today: today)
        }
        if syncWidget { updateWidgetSelection(date) }
    }

    func refreshCalendar() {
        calendarRefreshTask?.cancel()
        calendarRefreshTask = nil
        today = .today
        systemCalendar.refresh(showing: selected, today: today)
    }

    func scheduleCalendarRefresh() {
        calendarRefreshTask?.cancel()
        calendarRefreshTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(150))
            } catch {
                return
            }
            guard let self, !Task.isCancelled else { return }
            self.calendarRefreshTask = nil
            self.refreshCalendar()
        }
    }

    func refreshHolidays() async {
        while !Task.isCancelled {
            await holidayUpdates.refresh(around: CalendarDay(.now, in: CalendarDay.civilCalendar).year)
            do {
                try await Task.sleep(for: .seconds(3_600))
            } catch {
                return
            }
        }
    }

    func open(_ url: URL) {
        guard let route = CalendarRoute(url: url) else { return }
        today = .today
        select(route.date)
        switch route {
        case .day(let date):
            sheet = nil
            updateWidgetSelection(date)
        case .picker(let date):
            sheet = .date(date, syncWidget: true)
        }
    }

    private func updateWidgetSelection(_ date: CalendarDay) {
        SharedState.saveWidgetSelection(date, today: today)
        WidgetCenter.shared.reloadTimelines(ofKind: SharedState.widgetKind)
    }
}

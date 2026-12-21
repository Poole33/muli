import Foundation
import Observation
import WidgetKit

@MainActor
@Observable
final class HolidayUpdates {
    private(set) var schedules = SharedState.holidaySchedules
    private var failedChecks: [Int: Date] = [:]

    func refresh(around year: Int) async {
        for requestedYear in [year, year + 1] where CalendarDay.supportedYears.contains(requestedYear) {
            guard !Task.isCancelled else { return }
            let now = Date.now
            if let checkedAt = schedules[requestedYear]?.checkedAt,
               (0..<86_400).contains(now.timeIntervalSince(checkedAt)) { continue }
            if let failedAt = failedChecks[requestedYear],
               (0..<3_600).contains(now.timeIntervalSince(failedAt)) { continue }

            let previous = schedules[requestedYear]?.days ?? [:]
            let days = await Self.download(year: requestedYear, covering: previous)
            guard !Task.isCancelled else { return }
            guard let days, MainlandHolidays.covers(schedules[requestedYear]?.days ?? [:], with: days) else {
                failedChecks[requestedYear] = .now
                continue
            }

            let changed = schedules[requestedYear]?.days != days
            schedules[requestedYear] = .init(days: days, checkedAt: .now)
            SharedState.saveHolidaySchedules(schedules)
            failedChecks.removeValue(forKey: requestedYear)
            if changed { WidgetCenter.shared.reloadTimelines(ofKind: SharedState.widgetKind) }
        }
    }

    private static func download(
        year: Int, covering previous: [String: MainlandHolidays.Mark]
    ) async -> [String: MainlandHolidays.Mark]? {
        let sources = [
            "https://cdn.jsdelivr.net/gh/NateScarlet/holiday-cn@master",
            "https://raw.githubusercontent.com/NateScarlet/holiday-cn/master",
        ]
        for source in sources {
            guard !Task.isCancelled else { return nil }
            guard let url = URL(string: "\(source)/\(year).json") else { continue }
            let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
            if let (data, response) = try? await URLSession.shared.data(for: request),
               (response as? HTTPURLResponse)?.statusCode == 200,
               let marks = HolidayFeed.marks(from: data, for: year),
               MainlandHolidays.covers(previous, with: marks) {
                return marks
            }
        }
        return nil
    }
}

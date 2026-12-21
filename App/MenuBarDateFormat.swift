#if os(macOS)
import Foundation

struct MenuBarDateFormat {
    static let defaultPattern = "MM月DD日 ddd"

    private enum Token: String, CaseIterable {
        case year = "YYYY", shortYear = "YY"
        case month = "MM", shortMonth = "M"
        case day = "DD", shortDay = "D"
        case longWeekday = "dddd", weekday = "ddd"
        case hour = "HH", shortHour = "H"
        case minute = "mm", shortMinute = "m"
        case second = "ss", shortSecond = "s"

        static let longestFirst = allCases.sorted { $0.rawValue.count > $1.rawValue.count }

        var interval: Calendar.Component {
            switch self {
            case .second, .shortSecond: .second
            case .minute, .shortMinute: .minute
            case .hour, .shortHour: .hour
            default: .day
            }
        }
    }

    private enum Part {
        case token(Token)
        case literal(String)
    }

    private let parts: [Part]
    private let refreshInterval: Calendar.Component

    init(_ pattern: String) {
        let input = pattern.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Self.defaultPattern : pattern
        var remaining = input[...]
        var parts: [Part] = []
        while !remaining.isEmpty {
            if remaining.hasPrefix("\\"), remaining.count > 1 {
                remaining.removeFirst()
                parts.append(.literal(String(remaining.removeFirst())))
            } else if let token = Token.longestFirst.first(where: { remaining.hasPrefix($0.rawValue) }) {
                parts.append(.token(token))
                remaining.removeFirst(token.rawValue.count)
            } else {
                parts.append(.literal(String(remaining.removeFirst())))
            }
        }
        self.parts = parts
        let intervals = parts.compactMap { part -> Calendar.Component? in
            if case .token(let token) = part { return token.interval }
            return nil
        }
        refreshInterval = [Calendar.Component.second, .minute, .hour, .day].first { intervals.contains($0) } ?? .day
    }

    func string(from date: Date, calendar: Calendar = CalendarDay.gregorian()) -> String {
        let components = calendar.dateComponents([.year, .month, .day, .weekday, .hour, .minute, .second], from: date)
        let weekday = ["日", "一", "二", "三", "四", "五", "六"][components.weekday! - 1]
        func padded(_ value: Int) -> String { String(format: "%02d", value) }
        return parts.map { part in
            switch part {
            case .literal(let text): text
            case .token(let token):
                switch token {
                case .year: String(format: "%04d", components.year!)
                case .shortYear: padded(components.year! % 100)
                case .month: padded(components.month!)
                case .shortMonth: String(components.month!)
                case .day: padded(components.day!)
                case .shortDay: String(components.day!)
                case .longWeekday: "星期" + weekday
                case .weekday: "周" + weekday
                case .hour: padded(components.hour!)
                case .shortHour: String(components.hour!)
                case .minute: padded(components.minute!)
                case .shortMinute: String(components.minute!)
                case .second: padded(components.second!)
                case .shortSecond: String(components.second!)
                }
            }
        }.joined()
    }

    func nextRefresh(after date: Date, calendar: Calendar = CalendarDay.gregorian()) -> Date {
        calendar.dateInterval(of: refreshInterval, for: date)?.end ?? date.addingTimeInterval(1)
    }
}
#endif

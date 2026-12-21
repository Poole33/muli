import Foundation

enum MainlandHolidays {
    enum Mark: Codable, Equatable, Sendable {
        case rest(String)
        case work

        var isRest: Bool {
            if case .rest = self { return true }
            return false
        }

        var badge: String {
            switch self {
            case .rest: "休"
            case .work: "班"
            }
        }

        var detail: String {
            switch self {
            case .rest(let holiday): "\(holiday)假期"
            case .work: "调休上班"
            }
        }
    }

    struct DownloadedSchedule: Codable {
        let days: [String: Mark]
        let checkedAt: Date
    }

    typealias DownloadedSchedules = [Int: DownloadedSchedule]

    // 国办发明电〔2025〕7号和〔2026〕10号。工作日使用 MMDD。
    private static let schedules = [
        2026: schedule(in: 2026,
            holidays: [
                (1, 1...3, "元旦"), (2, 15...23, "春节"), (4, 4...6, "清明节"),
                (5, 1...5, "劳动节"), (6, 19...21, "端午节"), (9, 25...27, "中秋节"),
                (10, 1...7, "国庆节"),
            ],
            workDays: [104, 214, 228, 509, 920, 1010]
        ),
        2027: schedule(in: 2027,
            holidays: [
                (1, 1...3, "元旦"), (2, 5...13, "春节"), (4, 3...5, "清明节"),
                (5, 1...5, "劳动节"), (6, 9...9, "端午节"), (9, 15...15, "中秋节"),
                (10, 1...7, "国庆节"),
            ],
            workDays: [131, 214, 508, 926, 1009]
        ),
    ]

    private static func schedule(
        in year: Int, holidays: [(month: Int, days: ClosedRange<Int>, name: String)], workDays: [Int]
    ) -> [String: Mark] {
        var marks: [String: Mark] = [:]
        for holiday in holidays {
            for day in holiday.days {
                marks[CalendarDay(year, holiday.month, day)!.id] = .rest(holiday.name)
            }
        }
        for day in workDays {
            marks[CalendarDay(year, day / 100, day % 100)!.id] = .work
        }
        return marks
    }

    // A feed is an annual snapshot. Missing entries would otherwise erase existing holidays.
    static func isComplete(_ marks: [String: Mark], for year: Int) -> Bool {
        guard CalendarDay.supportedYears.contains(year) else { return false }
        let builtIn = schedules[year]
        var requiredRestDays = [
            "元旦": 1, "春节": 3, "清明节": 1, "劳动节": 1,
            "端午节": 1, "中秋节": 1, "国庆节": 3,
        ]
        if year >= 2025 {
            requiredRestDays["除夕"] = 1
            requiredRestDays["劳动节"] = 2
        }
        var coveredFestivals: Set<String> = []
        for (key, mark) in marks {
            guard let date = CalendarDay(key),
                  date.year == year || (date.year == year - 1 && date.month == 12) else { return false }
            if case .rest(let name) = mark {
                guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, name.count <= 40 else { return false }
                if date.year == year, builtIn == nil {
                    for festival in DayInformation(date).festivals {
                        guard let count = requiredRestDays[festival],
                              (0..<count).allSatisfy({ marks[date.addingDays($0).id]?.isRest == true }) else { continue }
                        coveredFestivals.insert(festival)
                    }
                }
            }
        }
        if let builtIn {
            return covers(builtIn, with: marks)
        }
        // For years without a built-in notice, require the core dates of each public holiday.
        return Set(requiredRestDays.keys).isSubset(of: coveredFestivals)
    }

    static func covers(_ previous: [String: Mark], with candidate: [String: Mark]) -> Bool {
        previous.allSatisfy { key, mark in candidate[key]?.isRest == mark.isRest }
    }

    static func mark(on date: CalendarDay, using downloaded: DownloadedSchedules = [:]) -> Mark? {
        if date.month == 12, let mark = downloaded[date.year + 1]?.days[date.id] { return mark }
        if let schedule = downloaded[date.year] { return schedule.days[date.id] }
        return schedules[date.year]?[date.id]
    }
}

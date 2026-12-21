import Foundation

@main
struct RegressionTests {
    static func main() throws {
        testCalendar()
        try testHolidayFeed()
        testDateFormat()
        testRoutes()
        print("All Muli regression tests passed.")
    }

    private static func testCalendar() {
        let correctedMonths = [
            (first: CalendarDay(2057, 9, 28)!, month: 9, nextMonth: 10),
            (first: CalendarDay(2097, 8, 7)!, month: 7, nextMonth: 8),
        ]
        for (first, month, nextMonth) in correctedMonths {
            for offset in 0..<30 {
                let lunar = LunarDate(first.addingDays(offset))
                precondition(lunar.month == month && lunar.day == offset + 1 && !lunar.isLeapMonth)
            }
            let previous = LunarDate(first.addingDays(-1))
            let next = LunarDate(first.addingDays(30))
            precondition(previous.month == month - 1 && previous.day == 29)
            precondition(next.month == nextMonth && next.day == 1)
        }
        precondition(DayInformation(CalendarDay(2057, 10, 6)!).festivals.contains("重阳节"))
        precondition(DayInformation(CalendarDay(2097, 8, 13)!).festivals.contains("七夕"))
        precondition(CalendarDay(2024, 2, 29) != nil)
        precondition(CalendarDay(2100, 2, 29) == nil)

        var checkedDates = 0
        for year in CalendarDay.supportedYears {
            var solarTerms = 0
            for month in 1...12 {
                let first = CalendarDay(year, month, 1)!
                let grid = first.monthGrid()
                precondition(grid.count == 42 && grid.first?.weekday == 2 && grid.contains(first))
                precondition(first.monthGridRange.lowerBound == grid.first && first.monthGridRange.upperBound == grid.last)
                for (previous, next) in zip(grid, grid.dropFirst()) {
                    precondition(previous.addingDays(1) == next)
                }
                for date in grid {
                    let info = DayInformation(date)
                    precondition((1...12).contains(info.lunar.month) && (1...30).contains(info.lunar.day), date.id)
                    precondition(!info.caption.isEmpty && !info.lunar.detail.isEmpty, date.id)
                }
                for day in 1...CalendarDay.daysInMonth(year: year, month: month) {
                    let date = CalendarDay(year, month, day)!
                    precondition(CalendarDay(date.id) == date)
                    if SolarTerms.name(on: date) != nil { solarTerms += 1 }
                    checkedDates += 1
                }
            }
            precondition(solarTerms == 24, "Missing solar terms in \(year)")
        }
        precondition(checkedDates == 73_049)
        print("PASS calendar: \(checkedDates) dates, 2,400 grids, lunar corrections and solar terms")
    }

    private static func testHolidayFeed() throws {
        let complete2026 = builtInMarks(for: 2026)
        let complete2027 = builtInMarks(for: 2027)
        precondition(complete2026.count == 39 && complete2027.count == 34)
        for (year, marks) in [(2026, complete2026), (2027, complete2027)] {
            let data = try feed(for: year, marks: marks)
            let decoded = HolidayFeed.marks(from: data, for: year)
            precondition(decoded != nil && decoded?.count == marks.count)
            for (key, mark) in marks {
                precondition(decoded?[key]?.isRest == mark.isRest)
            }
        }

        let partial = try feed(for: 2027, marks: ["2027-01-01": .rest("元旦")])
        precondition(HolidayFeed.marks(from: partial, for: 2027) == nil)
        for key in ["2027-02-05", "2027-01-31"] {
            var truncated = complete2027
            truncated.removeValue(forKey: key)
            let data = try feed(for: 2027, marks: truncated)
            precondition(HolidayFeed.marks(from: data, for: 2027) == nil)
            precondition(!MainlandHolidays.isComplete(truncated, for: 2027))
        }
        var wrongMark = complete2027
        wrongMark["2027-02-05"] = .work
        precondition(!MainlandHolidays.isComplete(wrongMark, for: 2027))
        var crossYear = complete2027
        crossYear["2026-12-31"] = .rest("元旦")
        precondition(MainlandHolidays.isComplete(crossYear, for: 2027))
        precondition(!MainlandHolidays.covers(crossYear, with: complete2027))
        precondition(MainlandHolidays.covers(complete2027, with: crossYear))
        let downloaded = [2027: MainlandHolidays.DownloadedSchedule(days: crossYear, checkedAt: .now)]
        precondition(MainlandHolidays.mark(on: CalendarDay(2026, 12, 31)!, using: downloaded) == .rest("元旦"))

        let future: [String: MainlandHolidays.Mark] = [
            "2028-01-01": .rest("元旦"),
            "2028-01-25": .rest("春节"), "2028-01-26": .rest("春节"),
            "2028-01-27": .rest("春节"), "2028-01-28": .rest("春节"),
            "2028-04-04": .rest("清明节"),
            "2028-05-01": .rest("劳动节"), "2028-05-02": .rest("劳动节"),
            "2028-05-28": .rest("端午节"),
            "2028-10-01": .rest("国庆节"), "2028-10-02": .rest("国庆节"),
            "2028-10-03": .rest("国庆节、中秋节"),
        ]
        precondition(MainlandHolidays.isComplete(future, for: 2028))
        var incompleteFuture = future
        incompleteFuture.removeValue(forKey: "2028-01-27")
        precondition(!MainlandHolidays.isComplete(incompleteFuture, for: 2028))
        let invalidSource = try feed(for: 2027, marks: complete2027, paper: "https://example.com/notice")
        precondition(HolidayFeed.marks(from: invalidSource, for: 2027) == nil)
        print("PASS holidays: full feeds, truncated feeds, cached snapshots and cross-year dates")
    }

    private static func builtInMarks(for year: Int) -> [String: MainlandHolidays.Mark] {
        var marks: [String: MainlandHolidays.Mark] = [:]
        for month in 1...12 {
            for day in 1...CalendarDay.daysInMonth(year: year, month: month) {
                let date = CalendarDay(year, month, day)!
                if let mark = MainlandHolidays.mark(on: date) { marks[date.id] = mark }
            }
        }
        return marks
    }

    private static func feed(
        for year: Int, marks: [String: MainlandHolidays.Mark], paper: String = "https://www.gov.cn/notice"
    ) throws -> Data {
        let days = marks.map { key, mark -> [String: Any] in
            let name: String
            switch mark {
            case .rest(let holiday): name = holiday
            case .work: name = "调休"
            }
            return ["date": key, "name": name, "isOffDay": mark.isRest]
        }
        return try JSONSerialization.data(withJSONObject: ["year": year, "papers": [paper], "days": days])
    }

    private static func testDateFormat() {
        let calendar = CalendarDay.civilCalendar
        let date = calendar.date(from: DateComponents(year: 2026, month: 1, day: 2, hour: 9, minute: 4, second: 5))!
        let full = MenuBarDateFormat("YYYY/YY MM/M DD/D ddd dddd HH/H mm/m ss/s")
        precondition(full.string(from: date, calendar: calendar) == "2026/26 01/1 02/2 周五 星期五 09/9 04/4 05/5")
        precondition(full.nextRefresh(after: date, calendar: calendar) == date.addingTimeInterval(1))
        let minutes = MenuBarDateFormat("HH:mm")
        precondition(minutes.nextRefresh(after: date, calendar: calendar) == date.addingTimeInterval(55))
        let escaped = MenuBarDateFormat(#"\M MM \s"#)
        precondition(escaped.string(from: date, calendar: calendar) == "M 01 s")
        precondition(escaped.nextRefresh(after: date, calendar: calendar) == calendar.startOfDay(for: date.addingTimeInterval(86_400)))
        precondition(MenuBarDateFormat("  ").string(from: date, calendar: calendar) == "01月02日 周五")
        print("PASS menu bar date format and refresh intervals")
    }

    private static func testRoutes() {
        let day = CalendarDay(2026, 12, 21)!
        for route in [CalendarRoute.day(day), CalendarRoute.picker(day)] {
            precondition(CalendarRoute(url: route.url)?.date == day)
        }
        precondition(CalendarRoute(url: URL(string: "muli://day/2026-02-30")!) == nil)
        precondition(CalendarRoute(url: URL(string: "muli://day/2101-01-01")!) == nil)
        print("PASS widget date routes")
    }
}

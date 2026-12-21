import Foundation

struct LunarDate {
    let month: Int
    let day: Int
    let isLeapMonth: Bool
    let yearName: String

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .chinese)
        calendar.timeZone = CalendarDay.chinaTimeZone
        return calendar
    }()

    private static let stems = Array("甲乙丙丁戊己庚辛壬癸")
    private static let branches = Array("子丑寅卯辰巳午未申酉戌亥")
    private static let months = ["正月", "二月", "三月", "四月", "五月", "六月", "七月", "八月", "九月", "十月", "冬月", "腊月"]
    private static let days = [
        "初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十",
        "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十",
        "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十",
    ]

    init(_ date: CalendarDay) {
        let parts = Self.calendar.dateComponents([.year, .month, .day], from: date.start(in: CalendarDay.civilCalendar) + 43_200)
        if let correction = Self.correctedMonthAndDay(on: date) {
            month = correction.month
            day = correction.day
            isLeapMonth = false
        } else {
            month = parts.month ?? 0
            day = parts.day ?? 0
            isLeapMonth = parts.isLeapMonth == true
        }
        let cycle = (parts.year ?? 0) - 1
        if (0..<60).contains(cycle) {
            yearName = "\(Self.stems[cycle % 10])\(Self.branches[cycle % 12])年"
        } else {
            yearName = "未知年"
        }
    }

    // Foundation may return day 0 and shift the rest of these lunar months by a day.
    // Use the Hong Kong Observatory conversion tables for both months.
    // https://www.hko.gov.hk/en/gts/time/calendar/pdf/files/2057e.pdf
    // https://www.hko.gov.hk/en/gts/time/calendar/pdf/files/2097e.pdf
    private static func correctedMonthAndDay(on date: CalendarDay) -> (month: Int, day: Int)? {
        switch (date.year, date.month, date.day) {
        case (2057, 9, 28...30): (9, date.day - 27)
        case (2057, 10, 1...27): (9, date.day + 3)
        case (2097, 8, 7...31): (7, date.day - 6)
        case (2097, 9, 1...5): (7, date.day + 25)
        default: nil
        }
    }

    var monthName: String {
        guard (1...12).contains(month) else { return "未知月" }
        return (isLeapMonth ? "闰" : "") + Self.months[month - 1]
    }

    var dayName: String {
        guard (1...30).contains(day) else { return "未知日" }
        return Self.days[day - 1]
    }
    var header: String { "\(yearName) · \(monthName)" }
    var detail: String { "\(header)\(dayName)" }
}

struct DayInformation {
    let lunar: LunarDate
    let festivals: [String]
    let solarTerm: String?
    let holiday: MainlandHolidays.Mark?

    init(_ date: CalendarDay, holidaySchedules: MainlandHolidays.DownloadedSchedules = [:],
         festivalPreferences: FestivalPreferences = FestivalPreferences()) {
        lunar = LunarDate(date)
        solarTerm = SolarTerms.name(on: date)
        var names = Self.traditionalFestivals(on: date, lunar: lunar, solarTerm: solarTerm)
        if festivalPreferences.chineseObservances, let name = FestivalCalendars.chineseObservance(on: date) {
            names.append(name)
        }
        if festivalPreferences.internationalFestivals {
            names.append(contentsOf: FestivalCalendars.internationalFestivals(on: date))
        }
        festivals = names
        holiday = MainlandHolidays.mark(on: date, using: holidaySchedules)
    }

    var caption: String { festivals.first ?? solarTerm ?? (lunar.day == 1 ? lunar.monthName : lunar.dayName) }

    var detailLabels: [String] {
        guard let solarTerm, !(solarTerm == "清明" && festivals.contains("清明节")) else { return festivals }
        return festivals + [solarTerm]
    }

    private static func traditionalFestivals(on date: CalendarDay, lunar: LunarDate, solarTerm: String?) -> [String] {
        var names: [String] = []
        switch (date.month, date.day) {
        case (1, 1): names.append("元旦")
        case (5, 1): names.append("劳动节")
        case (10, 1): names.append("国庆节")
        default: break
        }
        if solarTerm == "清明" { names.append("清明节") }
        if lunar.isLeapMonth { return names }
        switch (lunar.month, lunar.day) {
        case (1, 1): names.append("春节")
        case (1, 15): names.append("元宵节")
        case (5, 5): names.append("端午节")
        case (7, 7): names.append("七夕")
        case (7, 15): names.append("中元节")
        case (8, 15): names.append("中秋节")
        case (9, 9): names.append("重阳节")
        case (12, 8): names.append("腊八节")
        case (12, 29), (12, 30):
            let next = LunarDate(date.addingDays(1))
            if next.month == 1 && next.day == 1 && !next.isLeapMonth { names.append("除夕") }
        default: break
        }
        return names
    }
}

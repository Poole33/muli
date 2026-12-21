import Foundation

struct FestivalPreferences: Codable, Equatable {
    var chineseObservances = true
    var internationalFestivals = true
}

enum FestivalCalendars {
    static func chineseObservance(on date: CalendarDay) -> String? {
        switch (date.month, date.day) {
        case (3, 8): return "妇女节"
        case (3, 12): return "植树节"
        case (5, 4): return "青年节"
        case (6, 1): return "儿童节"
        case (7, 1): return "建党节"
        case (7, 7): return "七七抗战纪念日"
        case (8, 1): return "建军节"
        case (9, 3): return "抗战胜利纪念日"
        case (9, 10): return "教师节"
        case (9, 18): return "九一八纪念日"
        case (9, 30): return "烈士纪念日"
        case (10, 25): return "台湾光复纪念日"
        case (12, 4): return "国家宪法日"
        case (12, 13): return "国家公祭日"
        default: return nil
        }
    }

    static func internationalFestivals(on date: CalendarDay) -> [String] {
        var festivals: [String] = []
        switch (date.month, date.day) {
        case (2, 14): festivals.append("情人节")
        case (4, 1): festivals.append("愚人节")
        case (5, 8...14) where date.weekday == 1: festivals.append("母亲节")
        case (6, 15...21) where date.weekday == 1: festivals.append("父亲节")
        case (10, 31): festivals.append("万圣夜")
        case (11, 1): festivals.append("万圣节")
        case (11, 22...28) where date.weekday == 5: festivals.append("感恩节")
        case (12, 24): festivals.append("平安夜")
        case (12, 25): festivals.append("圣诞节")
        default: break
        }
        if (3...4).contains(date.month), date == easter(in: date.year) {
            festivals.append("复活节")
        }
        return festivals
    }

    // Meeus/Jones/Butcher Gregorian computus for Western Easter.
    private static func easter(in year: Int) -> CalendarDay {
        let goldenNumber = year % 19
        let century = year / 100
        let yearOfCentury = year % 100
        let solarCorrection = (century + 8) / 25
        let lunarCorrection = (century - solarCorrection + 1) / 3
        let epact = (19 * goldenNumber + century - century / 4 - lunarCorrection + 15) % 30
        let weekdayCorrection = (32 + 2 * (century % 4) + 2 * (yearOfCentury / 4) - epact - yearOfCentury % 4) % 7
        let exception = (goldenNumber + 11 * epact + 22 * weekdayCorrection) / 451
        let result = epact + weekdayCorrection - 7 * exception + 114
        return CalendarDay(year, result / 31, result % 31 + 1)!
    }
}

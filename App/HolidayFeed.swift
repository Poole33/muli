import Foundation

struct HolidayFeed: Decodable {
    private struct Day: Decodable {
        let name: String
        let date: String
        let isOffDay: Bool
    }

    private let year: Int
    private let papers: [URL]
    private let days: [Day]

    static func marks(from data: Data, for year: Int) -> [String: MainlandHolidays.Mark]? {
        guard data.count <= 65_536,
              let feed = try? JSONDecoder().decode(Self.self, from: data),
              feed.year == year, feed.papers.contains(where: isGovernmentNotice) else { return nil }

        var marks: [String: MainlandHolidays.Mark] = [:]
        for day in feed.days {
            let name = day.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard marks[day.date] == nil, !name.isEmpty, name.count <= 40 else { return nil }
            marks[day.date] = day.isOffDay ? .rest(name) : .work
        }
        guard MainlandHolidays.isComplete(marks, for: year) else { return nil }
        return marks
    }

    private static func isGovernmentNotice(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased(),
              url.scheme == "https" || url.scheme == "http" else { return false }
        return host == "gov.cn" || host.hasSuffix(".gov.cn")
    }
}

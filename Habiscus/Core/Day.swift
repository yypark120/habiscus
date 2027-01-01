import Foundation

/// Days are identified by "yyyy-MM-dd" strings in local time. A day runs until `rolloverHour`
/// the next morning, so logging at 12:30 AM still counts for the evening before.
enum Day {
    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }

    static func key(for date: Date, rolloverHour: Int = 0) -> String {
        var c = calendar.dateComponents([.year, .month, .day, .hour], from: date)
        if (c.hour ?? 0) < rolloverHour, let prev = calendar.date(byAdding: .day, value: -1, to: date) {
            c = calendar.dateComponents([.year, .month, .day], from: prev)
        }
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    /// Noon, so adding days never trips over a daylight-saving change.
    static func date(_ key: String) -> Date {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return .distantPast }
        return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12)) ?? .distantPast
    }

    static func adding(_ days: Int, to key: String) -> String {
        self.key(for: calendar.date(byAdding: .day, value: days, to: date(key))!)
    }

    static func distance(from a: String, to b: String) -> Int {
        calendar.dateComponents([.day], from: date(a), to: date(b)).day ?? 0
    }

    static func weekday(_ key: String) -> Int { calendar.component(.weekday, from: date(key)) }

    static func at(minutes: Int, on key: String) -> Date {
        calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: date(key))!
    }
}

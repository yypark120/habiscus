import Foundation

/// Where the challenge stands. Day number = full days in a row (strict) or in total (keep my count)
/// before today, plus one. It's worked out from the log every time, so finishing the record of an
/// earlier day brings the count back.
struct Challenge {
    static let length = 75
    enum Phase: Equatable { case upcoming(days: Int), active, finished }

    var phase = Phase.active
    var dayNumber = 0
    var completed = 0
    /// Missed days in this run. Always empty under the strict rule, where a miss starts a new run.
    var missed: [String] = []
    /// First day of this run.
    var start: String
    /// The miss that ended the run before this one, under the strict rule.
    var lastReset: String?

    init(settings: AppSettings, days: [String: DayLog], today: String) {
        start = settings.start
        let gap = Day.distance(from: start, to: today)
        guard gap >= 0 else { phase = .upcoming(days: -gap); return }
        let first = start
        for i in 0..<gap where completed < Self.length {
            let key = Day.adding(i, to: first)
            if days[key]?.isComplete == true { completed += 1 }
            else if settings.missRule == .restart { completed = 0; lastReset = key; start = Day.adding(1, to: key) }
            else { missed.append(key) }
        }
        dayNumber = min(completed + 1, Self.length)
        if completed < Self.length, days[today]?.isComplete == true { completed += 1 }
        if completed >= Self.length { phase = .finished }
    }

    /// The day number a past date had, or nil if it was before every start.
    static func number(for key: String, settings: AppSettings, days: [String: DayLog]) -> Int? {
        guard let start = settings.starts.last(where: { $0 <= key }) else { return nil }
        var s = settings
        s.starts = [start]
        return Challenge(settings: s, days: days, today: key).dayNumber
    }
}

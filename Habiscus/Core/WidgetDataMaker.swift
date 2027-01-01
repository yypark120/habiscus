import Foundation

extension WidgetData {
    init(settings s: AppSettings, days logs: [String: DayLog], today: String, ahead: Int = 3) {
        look = s.appearance.rawValue
        days = (0...ahead).map { n in
            let key = HabiscusDay.adding(n, to: today), log = logs[key] ?? DayLog(key: key, goals: s.goals)
            let c = Challenge(settings: s, days: logs, today: key)
            let title = switch c.phase {
            case .upcoming(let d): d == 1 ? "Starts tomorrow" : "Starts in \(d) days"
            case .active: "Day \(c.dayNumber)"
            case .finished: "75 days, done"
            }
            return Day(begins: HabiscusDay.at(minutes: s.rolloverHour * 60, on: key), title: title, number: c.dayNumber, done: log.doneCount, needed: log.neededCount,
                       tasks: log.goals.tasks.map { .init(id: $0.rawValue, label: $0.short, done: log.isDone($0), icon: $0 == .outdoor ? s.outdoorKind.icon : nil) },
                       water: "\(s.waterUnit.number(log.waterTotal, bottle: s.bottleOz)) of \(s.waterUnit.text(log.goals.waterOz, bottle: s.bottleOz))",
                       waterShare: min(1, Double(log.waterTotal) / Double(max(log.goals.waterOz, 1))))
        }
    }
}

/// Inside WidgetData, `Day` means a day on the widget.
private typealias HabiscusDay = Day

extension OutdoorKind {
    var icon: String { switch self { case .walk: "figure.walk"; case .ride: "figure.outdoor.cycle"; default: "figure.run" } }
}

extension TaskKind {
    /// One or two short words, for small places.
    var short: String {
        switch self {
        case .water: "Water"
        case .main: "Workout"
        case .outdoor: "Outdoor"
        case .diet: "Food"
        case .reading: "Reading"
        case .photo: "Photo"
        }
    }
}

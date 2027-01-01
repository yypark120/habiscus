import Foundation

/// The few numbers the widgets show. The app writes them to a small shared file each time something is logged, and nothing else leaves its own folder.
struct WidgetData: Codable, Equatable {
    struct Task: Codable, Equatable, Identifiable {
        /// A TaskKind, by name.
        var id: String
        var label: String
        var done = false
        /// Set when the usual icon doesn't fit, such as a walk instead of a run.
        var icon: String?
    }
    struct Day: Codable, Equatable {
        /// When this day takes over from the one before.
        var begins: Date
        /// "Day 14", "Starts tomorrow" or "75 days, done".
        var title: String
        /// 0 before the start.
        var number = 0
        var done = 0, needed = 0
        var tasks: [Task] = []
        /// "1.9 of 2.1 bottles", and the share of the goal from 0 to 1.
        var water = ""
        var waterShare = 0.0
    }
    /// Today and the next few days, as they would stand if nothing more were logged. The widgets use these until the app is opened again.
    var days: [Day]
    /// A Look, by name.
    var look = "sun"

    func day(at date: Date) -> Day? { days.last { $0.begins <= date } ?? days.first }

    /// Each creature gets two hours, and the order starts one further along each day.
    static func creature(at date: Date, calendar: Calendar = .current) -> String {
        let all = ["water", "main", "outdoor", "diet", "reading", "photo"]
        let day = calendar.component(.dayOfYear, from: date)
        return all[(day + calendar.component(.hour, from: date) / 2) % all.count]
    }

    /// When to draw the widgets again: every hour for the light and the creature, and when a new day begins. iOS turns down
    /// a widget whose saved pictures add up to too much, so this covers a day, and iOS asks again at the end of it.
    func moments(from now: Date, hours: Int = 24, calendar: Calendar = .current) -> [Date] {
        let end = now + Double(hours) * 3600
        var out = [now], t = now
        while let next = calendar.nextDate(after: t, matching: DateComponents(minute: 0), matchingPolicy: .nextTime), next < end {
            out.append(next); t = next
        }
        return Set(out + days.map(\.begins).filter { $0 > now && $0 < end }).sorted()
    }

    static var file: URL? {
        (Bundle.main.object(forInfoDictionaryKey: "AppGroup") as? String).flatMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }?.appending(path: "widgets.json")
    }
    static func read() -> WidgetData? { file.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(WidgetData.self, from: $0) } }
}

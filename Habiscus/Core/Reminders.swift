import Foundation

struct Reminder: Codable, Identifiable, Equatable {
    enum Kind: String, Codable, CaseIterable {
        case weighIn, progressPhoto, outfitPhoto, meal, water, mainWorkout, outdoorWorkout, reading, mood, snapshot
    }
    var kind: Kind
    var on = true
    /// Minutes after midnight.
    var times: [Int]
    /// 1 is Sunday. Nil means every day.
    var days: [Int]?
    /// Your own words in place of the usual ones.
    var message: String?
    var id: Kind { kind }

    static let defaults: [Reminder] = [
        .init(kind: .weighIn, times: [7 * 60 + 45]),
        .init(kind: .progressPhoto, times: [7 * 60 + 50]),
        .init(kind: .outfitPhoto, times: [9 * 60 + 30]),
        .init(kind: .meal, times: [9 * 60, 12 * 60 + 30, 18 * 60 + 30]),
        .init(kind: .water, times: [9, 11, 13, 15, 17, 19].map { $0 * 60 }),
        .init(kind: .outdoorWorkout, times: [8 * 60]),
        .init(kind: .mainWorkout, times: [16 * 60]),
        .init(kind: .mood, times: [20 * 60 + 30]),
        .init(kind: .reading, times: [21 * 60]),
        .init(kind: .snapshot, times: [22 * 60]),
    ]

    static func label(_ k: Kind) -> String {
        switch k {
        case .weighIn: "Weigh-in"
        case .progressPhoto: "Progress photo"
        case .outfitPhoto: "Outfit photo"
        case .meal: "Meals"
        case .water: "Water"
        case .mainWorkout: "Main workout"
        case .outdoorWorkout: "Outdoor workout"
        case .reading: "Reading"
        case .mood: "Mood"
        case .snapshot: "Daily snapshot"
        }
    }
}

struct PlannedNotification: Equatable {
    var id: String
    var kind: Reminder.Kind?
    var date: Date
    var title: String
    var body: String
    var habit: UUID?
}

enum ReminderPlanner {
    /// iOS keeps at most 64 pending notifications, so this fills the next few days and is rebuilt
    /// every time something is logged or the app opens.
    static func plan(settings: AppSettings, days: [String: DayLog], now: Date, limit: Int = 58) -> [PlannedNotification] {
        let today = Day.key(for: now, rolloverHour: settings.rolloverHour)
        var out: [PlannedNotification] = []
        let first = max(today, settings.start)
        // A time before the day turns over, such as 12:30 AM, belongs to the night of the day before.
        func moment(_ t: Int, _ key: String) -> Date { Day.at(minutes: t, on: t < settings.rolloverHour * 60 ? Day.adding(1, to: key) : key) }
        for offset in 0..<14 {
            let key = Day.adding(offset, to: first)
            var batch: [PlannedNotification] = []
            for r in settings.reminders where r.on && (r.kind != .outfitPhoto || settings.outfitPhotos) && r.days?.contains(Day.weekday(key)) != false {
                let times = r.times.sorted()
                for (i, t) in times.enumerated() {
                    let when = moment(t, key)
                    guard when > now else { continue }
                    if let log = days[key], satisfied(r.kind, index: i, count: times.count, at: when, log: log) { continue }
                    let text = copy(r.kind, index: i, count: times.count, settings: settings)
                    batch.append(.init(id: "\(key)-\(r.kind.rawValue)-\(t)", kind: r.kind, date: when, title: text.0, body: r.message.flatMap { $0.isEmpty ? nil : $0 } ?? text.1))
                }
            }
            for h in settings.goals.habits where h.remind && h.isDue(key) && days[key]?.isDone(h) != true {
                if let n = h.weeklyGoal, HabitStats.timesThisWeek(h, days: days, on: key) >= n { continue }
                for t in Set(h.times) where moment(t, key) > now {
                    batch.append(.init(id: "\(key)-habit-\(h.id.uuidString)-\(t)", kind: nil, date: moment(t, key), title: h.isEmoji ? "\(h.icon) \(h.title)" : h.title, body: text(h), habit: h.id))
                }
            }
            out += batch.sorted { $0.date < $1.date }
            if out.count >= limit { break }
        }
        out = Array(out.prefix(limit))
        // A last nudge, in case the app isn't opened before the planned ones run out.
        if let last = out.last {
            out.append(.init(id: "refill", kind: nil, date: last.date.addingTimeInterval(3600),
                             title: "Reminders are about to stop", body: "Open Habiscus to set up the next few days."))
        }
        return out
    }

    private static func text(_ h: Habit) -> String {
        if !h.message.isEmpty { return h.message }
        return switch h.kind {
        case .check: "Press and hold to mark it done."
        case .steps: h.steps.isEmpty ? "Press and hold to mark it done." : h.steps.joined(separator: ", ")
        case .count: "\(h.goal) \(h.unit.isEmpty ? "times" : h.unit) today."
        case .minutes: "\(h.goal) minutes."
        }
    }

    static func satisfied(_ k: Reminder.Kind, index: Int, count: Int, at when: Date, log: DayLog) -> Bool {
        switch k {
        case .weighIn: log.weight != nil
        case .progressPhoto: log.progressPhoto != nil
        case .outfitPhoto: log.outfitPhoto != nil
        case .meal: log.meals.contains { abs($0.at.timeIntervalSince(when)) < 2 * 3600 }
        case .water: log.waterTotal >= pace(index: index, count: count, goal: log.goals.waterOz)
        case .mainWorkout: log.main.minutes != nil
        case .outdoorWorkout: log.outdoor.minutes != nil
        case .reading: log.isDone(.reading)
        case .mood: log.mood != nil
        case .snapshot: log.snapshot != nil
        }
    }

    /// Where the running total should be by the nth water reminder: even steps up to the goal.
    static func pace(index: Int, count: Int, goal: Int) -> Int { goal * (index + 1) / max(count, 1) }

    private static func copy(_ k: Reminder.Kind, index: Int, count: Int, settings: AppSettings) -> (String, String) {
        let goals = settings.goals
        return switch k {
        case .weighIn: ("Weigh-in", "Before breakfast is the most consistent time.")
        case .progressPhoto: ("Progress photo", "Same spot, same light. Yesterday's photo will be there to line up with.")
        case .outfitPhoto: ("Outfit photo", "Take one before you head out.")
        case .meal: ("Time to eat", "Snap a photo or add a quick note.")
        case .water: ("Water", "\(settings.water(pace(index: index, count: count, goal: goals.waterOz))) by about now keeps you on an even pace.")
        case .mainWorkout: ("Main workout", "Today's plan is ready. If it doesn't appeal, swap it.")
        case .outdoorWorkout: (settings.outdoorStart?.title ?? "Outdoor workout", settings.outdoorStart.map { $0.exercises.map { "\($0.name) \($0.detail)" }.joined(separator: ", ") + "." } ?? "\(goals.length(.outdoor)) minutes outside. A walk counts.")
        case .reading: ("Reading", "\(goals.readGoal) \(goals.readUnit) today.")
        case .mood: ("How was today?", "Press and hold to answer from here.")
        case .snapshot: ("Daily snapshot", "Check today over and save it.")
        }
    }
}

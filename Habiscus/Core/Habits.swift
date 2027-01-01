import Foundation

enum HabitKind: String, Codable, CaseIterable, Identifiable {
    case check, count, minutes, steps
    var id: String { rawValue }
    var label: String {
        switch self {
        case .check: "Done or not"
        case .count: "Count"
        case .minutes: "Minutes"
        case .steps: "Checklist"
        }
    }
}

enum PartOfDay: String, Codable, CaseIterable, Identifiable {
    case morning, afternoon, evening, anytime
    var id: String { rawValue }
    var label: String { self == .anytime ? "Any time" : rawValue.capitalized }
}

enum HabitTint: String, Codable, CaseIterable, Identifiable {
    case moss, water, clay, sun, plum
    var id: String { rawValue }
}

enum Frequency: Codable, Equatable {
    case daily
    /// 1 is Sunday.
    case weekdays([Int])
    case everyDays(Int)
    /// Any days, this many times from Monday to Sunday.
    case perWeek(Int)
}

/// A habit you make yourself. It sits beside the six 75 Hard tasks and only counts toward a full day if you say so.
struct Habit: Codable, Identifiable, Equatable {
    var id = UUID()
    var title = ""
    /// An SF Symbol name or a single emoji.
    var icon = "sparkles"
    var tint = HabitTint.moss
    var kind = HabitKind.check
    /// For counts and minutes.
    var target = 1
    var unit = ""
    /// For checklists.
    var steps: [String] = []
    var frequency = Frequency.daily
    var part = PartOfDay.anytime
    /// First day it's due. "Every few days" counts from here.
    var startsOn = ""
    /// Minutes after midnight.
    var times: [Int] = []
    var remind = false
    var message = ""
    var note = ""
    /// A full 75 Hard day needs this too.
    var required = false
    var paused = false

    init(title: String = "", icon: String = "sparkles", tint: HabitTint = .moss, kind: HabitKind = .check, target: Int = 1, unit: String = "",
         steps: [String] = [], frequency: Frequency = .daily, part: PartOfDay = .anytime, times: [Int] = [], startsOn: String = "") {
        (self.title, self.icon, self.tint, self.kind, self.target, self.unit) = (title, icon, tint, kind, target, unit)
        (self.steps, self.frequency, self.part, self.times, self.startsOn) = (steps, frequency, part, times, startsOn)
    }

    /// Every field may be missing, so lists saved by an older version still open.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self), z = Habit()
        func get<T: Decodable>(_ k: CodingKeys, _ other: T) throws -> T { try c.decodeIfPresent(T.self, forKey: k) ?? other }
        id = try get(.id, z.id); title = try get(.title, z.title); icon = try get(.icon, z.icon); tint = try get(.tint, z.tint)
        kind = try get(.kind, z.kind); target = try get(.target, z.target); unit = try get(.unit, z.unit); steps = try get(.steps, z.steps)
        frequency = try get(.frequency, z.frequency); part = try get(.part, z.part); startsOn = try get(.startsOn, z.startsOn)
        times = try get(.times, z.times); remind = try get(.remind, z.remind); message = try get(.message, z.message)
        note = try get(.note, z.note); required = try get(.required, z.required); paused = try get(.paused, z.paused)
    }

    var isEmoji: Bool { icon.unicodeScalars.contains { !$0.isASCII } }
    /// What finishing it takes.
    var goal: Int {
        switch kind {
        case .check: 1
        case .steps: max(1, steps.count)
        case .count, .minutes: max(1, target)
        }
    }
    /// A weekly habit has no single day it can miss, so it can't decide whether a day is full.
    var canBeRequired: Bool { if case .perWeek = frequency { false } else { true } }
    var weeklyGoal: Int? { if case .perWeek(let n) = frequency { n } else { nil } }

    /// Whether it shows up on this day.
    func isDue(_ key: String) -> Bool {
        guard !paused, startsOn.isEmpty || key >= startsOn else { return false }
        switch frequency {
        case .daily, .perWeek: return true
        case .weekdays(let days): return days.contains(Day.weekday(key))
        case .everyDays(let n): return startsOn.isEmpty || Day.distance(from: startsOn, to: key) % max(n, 1) == 0
        }
    }

    var frequencyText: String {
        switch frequency {
        case .daily: return "Every day"
        case .perWeek(let n): return n == 1 ? "Once a week" : "\(n) times a week"
        case .everyDays(let n): return n == 1 ? "Every day" : n == 2 ? "Every other day" : "Every \(n) days"
        case .weekdays(let d):
            let s = Set(d)
            if s.count == 7 { return "Every day" }
            if s == [2, 3, 4, 5, 6] { return "Weekdays" }
            if s == [1, 7] { return "Weekends" }
            return s.isEmpty ? "No days chosen" : [2, 3, 4, 5, 6, 7, 1].filter(s.contains).map { Day.calendar.shortWeekdaySymbols[$0 - 1] }.joined(separator: ", ")
        }
    }

    static let ideas: [Habit] = [
        .init(title: "Morning skincare", icon: "sun.max.fill", tint: .sun, kind: .steps, steps: ["Cleanser", "Moisturizer", "Sunscreen"], part: .morning, times: [7 * 60 + 40]),
        .init(title: "Night skincare", icon: "moon.stars.fill", tint: .plum, kind: .steps, steps: ["Cleanser", "Moisturizer"], part: .evening, times: [21 * 60 + 30]),
        .init(title: "Stretch", icon: "figure.flexibility", tint: .clay, kind: .minutes, target: 10, part: .evening, times: [20 * 60]),
        .init(title: "Meditate", icon: "brain.head.profile", tint: .water, kind: .minutes, target: 10, part: .morning, times: [7 * 60 + 30]),
        .init(title: "Study block", icon: "graduationcap.fill", tint: .moss, kind: .count, target: 2, unit: "blocks", frequency: .weekdays([2, 3, 4, 5, 6]), part: .afternoon, times: [14 * 60]),
        .init(title: "Floss", icon: "mouth.fill", tint: .water, part: .evening, times: [21 * 60 + 45]),
        .init(title: "Journal", icon: "pencil.and.scribble", tint: .plum, part: .evening, times: [21 * 60 + 15]),
        .init(title: "Phone away", icon: "iphone.slash", tint: .clay, part: .evening, times: [22 * 60 + 30]),
        .init(title: "Call someone", icon: "phone.fill", tint: .sun, frequency: .perWeek(2), times: [18 * 60]),
        .init(title: "Laundry", icon: "washer.fill", tint: .water, frequency: .perWeek(1), times: [11 * 60]),
    ]
}

/// What was done for one habit on one day.
struct HabitEntry: Codable, Equatable {
    var amount = 0
    /// Names of the steps ticked, for checklists.
    var steps: [String] = []
}

extension DayLog {
    func entry(_ h: Habit) -> HabitEntry { habits[h.id.uuidString] ?? HabitEntry() }

    func progress(_ h: Habit) -> Int { h.kind == .steps && !h.steps.isEmpty ? h.steps.filter(entry(h).steps.contains).count : entry(h).amount }
    func isDone(_ h: Habit) -> Bool { progress(h) >= h.goal }

    mutating func set(_ h: Habit, amount: Int) {
        var e = entry(h); e.amount = max(0, amount)
        habits[h.id.uuidString] = e.amount == 0 ? nil : e
    }
    mutating func toggle(_ h: Habit, step: String) {
        var e = entry(h)
        if e.steps.contains(step) { e.steps.removeAll { $0 == step } } else { e.steps.append(step) }
        habits[h.id.uuidString] = e.steps.isEmpty ? nil : e
    }
    mutating func set(_ h: Habit, done: Bool) {
        if h.kind == .steps && !h.steps.isEmpty { habits[h.id.uuidString] = done ? .init(steps: h.steps) : nil } else { set(h, amount: done ? max(h.goal, progress(h)) : 0) }
    }

    /// Habits on this day's list, in the order of the day.
    var dueHabits: [Habit] { PartOfDay.allCases.flatMap { p in goals.habits.filter { $0.part == p && $0.isDue(key) } } }
    var requiredHabits: [Habit] { goals.habits.filter { $0.required && $0.canBeRequired && $0.isDue(key) } }
}

enum HabitStats {
    /// Monday of the week a day is in.
    static func weekStart(_ key: String) -> String { Day.adding(-((Day.weekday(key) + 5) % 7), to: key) }

    static func timesThisWeek(_ h: Habit, days: [String: DayLog], on key: String) -> Int {
        let a = weekStart(key)
        return (0..<7).filter { days[Day.adding($0, to: a)]?.isDone(h) == true }.count
    }

    /// Due days in a row, or weeks in a row for a weekly habit. Today (or this week) only adds to it: not being done yet never breaks it.
    static func streak(_ h: Habit, days: [String: DayLog], today: String) -> Int {
        var n = 0
        guard let first = days.values.filter({ $0.isDone(h) }).map(\.key).min() else { return 0 }
        if let goal = h.weeklyGoal {
            var w = weekStart(today)
            if timesThisWeek(h, days: days, on: w) >= goal { n += 1 }
            w = Day.adding(-7, to: w)
            while w >= weekStart(first), timesThisWeek(h, days: days, on: w) >= goal { n += 1; w = Day.adding(-7, to: w) }
            return n
        }
        var on = h; on.paused = false
        var k = today
        while k >= first {
            if days[k]?.isDone(h) == true { n += 1 } else if k != today && on.isDue(k) { break }
            k = Day.adding(-1, to: k)
        }
        return n
    }
}

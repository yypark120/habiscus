import Foundation

enum Mood: String, Codable, CaseIterable, Identifiable {
    case good, okay, bad
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .good: "sun.max.fill"
        case .okay: "cloud.sun.fill"
        case .bad: "cloud.rain.fill"
        }
    }
}

/// The daily tasks that decide whether a day counts.
enum TaskKind: String, Codable, CaseIterable, Identifiable {
    case water, main, outdoor, diet, reading, photo
    var id: String { rawValue }
    var label: String {
        switch self {
        case .water: "Water"
        case .main: "Main workout"
        case .outdoor: "Outdoor workout"
        case .diet: "Food plan"
        case .reading: "Reading"
        case .photo: "Progress photo"
        }
    }
}

struct Goals: Codable, Equatable {
    /// About what most adults need from drinks in a day. The original challenge asks for a gallon, 128.
    var waterOz = 64
    var pages = 10
    var minutes = 45
    /// Set when the outdoor workout has its own length.
    var outdoorMinutes: Int?
    /// Set when reading is counted in minutes rather than pages, as for audiobooks.
    var readMinutes: Int?
    /// Set when reading is counted in chapters.
    var readChapters: Int?
    var tasks: [TaskKind] = TaskKind.allCases
    var habits: [Habit] = []

    func length(_ t: TaskKind) -> Int { t == .outdoor ? outdoorMinutes ?? minutes : minutes }
    var readBy: ReadingUnit {
        get { readChapters != nil ? .chapters : readMinutes != nil ? .minutes : .pages }
        set { readChapters = newValue == .chapters ? readChapters ?? 1 : nil; readMinutes = newValue == .minutes ? readMinutes ?? 20 : nil }
    }
    var readGoal: Int { readChapters ?? readMinutes ?? pages }
    var readUnit: String { readBy.word(readGoal) }
}

enum ReadingUnit: String, CaseIterable, Identifiable {
    case pages, chapters, minutes
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    func word(_ n: Int) -> String { n == 1 ? String(rawValue.dropLast()) : rawValue }
}

struct WaterEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var at = Date()
    var oz: Int
}

struct Meal: Codable, Identifiable, Equatable {
    var id = UUID()
    var at = Date()
    var name: String
    var calories: Int?
    var photo: String?
    var protein: Double?
    var carbs: Double?
    var fat: Double?
    var fiber: Double?
    var sugar: Double?
    /// Milligrams.
    var sodium: Double?
    /// The foods behind the numbers, when they came from a photo or the food list.
    var parts: [Portion]?
    /// Which meal this was, e.g. "Lunch" or "Snack".
    var slot: String?
    /// Restaurant or other place, for food from outside the dining halls.
    var place: String?
    /// True when the calories are a rough guess by size.
    var rough: Bool?
}

struct ReadingEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var bookID: UUID
    var pages: Int
    var minutes: Int?
    var chapters: Int?
}

struct Book: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var author = ""
    var totalPages: Int?
    var finishedOn: String?
    /// Set when it came from the suggestions, or by hand. Books on the built-in list don't need it.
    var topics: [Topic]?
    /// 1 liked, 0 fine, -1 not for me.
    var rating: Int?
    /// Read before it was added here, so the finish date isn't real.
    var readBefore: Bool?
}

enum Focus: String, Codable, CaseIterable {
    case push, pull, legs, fullBody, upper, lower, core, cardio, mobility, outdoor, custom
    var isStrength: Bool { [.push, .pull, .legs, .fullBody, .upper, .lower].contains(self) }
    /// True when a day of this kind also works those muscles.
    func covers(_ f: Focus) -> Bool { self == f || (self == .upper && [.push, .pull].contains(f)) || (self == .lower && f == .legs) }
    var label: String { self == .fullBody ? "Full body" : rawValue.capitalized }
}

struct PlannedExercise: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var detail: String
    var cue = ""
    var sets = 1
    var setsDone = 0
    var weight: Double?
}

struct WorkoutPlan: Codable, Equatable {
    var title: String
    var focus: Focus
    var exercises: [PlannedExercise]
}

struct Session: Codable, Equatable {
    var plan: WorkoutPlan?
    var variant = 0
    var bankedSeconds = 0.0
    var runningSince: Date?
    /// Set when the workout is finished. This is what counts toward the goal.
    var minutes: Int?

    func elapsed(at now: Date) -> TimeInterval {
        bankedSeconds + (runningSince.map { max(0, now.timeIntervalSince($0)) } ?? 0)
    }
}

struct Snapshot: Codable, Equatable {
    var savedAt: Date
    var fields: [SnapshotField]
}

enum SnapshotField: String, Codable, CaseIterable, Identifiable {
    case progressPhoto, outfitPhoto, weight, mood, water, food, workouts, reading, habits, tasks
    var id: String { rawValue }
    var label: String {
        switch self {
        case .progressPhoto: "Progress photo"
        case .outfitPhoto: "Outfit photo"
        case .weight: "Weight"
        case .mood: "Mood"
        case .water: "Water"
        case .food: "Food"
        case .workouts: "Workouts"
        case .reading: "Reading"
        case .habits: "Habits"
        case .tasks: "Task checklist"
        }
    }
}

struct DayLog: Codable, Identifiable, Equatable {
    var key: String
    /// The goals in force that day, so changing a goal later never rewrites history.
    var goals: Goals
    var water: [WaterEntry] = []
    var meals: [Meal] = []
    var dietKept: Bool?
    var main = Session()
    var outdoor = Session()
    var reading: [ReadingEntry] = []
    /// By habit id.
    var habits: [String: HabitEntry] = [:]
    var weight: Double?
    var mood: Mood?
    var progressPhoto: String?
    var outfitPhoto: String?
    var snapshot: Snapshot?

    var id: String { key }
    var waterTotal: Int { water.reduce(0) { $0 + $1.oz } }
    var caloriesTotal: Int { meals.reduce(0) { $0 + ($1.calories ?? 0) } }
    var proteinTotal: Double { meals.reduce(0) { $0 + ($1.protein ?? 0) } }
    func total(_ n: Nutrient) -> Double { meals.reduce(0) { $0 + (n.amount($1) ?? 0) } }
    /// True when some food was logged without this number, so the total is a minimum.
    func isPartial(_ n: Nutrient) -> Bool { meals.contains { n.amount($0) == nil } }
    var pagesTotal: Int { reading.reduce(0) { $0 + $1.pages } }
    /// Pages, chapters or minutes, whichever the day's goal counts.
    var readTotal: Int {
        switch goals.readBy {
        case .pages: pagesTotal
        case .chapters: reading.reduce(0) { $0 + ($1.chapters ?? 0) }
        case .minutes: reading.reduce(0) { $0 + ($1.minutes ?? 0) }
        }
    }

    func isDone(_ t: TaskKind) -> Bool {
        switch t {
        case .water: waterTotal >= goals.waterOz
        case .main: (main.minutes ?? 0) >= goals.length(.main)
        case .outdoor: (outdoor.minutes ?? 0) >= goals.length(.outdoor)
        case .diet: dietKept == true
        case .reading: readTotal >= goals.readGoal
        case .photo: progressPhoto != nil
        }
    }

    /// The tasks and required habits that make a full day.
    var neededCount: Int { goals.tasks.count + requiredHabits.count }
    var doneCount: Int { goals.tasks.filter { isDone($0) }.count + requiredHabits.filter { isDone($0) }.count }
    var isComplete: Bool { !goals.tasks.isEmpty && doneCount == neededCount }

    /// True once anything has been logged (a generated plan alone doesn't count).
    var hasContent: Bool {
        !water.isEmpty || !meals.isEmpty || dietKept != nil || main.minutes != nil || outdoor.minutes != nil
            || !reading.isEmpty || !habits.isEmpty || weight != nil || mood != nil || progressPhoto != nil || outfitPhoto != nil
    }
}

enum Equipment: Int, Codable, CaseIterable, Identifiable {
    case bodyweight, dumbbells, gym
    var id: Int { rawValue }
    var label: String { ["No equipment", "Dumbbells", "Full gym"][rawValue] }
}

enum MissRule: String, Codable { case restart, keepGoing }

/// Where the main workout comes from: picked by the app, the next routine in turn, or one set per weekday.
enum MainPlan: String, Codable { case pick, rotate, week }

struct Routine: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    /// One exercise per line, e.g. "Bench press 3x10".
    var text: String
}

enum HapticStrength: String, Codable, CaseIterable {
    case low, medium, high
    var label: String { rawValue.capitalized }
}

struct AppSettings: Codable, Equatable {
    var onboarded = false
    /// Files saved before this existed get their old defaults brought up to date once.
    var revision = 2
    /// Every start date so far. The last one is the current run.
    var starts = ["2027-01-01"]
    var missRule = MissRule.restart
    var goals = Goals()
    var sips = [10, 15, 30]
    var waterUnit = WaterUnit.bottles
    var bottleOz = 30
    /// The size as typed, when it was given in millilitres.
    var bottleML: Int?
    var heightIn = 65.0
    var startWeight = 130.0
    var goalWeight: Double?
    var bodyUnit = BodyUnit.lb
    var equipment = Equipment.gym
    var mainPlan = MainPlan.week
    /// Start each day's outdoor choices with the morning run.
    var morningRun = true
    var outdoorKind = OutdoorKind.run
    /// Minutes of running or riding. Walking fills the rest.
    var outdoorActive = 30
    var outdoorRoutine: UUID?
    /// Kinds of workout never to pick.
    var skipFocuses: [Focus] = []
    /// Words that rule an exercise out, such as "squat".
    var avoidExercises: [String] = []
    var routines = Routine.fullBody
    /// Used by `.week`: routine for each weekday, Sunday first. Days without one get an easy workout.
    var schedule = Routine.fullBodyWeek
    var snapshotFields = SnapshotField.allCases
    var reminders = Reminder.defaults
    var rolloverHour = 3
    var sounds = true
    var haptics = true
    var hapticStrength = HapticStrength.medium
    /// The app is light by day and dark at night. Off follows the iPhone's own setting.
    var followsSun = true
    /// Set once a look is picked by name. Before that, `followsSun` decides.
    var look: Look?
    var voices = true
    /// 0 to 1.
    var volume = 1.0
    /// Today's cards in order. Any left out are hidden.
    var cards = TodayCard.allCases
    /// The icons in Quick tools, in order. Any left out are hidden. The outfit icon also needs `outfitPhotos`.
    var tools = QuickTool.allCases
    /// A second photo beside the progress photo.
    var outfitPhotos = false
    /// Your own words, by Mood raw value.
    var moodNames: [String: String] = [:]
    /// Off keeps the log out of iCloud and computer backups of the phone.
    var inBackups = false
    var food = FoodPlanSettings()
    /// What book suggestions start from.
    var interests: [Topic] = []
    /// Titles turned down.
    var passedBooks: [String] = []
    /// The original rules ask for nonfiction.
    var nonfictionOnly = true
    /// Books to finish during the challenge.
    var bookGoal: Int?

    var start: String { starts.last ?? "2027-01-01" }
    /// Sets the bottle size in ounces or millilitres. Quick-add buttons that were parts of the old bottle become parts of the new one.
    mutating func setBottle(_ size: Int, metric: Bool) {
        let oz = metric ? Int((Double(size) / WaterUnit.mlPerOz).rounded()) : size
        guard (8...200).contains(oz) else { return }
        func parts(_ b: Int) -> [Int] { [3, 2, 1].map { Int((Double(b) / Double($0)).rounded()) } }
        if sips == parts(bottleOz) { sips = parts(oz) }
        bottleOz = oz; bottleML = metric ? size : nil
    }
    /// The Today screen has room for three quick-add amounts.
    static let sipLimit = 3
    /// Changes one quick-add amount. Amounts stay different, so stepping onto another button's amount goes past it.
    mutating func setSip(_ i: Int, _ oz: Int) {
        guard sips.indices.contains(i) else { return }
        var n = oz; let step = oz < sips[i] ? -1 : 1
        while sips.enumerated().contains(where: { $0.offset != i && $0.element == n }) { n += step }
        if (1...200).contains(n) { sips[i] = n }
    }
    mutating func addSip() {
        guard sips.count < Self.sipLimit else { return }
        var n = min((sips.max() ?? 0) + 8, 200)
        while sips.contains(n) { n -= 1 }
        sips.append(n)
    }
    /// Brings a file from an older version up to date: the gallon that used to be the default, unless the challenge is under way,
    /// and outdoor choices that are no longer offered.
    mutating func modernize(today: String) {
        if goals.waterOz == 128, !onboarded || start >= today { goals.waterOz = Goals().waterOz }
        morningRun = true
        sips = Array(sips.reduce(into: [Int]()) { if !$0.contains($1) { $0.append($1) } }.prefix(Self.sipLimit))
        if outdoorKind == .routine { outdoorKind = .run; outdoorRoutine = nil }
    }
    /// A quick-add amount in millilitres. Parts of a bottle measured in millilitres come from its own size, so 750 doesn't turn into 740.
    func sipML(_ oz: Int) -> Int {
        guard let ml = bottleML else { return WaterUnit.ml(oz) }
        if oz == bottleOz { return ml }
        return WaterUnit.part(oz, of: bottleOz).map { Int((Double(ml) * $0.0).rounded()) } ?? WaterUnit.ml(oz)
    }
    /// What a quick-add button says.
    func sip(_ oz: Int) -> String { waterUnit.sip(oz, bottle: bottleOz, metric: bottleML != nil) }
    func water(_ oz: Int) -> String { waterUnit.text(oz, bottle: bottleOz) }
    var appearance: Look { get { look ?? (followsSun ? .sun : .phone) } set { look = newValue; followsSun = newValue == .sun } }
    func name(_ m: Mood) -> String { moodNames[m.rawValue].flatMap { $0.isEmpty ? nil : $0 } ?? m.label }
    func isNeeded(_ c: TodayCard) -> Bool { c.tasks.contains(where: goals.tasks.contains) }
    func isNeeded(_ t: QuickTool) -> Bool { t.task.map(goals.tasks.contains) ?? false }
    func isShown(_ c: TodayCard) -> Bool { (cards.contains(c) || isNeeded(c)) && (c != .tools || !shownTools.isEmpty) }
    /// True when the icon is on Today, which takes its card being there too.
    func isShown(_ t: QuickTool) -> Bool { shownTools.contains(t) && isShown(.tools) }
    /// Cards to show, with any that a task needs but that were left out at the end.
    var shownCards: [TodayCard] { (cards + TodayCard.allCases.filter { !cards.contains($0) }).filter(isShown) }
    var shownTools: [QuickTool] {
        (tools + QuickTool.allCases.filter { !tools.contains($0) && isNeeded($0) }).filter { $0 != .outfit || outfitPhotos }
    }
    mutating func show(_ c: TodayCard) {
        cards = shownCards.filter { $0 != c } + [c]
        if c == .tools, shownTools.isEmpty { tools = QuickTool.allCases }
    }
    mutating func hide(_ c: TodayCard) { cards.removeAll { $0 == c } }
    mutating func show(_ t: QuickTool) {
        tools = shownTools.filter { $0 != t } + [t]
        if t == .outfit { outfitPhotos = true }
        if !isShown(.tools) { show(.tools) }
    }
    mutating func hide(_ t: QuickTool) {
        tools.removeAll { $0 == t }
        if t == .outfit { outfitPhotos = false }
    }
    /// True when the outdoor reminder is before noon.
    var outdoorIsMorning: Bool { (reminders.first { $0.kind == .outdoorWorkout }?.times.min() ?? 480) < 720 }
}

/// Reads JSON over a set of defaults, so files saved by an older version of the app still open
/// after new fields are added.
enum Tolerant {
    static func decode<T: Codable>(_ data: Data, over fallback: T) throws -> T {
        let enc = JSONEncoder(), dec = JSONDecoder()
        enc.dateEncodingStrategy = .iso8601
        dec.dateDecodingStrategy = .iso8601
        let base = try JSONSerialization.jsonObject(with: enc.encode(fallback))
        let saved = foldTools(try JSONSerialization.jsonObject(with: data))
        let merged = try JSONSerialization.data(withJSONObject: merge(base, saved))
        return try dec.decode(T.self, from: merged)
    }

    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try enc.encode(value)
    }

    /// Photos, reading and weight used to be cards of their own. They become icons in Quick tools, which takes the place of the first.
    /// The old standard order gives way to the new one.
    private static func foldTools(_ saved: Any) -> Any {
        guard var d = saved as? [String: Any], d["tools"] == nil, let old = d["cards"] as? [String] else { return saved }
        if old == ["water", "workouts", "food", "photos", "reading", "habits", "mood", "weight"] { d["cards"] = nil; return d }
        let parts = ["photos": ["photo", "outfit"], "reading": ["reading"], "weight": ["weight"]]
        var cards: [String] = []
        for c in old.map({ parts[$0] == nil ? $0 : "tools" }) where !cards.contains(c) { cards.append(c) }
        d["cards"] = cards; d["tools"] = old.flatMap { parts[$0] ?? [] }
        return d
    }

    private static func merge(_ base: Any, _ over: Any) -> Any {
        guard let b = base as? [String: Any], let o = over as? [String: Any] else { return over }
        return b.merging(o) { merge($0, $1) }
    }
}

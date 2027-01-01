import XCTest
@testable import HabiscusCore

final class CoreTests: XCTestCase {
    func full(_ key: String) -> DayLog {
        var d = DayLog(key: key, goals: Goals())
        d.water = [.init(oz: 128)]; d.dietKept = true
        d.main.minutes = 45; d.outdoor.minutes = 50
        d.reading = [.init(bookID: UUID(), pages: 10)]; d.progressPhoto = "x.jpg"
        return d
    }
    func days(_ range: Range<Int>, skipping: Set<Int> = []) -> [String: DayLog] {
        Dictionary(uniqueKeysWithValues: range.filter { !skipping.contains($0) }.map {
            let k = Day.adding($0, to: "2027-01-01"); return (k, full(k))
        })
    }
    func date(_ s: String) -> Date {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm"; return f.date(from: s)!
    }

    func testDayRollover() {
        XCTAssertEqual(Day.key(for: date("2027-01-02 00:30"), rolloverHour: 3), "2027-01-01")
        XCTAssertEqual(Day.key(for: date("2027-01-02 03:00"), rolloverHour: 3), "2027-01-02")
        XCTAssertEqual(Day.key(for: date("2027-01-01 01:00"), rolloverHour: 3), "2026-12-31")
    }
    func testDaysAcrossDST() {
        XCTAssertEqual(Day.distance(from: "2027-03-10", to: "2027-03-20"), 10)
        XCTAssertEqual(Day.adding(74, to: "2027-01-01"), "2027-03-16")
    }

    func testChallengeCounts() {
        var s = AppSettings(); s.missRule = .keepGoing
        XCTAssertEqual(Challenge(settings: s, days: [:], today: "2026-12-31").phase, .upcoming(days: 1))
        XCTAssertEqual(Challenge(settings: s, days: [:], today: "2027-01-01").dayNumber, 1)
        let c = Challenge(settings: s, days: days(0..<10, skipping: [4]), today: "2027-01-11")
        XCTAssertEqual(c.dayNumber, 10); XCTAssertEqual(c.missed, ["2027-01-05"])
        // Strict, the default: day 5 was missed, so January 6 is day 1 and January 11 is day 6.
        s.missRule = AppSettings().missRule
        let r = Challenge(settings: s, days: days(0..<10, skipping: [4]), today: "2027-01-11")
        XCTAssertEqual(r.dayNumber, 6); XCTAssertEqual(r.start, "2027-01-06"); XCTAssertEqual(r.lastReset, "2027-01-05")
        XCTAssertEqual(Challenge.number(for: "2027-01-05", settings: s, days: days(0..<10, skipping: [4])), 5)
        XCTAssertEqual(Challenge(settings: s, days: days(0..<10, skipping: [9]), today: "2027-01-11").dayNumber, 1)
        // Filling in the forgotten day brings the count back.
        XCTAssertEqual(Challenge(settings: s, days: days(0..<10), today: "2027-01-11").dayNumber, 11)
    }
    func testFinish() {
        let s = AppSettings()
        XCTAssertEqual(Challenge(settings: s, days: days(0..<74), today: "2027-03-16").phase, .active)
        XCTAssertEqual(Challenge(settings: s, days: days(0..<75), today: "2027-03-16").phase, .finished)
        // Opened long after finishing: still finished, and idle days since aren't misses.
        let late = Challenge(settings: s, days: days(0..<75), today: "2027-04-10")
        XCTAssertEqual(late.phase, .finished); XCTAssertEqual(late.missed, [])
    }
    func testShortWorkoutDoesNotCount() {
        var d = full("2027-01-01"); d.main.minutes = 44
        XCTAssertFalse(d.isComplete)
    }
    func testGoalChangeKeepsHistory() {
        var s = AppSettings(); s.goals.waterOz = 160
        XCTAssertEqual(Challenge(settings: s, days: days(0..<3), today: "2027-01-04").completed, 3)
    }

    func testWorkoutRulesOver75Days() {
        for eq in Equipment.allCases {
            var hist: [(Int, WorkoutPlan)] = []
            for day in 0..<75 {
                let past = hist.map { WorkoutPicker.Past(daysAgo: day - $0.0, plan: $0.1) }
                let ranked = WorkoutPicker.rankedFocuses(history: past)
                XCTAssertGreaterThan(ranked.count, 1)
                XCTAssertNotEqual(ranked[0], ranked[1])
                let plan = WorkoutPicker.main(history: past, variant: 0, equipment: eq)
                XCTAssertGreaterThanOrEqual(plan.exercises.count, 3)
                hist.append((day, plan))
                let week = hist.suffix(7).filter { $0.1.focus.isStrength }.count
                XCTAssertLessThanOrEqual(week, 4)
                let three = hist.suffix(3)
                if three.count == 3 { XCTAssertFalse(three.allSatisfy { $0.1.focus.isStrength }) }
                if day > 0, plan.focus.isStrength { XCTAssertNotEqual(plan.focus, hist[day - 1].1.focus) }
            }
            XCTAssertEqual(Set(hist.map(\.1.focus)).count, 7, "every kind of day should come up")
        }
    }
    func testAlternateFeelsDifferent() {
        let a = WorkoutPicker.main(history: [], variant: 0, equipment: .gym)
        let b = WorkoutPicker.main(history: [], variant: 1, equipment: .gym)
        XCTAssertTrue(a.focus.isStrength); XCTAssertFalse(b.focus.isStrength)
    }
    func testNoIntervalsAfterLegs() {
        let legs = WorkoutPicker.build(.legs, history: [], equipment: .gym, shift: 0)
        for v in 0..<8 {
            let p = WorkoutPicker.outdoor(history: [], mainHistory: [.init(daysAgo: 1, plan: legs)], variant: v)
            XCTAssertFalse(["Hill walk", "Walk and jog"].contains(p.title))
        }
    }
    func testParseRoutine() {
        let p = WorkoutPicker.parse(.init(name: "Mine", text: "1. Bench press 3x10\n- Plank: 3 x 30s\n\nTreadmill – 20 min\nIncline DB press 4×8-12\nStretch"))
        XCTAssertEqual(p.exercises.map(\.name), ["Bench press", "Plank", "Treadmill", "Incline DB press", "Stretch"])
        XCTAssertEqual(p.exercises.map(\.sets), [3, 3, 1, 4, 1])
        XCTAssertEqual(p.exercises.map(\.detail), ["3 × 10", "3 × 30s", "20 min", "4 × 8-12", ""])
    }

    func testStartingPlan() throws {
        let s = AppSettings()
        let plans = s.routines.map(WorkoutPicker.parse)
        XCTAssertEqual(plans.map(\.focus), [.fullBody, .fullBody, .fullBody])
        XCTAssertEqual(s.schedule.map { id in s.routines.firstIndex { $0.id == id } }, [nil, 0, nil, 1, nil, 2, nil])
        for e in plans.flatMap(\.exercises) { XCTAssertFalse(e.cue.isEmpty, e.name) }
        // Clearing a day has to survive a restart.
        var t = s; t.schedule[1] = nil
        XCTAssertEqual(try Tolerant.decode(Tolerant.encode(t), over: AppSettings()).schedule, t.schedule)
    }
    func testEasyDaysAroundTheSchedule() {
        let upper = WorkoutPicker.parse(Routine(name: "Upper A", text: "Bench press 3x10"))
        for v in 0..<3 { XCTAssertFalse(WorkoutPicker.main(history: [.init(daysAgo: 1, plan: upper)], variant: v, equipment: .gym, easyFirst: true).focus.isStrength) }
        XCTAssertFalse(WorkoutPicker.rankedFocuses(history: [.init(daysAgo: 1, plan: upper)]).contains(.push))
    }
    func testRoutinesTakeTurns() {
        var hist: [WorkoutPicker.Past] = [], names: [String] = []
        for _ in 0..<5 {
            let r = WorkoutPicker.next(Routine.fullBody, history: hist)!
            names.append(r.name)
            hist = hist.map { .init(daysAgo: $0.daysAgo + 1, plan: $0.plan) } + [.init(daysAgo: 1, plan: WorkoutPicker.parse(r))]
        }
        XCTAssertEqual(names, ["Full Body A", "Full Body B", "Full Body C", "Full Body A", "Full Body B"])
        let total = WorkoutPicker.outdoorStart(.run, active: 30, goal: 45, morning: true).exercises.reduce(0) { $0 + Int($1.detail.prefix { $0.isNumber })! }
        XCTAssertEqual(total, Goals().minutes)
    }
    func testWaterUnits() {
        XCTAssertEqual(WaterUnit.allCases.map { $0.text(128, bottle: 30) }, ["128 oz", "3,790 mL", "4.3 bottles"])
        XCTAssertEqual([10, 15, 30, 60].map { WaterUnit.bottles.sip($0, bottle: 30) }, ["⅓ bottle", "½ bottle", "1 bottle", "2 bottles"])
        XCTAssertEqual([16, 20, 36].map { WaterUnit.bottles.sip($0, bottle: 30) }, ["16 oz", "⅔ bottle", "36 oz"]); XCTAssertEqual(WaterUnit.bottles.sip(16, bottle: 30, metric: true), "470 mL")
        var s = AppSettings()
        s.setBottle(750, metric: true)
        XCTAssertEqual([s.bottleOz, s.bottleML], [25, 750]); XCTAssertEqual(s.sips, [8, 13, 25], "buttons follow the bottle")
        XCTAssertEqual((s.sips + [20]).map(s.sipML), [250, 375, 750, 590])
        XCTAssertEqual(s.sips.map { WaterUnit.bottles.sip($0, bottle: 25) }, ["⅓ bottle", "½ bottle", "1 bottle"])
        s.sips = [12, 20]; s.setBottle(40, metric: false)
        XCTAssertEqual(s.bottleOz, 40); XCTAssertNil(s.bottleML); XCTAssertEqual(s.sips, [12, 20], "your own amounts stay")
        s.setBottle(7, metric: false); s.setBottle(99_999, metric: true)
        XCTAssertEqual(s.bottleOz, 40, "sizes no bottle has are ignored")
        s.sips = [10, 15, 30]; s.setSip(0, 14); s.setSip(0, 15); XCTAssertEqual(s.sips, [16, 15, 30], "steps past another button's amount")
        s.setSip(0, 15); XCTAssertEqual(s.sips, [14, 15, 30]); s.addSip(); XCTAssertEqual(s.sips.count, 3, "three at most")
        s.sips = [1, 2]; s.setSip(1, 1); XCTAssertEqual(s.sips, [1, 2], "never zero"); s.addSip(); XCTAssertEqual(s.sips, [1, 2, 10])
        s.sips = [200]; s.addSip(); XCTAssertEqual(s.sips, [200, 199])
        s.sips = [8, 8, 12, 16, 20]; s.modernize(today: "2027-01-01"); XCTAssertEqual(s.sips, [8, 12, 16])
    }
    func testFoodSearch() throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Habiscus/foods.tsv")
        let t = FoodTable(text: try String(contentsOf: file, encoding: .utf8))
        XCTAssertEqual(t.foods.count, 5431)
        XCTAssertTrue(t.search("grilled chicken breast").first!.name.contains("Chicken breast"))
        XCTAssertTrue(t.search("white rice").first!.name.hasPrefix("Rice, white"), t.search("white rice").first!.name); print("SEARCH", ["grilled chicken breast","white rice","banana","burrito bowl","greek yogurt","cheese pizza"].map { t.search($0, limit: 3).map(\.name) })
        XCTAssertEqual(Portion(t.search("banana").first!, grams: 200).facts.calories, t.search("banana").first!.per100.calories * 2)
        XCTAssertTrue(t.search("chicken", limit: 5).allSatisfy { !$0.name.contains("meatless") && !$0.name.contains("tail") && !$0.name.contains("back") })
        XCTAssertTrue(t.search("meatless chicken").first!.name.contains("meatless"))
        XCTAssertTrue(t.search("zzqx").isEmpty)
    }

    func testTypedFood() throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Habiscus/foods.tsv")
        let t = FoodTable(text: try String(contentsOf: file, encoding: .utf8))
        func names(_ s: String) -> [String] { TypedFood.read(s, in: t).map(\.name) }
        func first(_ s: String) -> String { t.search(s).first?.name ?? "" }
        XCTAssertEqual(names("pork and vegetable dumplings"), ["pork and vegetable dumplings"])
        XCTAssertEqual(names("pork and vegetable dumplings, egg, seaweed"), ["pork and vegetable dumplings", "egg", "seaweed"])
        XCTAssertEqual(names("mac and cheese"), ["mac and cheese"]); XCTAssertEqual(names("ham and cheese sandwich"), ["ham and cheese sandwich"])
        XCTAssertEqual(names("steak and salad"), ["steak", "salad"]); XCTAssertEqual(names("grilled chicken and 2 eggs"), ["grilled chicken", "eggs"])
        XCTAssertEqual(names(" , and "), []); XCTAssertEqual(names(""), [])

        for d in ["pork and vegetable dumplings", "pork dumplings", "dumplings", "mandu", "boiled dumplings", "potstickers"] { XCTAssertEqual(first(d), "Wonton, dumpling or pot sticker, steamed", d) }
        XCTAssertEqual(first("fried dumplings"), "Wonton, dumpling or pot sticker, fried"); XCTAssertTrue(first("vegetable dumplings").contains("no meat"), first("vegetable dumplings"))

        // What the photo model calls things: the sauce isn't the dish.
        XCTAssertEqual(first("dumplings with sauce"), "Wonton, dumpling or pot sticker, steamed"); XCTAssertEqual(first("tofu"), "Soybean curd")

        func grams(_ s: String) -> Double? { TypedFood.parse(s).grams }
        XCTAssertEqual(grams("200g chicken"), 200); XCTAssertEqual(grams("chicken 200 g"), 200); XCTAssertEqual(grams("1/2 lb beef")!, 226.8, accuracy: 0.1)
        XCTAssertEqual(grams("2 eggs"), 100); XCTAssertEqual(grams("10 dumplings"), 250); XCTAssertEqual(grams("1 ½ cups of rice"), 240); XCTAssertEqual(grams("a dozen wings"), 420)
        XCTAssertNil(grams("3 egg rolls")); XCTAssertNil(grams("dumplings")); XCTAssertEqual(TypedFood.parse("3 egg rolls").count, 3)
        XCTAssertEqual(TypedFood.parse("a bowl of ramen"), .init(name: "ramen", count: 1))

        // Your amount wins, then the photo, then a usual serving.
        let d = t.search("dumplings").first!
        XCTAssertEqual(Portion(.parse("10 dumplings"), d, seen: 90).grams, 250); XCTAssertEqual(Portion(.parse("dumplings"), d, seen: 90).grams, 90)
        XCTAssertEqual(Portion(.parse("dumplings"), d).grams, 75); XCTAssertEqual(Portion(.parse("pork dumplings"), d).said, "Pork dumplings")
        // Meals saved before this still open.
        let old = try JSONEncoder().encode(Portion(d))
        XCTAssertFalse(String(decoding: old, as: UTF8.self).contains("said")); XCTAssertNil(try JSONDecoder().decode(Portion.self, from: old).said)
    }

    func testReminders() {
        let s = AppSettings()
        let eve = ReminderPlanner.plan(settings: s, days: [:], now: date("2026-12-31 17:00"))
        XCTAssertEqual(eve.first?.date, date("2027-01-01 07:45"))
        XCTAssertLessThanOrEqual(eve.count, 59); XCTAssertEqual(eve.last?.id, "refill")
        XCTAssertEqual(Set(eve.map(\.id)).count, eve.count)

        var d = DayLog(key: "2027-01-01", goals: Goals())
        d.water = [.init(oz: 25)]; d.mood = .okay
        let p = ReminderPlanner.plan(settings: s, days: [d.key: d], now: date("2027-01-01 08:45"))
        let ids = p.map(\.id).filter { $0.hasPrefix("2027-01-01") }
        XCTAssertFalse(ids.contains("2027-01-01-water-540"))   // 10 oz pace met
        XCTAssertFalse(ids.contains("2027-01-01-water-660"))   // 21 oz pace met
        XCTAssertTrue(ids.contains("2027-01-01-water-780"))    // 32 oz not yet
        XCTAssertFalse(ids.contains { $0.contains("mood") })
    }

    func testOldFilesStillOpen() throws {
        let s = try Tolerant.decode(Data(#"{"onboarded":true,"goals":{"waterOz":100}}"#.utf8), over: AppSettings())
        XCTAssertTrue(s.onboarded); XCTAssertEqual(s.goals.waterOz, 100); XCTAssertEqual(s.goals.pages, 10)
        let d = full("2027-01-01")
        XCTAssertEqual(try Tolerant.decode(Tolerant.encode(d), over: DayLog(key: "", goals: Goals())).pagesTotal, 10)
    }
}

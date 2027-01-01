import XCTest
@testable import HabiscusCore

final class HabitTests: XCTestCase {
    func log(_ key: String, _ h: Habit, done: Bool = true) -> DayLog {
        var d = DayLog(key: key, goals: Goals(habits: [h])); d.set(h, done: done); return d
    }
    func done(_ h: Habit, _ keys: [String]) -> [String: DayLog] { Dictionary(uniqueKeysWithValues: keys.map { ($0, log($0, h)) }) }

    func testFrequency() {   // 2027-01-01 is a Friday
        XCTAssertTrue(Habit(frequency: .weekdays([6])).isDue("2027-01-01")); XCTAssertFalse(Habit(frequency: .weekdays([6])).isDue("2027-01-02"))
        let every3 = Habit(frequency: .everyDays(3), startsOn: "2027-01-01")
        XCTAssertEqual((0..<8).map { every3.isDue(Day.adding($0, to: "2027-01-01")) }, [true, false, false, true, false, false, true, false])
        XCTAssertFalse(every3.isDue("2026-12-29"))
        var p = Habit(); p.paused = true; XCTAssertFalse(p.isDue("2027-01-01"))
        XCTAssertEqual(Habit(frequency: .weekdays([2, 3, 4, 5, 6])).frequencyText, "Weekdays")
    }
    func testKinds() {
        var d = DayLog(key: "2027-01-01", goals: Goals())
        let steps = Habit(title: "Skin", kind: .steps, steps: ["A", "B"]), count = Habit(title: "Blocks", kind: .count, target: 2)
        d.toggle(steps, step: "A"); XCTAssertFalse(d.isDone(steps)); XCTAssertEqual(d.progress(steps), 1)
        d.toggle(steps, step: "B"); XCTAssertTrue(d.isDone(steps))
        d.toggle(steps, step: "A"); d.toggle(steps, step: "B"); XCTAssertTrue(d.habits.isEmpty)
        d.set(count, amount: 1); XCTAssertFalse(d.isDone(count)); d.set(count, amount: 2); XCTAssertTrue(d.isDone(count))
        d.set(count, amount: -1); XCTAssertEqual(d.progress(count), 0)
    }
    func testOnlyRequiredHabitsDecideAFullDay() {
        var h = Habit(title: "Skin"), d = CoreTests().full("2027-01-01")
        d.goals.habits = [h]; XCTAssertTrue(d.isComplete)
        h.required = true; d.goals.habits = [h]; XCTAssertFalse(d.isComplete); XCTAssertEqual(d.neededCount, 7)
        d.set(h, done: true); XCTAssertTrue(d.isComplete)
        h.frequency = .weekdays([2]); d.goals.habits = [h]; d.habits = [:]; XCTAssertTrue(d.isComplete)   // not due on a Friday
        h.frequency = .perWeek(3); d.goals.habits = [h]; XCTAssertTrue(d.isComplete)
    }
    func testStreaks() {
        let daily = Habit(title: "x")
        XCTAssertEqual(HabitStats.streak(daily, days: done(daily, ["2027-01-01", "2027-01-02", "2027-01-03"]), today: "2027-01-04"), 3)
        XCTAssertEqual(HabitStats.streak(daily, days: done(daily, ["2027-01-01", "2027-01-03"]), today: "2027-01-03"), 1)
        let mwf = Habit(title: "x", frequency: .weekdays([2, 4, 6]))
        XCTAssertEqual(HabitStats.streak(mwf, days: done(mwf, ["2027-01-01", "2027-01-04", "2027-01-06"]), today: "2027-01-07"), 3)
        let weekly = Habit(title: "x", frequency: .perWeek(2))
        let d = done(weekly, ["2027-01-04", "2027-01-10", "2027-01-11", "2027-01-12", "2027-01-18"])
        XCTAssertEqual(HabitStats.weekStart("2027-01-10"), "2027-01-04"); XCTAssertEqual(HabitStats.weekStart("2027-01-11"), "2027-01-11")
        XCTAssertEqual(HabitStats.timesThisWeek(weekly, days: d, on: "2027-01-20"), 1)
        XCTAssertEqual(HabitStats.streak(weekly, days: d, today: "2027-01-20"), 2)
        XCTAssertEqual(HabitStats.streak(daily, days: [:], today: "2027-01-01"), 0)
    }
    func testReminders() {
        let now = CoreTests().date("2027-01-04 12:00")
        var s = AppSettings(), h = Habit(title: "Night skincare", icon: "🌙", times: [30, 1290]); h.remind = true
        s.reminders = []; s.goals.habits = [h]
        func plan(_ days: [String: DayLog] = [:], at: Date? = nil) -> [PlannedNotification] { ReminderPlanner.plan(settings: s, days: days, now: at ?? now) }
        // 12:30 AM belongs to the night before.
        XCTAssertEqual(plan().prefix(2).map(\.date), [CoreTests().date("2027-01-04 21:30"), CoreTests().date("2027-01-05 00:30")])
        XCTAssertEqual(plan()[0].title, "🌙 Night skincare"); XCTAssertEqual(plan()[0].habit, h.id)
        XCTAssertEqual(plan(at: CoreTests().date("2027-01-05 00:10"))[0].date, CoreTests().date("2027-01-05 00:30"))
        XCTAssertEqual(plan(["2027-01-04": log("2027-01-04", h)])[0].date, CoreTests().date("2027-01-05 21:30"))
        h.remind = false; s.goals.habits = [h]; XCTAssertTrue(plan().isEmpty)
        h.remind = true; h.times = [1290]; h.frequency = .perWeek(1); s.goals.habits = [h]
        XCTAssertEqual(plan(["2027-01-04": log("2027-01-04", h)])[0].date, CoreTests().date("2027-01-11 21:30"))
    }
    func testFilesRoundTrip() throws {
        var s = AppSettings(); s.goals.habits = Habit.ideas
        XCTAssertEqual(try Tolerant.decode(Tolerant.encode(s), over: AppSettings()), s)
        let short = try Tolerant.decode(Data(#"{"goals":{"habits":[{"title":"Floss","frequency":{"perWeek":{"_0":3}}}]}}"#.utf8), over: AppSettings())
        XCTAssertEqual(short.goals.habits[0].weeklyGoal, 3); XCTAssertEqual(short.goals.habits[0].goal, 1)
        // A day keeps the habits it was logged with.
        let d = log("2027-01-01", Habit(title: "Old"))
        XCTAssertEqual(try Tolerant.decode(Tolerant.encode(d), over: DayLog(key: "", goals: s.goals)).goals.habits.map(\.title), ["Old"])
    }
}

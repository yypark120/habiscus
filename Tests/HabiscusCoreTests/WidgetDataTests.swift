import XCTest
@testable import HabiscusCore

final class WidgetDataTests: XCTestCase {
    private var c: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/Detroit")!; return c }
    private func at(_ d: Int, _ h: Int, _ m: Int = 0) -> Date { c.date(from: .init(year: 2027, month: 1, day: d, hour: h, minute: m))! }

    func testEveryCreatureVisitsTwiceADay() {
        let day = stride(from: 0, to: 24, by: 2).map { WidgetData.creature(at: at(5, $0), calendar: c) }
        XCTAssertEqual(Set(day.prefix(6)).count, 6); XCTAssertEqual(Array(day.prefix(6)), Array(day.suffix(6)))
        XCTAssertEqual(WidgetData.creature(at: at(5, 9, 59), calendar: c), WidgetData.creature(at: at(5, 8), calendar: c))
        XCTAssertNotEqual(WidgetData.creature(at: at(6, 8), calendar: c), day[4], "a new order each day")
    }
    func testMomentsAreHourlyAndCatchTheNewDay() {
        let g = WidgetData(days: [.init(begins: at(5, 3, 30), title: "Day 5"), .init(begins: at(6, 3, 30), title: "Day 6")])
        let m = g.moments(from: at(5, 20, 10), hours: 12, calendar: c)
        XCTAssertEqual(m.first, at(5, 20, 10)); XCTAssertEqual(m.count, 14); XCTAssertTrue(m.contains(at(6, 3, 30))); XCTAssertEqual(m, m.sorted())
        XCTAssertEqual(g.day(at: at(6, 3))?.title, "Day 5"); XCTAssertEqual(g.day(at: at(6, 4))?.title, "Day 6"); XCTAssertEqual(g.day(at: at(4, 4))?.title, "Day 5")
    }
    func testDaysAhead() {
        var s = AppSettings(); s.starts = ["2027-01-05"]
        let before = WidgetData(settings: s, days: [:], today: "2027-01-03")
        XCTAssertEqual(before.days.map(\.title), ["Starts in 2 days", "Starts tomorrow", "Day 1", "Day 1"], "an empty first day doesn't count")
        var log = DayLog(key: "2027-01-05", goals: s.goals)
        XCTAssertEqual(WidgetData(settings: s, days: [log.key: log], today: log.key).days[0].done, 0)
        log.water = [.init(oz: log.goals.waterOz / 2)]
        let half = WidgetData(settings: s, days: [log.key: log], today: log.key).days
        XCTAssertEqual(half[0].waterShare, 0.5, accuracy: 0.02); XCTAssertEqual(half[1].waterShare, 0, "water starts again the next day")
        XCTAssertEqual(half[0].tasks.map(\.id), log.goals.tasks.map(\.rawValue)); XCTAssertEqual(half[0].needed, log.neededCount)
    }
}

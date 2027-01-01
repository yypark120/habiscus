import XCTest
@testable import HabiscusCore

final class DaypartTests: XCTestCase {
    private func part(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ m: Int = 0, _ zone: String = "America/Detroit") -> Daypart {
        let z = TimeZone(identifier: zone)!
        var c = Calendar(identifier: .gregorian); c.timeZone = z
        return .at(c.date(from: .init(year: y, month: mo, day: d, hour: h, minute: m))!, zone: z)
    }
    func testWinterDay() { // Detroit, Jan 1: sunrise about 8:01 AM, sunset about 5:11 PM
        XCTAssertEqual([6, 8, 12, 17, 19].map { part(2027, 1, 1, $0) }, [.night, .morning, .midday, .evening, .night])
    }
    func testSummerDay() { // Detroit, Jun 21: sunrise about 5:56 AM, sunset about 9:13 PM
        XCTAssertEqual([4, 6, 13, 21, 23].map { part(2027, 6, 21, $0) }, [.night, .morning, .midday, .evening, .night])
    }
    func testSunriseMatchesTheAlmanac() {
        // The sun's centre is 0.83° under the horizon at sunrise and sunset.
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/Detroit")!
        for (mo, d, h, m) in [(1, 1, 8, 1), (1, 1, 17, 11), (6, 21, 5, 56), (6, 21, 21, 13)] {
            let s = Sun.position(c.date(from: .init(year: 2027, month: mo, day: d, hour: h, minute: m))!, latitude: 42.33, longitude: -83.05)
            XCTAssertEqual(s.height, -0.83, accuracy: 0.5, "\(mo)/\(d) \(h):\(m)")
        }
    }
    func testOtherPlaces() {
        XCTAssertEqual(part(2027, 1, 1, 12, 0, "Australia/Sydney"), .midday)
        XCTAssertEqual(part(2027, 6, 21, 0, 0, "Europe/London"), .night)
        XCTAssertEqual(part(2027, 1, 1, 12, 0, "GMT"), .midday)   // not in the table
    }
    func testEveryZoneInTheTableReads() {
        for l in ZonePlaces.table.split(separator: "\n") { XCTAssertNotNil(ZonePlaces.find(String(l.split(separator: " ")[0])), String(l)) }
        XCTAssertEqual(ZonePlaces.find("America/Detroit")!.latitude, 42.3, accuracy: 0.1)
    }
    func testFollowingTheIPhone() {
        XCTAssertEqual(Daypart.night.fitting(dark: false), .evening); XCTAssertEqual(Daypart.midday.fitting(dark: true), .night); XCTAssertEqual(Daypart.morning.fitting(dark: false), .morning)
    }

    private func orb(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ m: Int = 0, _ part: Daypart = .midday) -> Orb {
        let zone = TimeZone(identifier: "America/Detroit")!
        var c = Calendar(identifier: .gregorian); c.timeZone = zone
        return .at(c.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: m))!, daypart: part, zone: zone)
    }
    /// Detroit, January 1, 2027: sunrise 8:01 AM, sunset 5:10 PM.
    func testSunCrossesTheSky() {
        XCTAssertEqual(orb(2027, 1, 1, 8, 1).along, 0, accuracy: 0.01)
        XCTAssertEqual(orb(2027, 1, 1, 12, 36).along, 0.5, accuracy: 0.01)
        XCTAssertEqual(orb(2027, 1, 1, 17, 10).along, 1, accuracy: 0.01)
        // Light mode at night keeps the sun at the side it went down on, then the side it comes up on.
        XCTAssertEqual(orb(2027, 1, 1, 21, 0, .evening).along, 1); XCTAssertEqual(orb(2027, 1, 1, 5, 0, .evening).along, 0)
    }
    func testMoonCrossesTheNight() {
        XCTAssertEqual(orb(2027, 1, 1, 17, 12, .night).along, 0, accuracy: 0.01)
        XCTAssertEqual(orb(2027, 1, 2, 0, 36, .night).along, 0.5, accuracy: 0.01)
        XCTAssertTrue(orb(2027, 1, 1, 22, 0, .night).isMoon); XCTAssertFalse(orb(2027, 1, 1, 12).isMoon)
        // New moon January 7, 2027. Full moon January 22.
        XCTAssertLessThan(orb(2027, 1, 7, 15, 0, .night).lit, 0.02); XCTAssertGreaterThan(orb(2027, 1, 22, 7, 0, .night).lit, 0.98)
        XCTAssertTrue(orb(2027, 1, 14, 20, 0, .night).waxing); XCTAssertFalse(orb(2027, 1, 1, 20, 0, .night).waxing)
    }
}

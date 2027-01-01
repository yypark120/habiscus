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
}

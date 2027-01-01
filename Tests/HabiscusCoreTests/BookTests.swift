import XCTest
@testable import HabiscusCore

final class BookTests: XCTestCase {
    let today = "2027-02-01"
    func read(_ t: String, _ rating: Int? = nil, on: String? = "2027-01-30") -> Book { Book(title: t, finishedOn: on, rating: rating) }
    func similar(_ i: [Topic], _ b: [Book] = [], passed: [String] = [], nonfiction: Bool = true, page: Int = 0) -> [BookPick] {
        BookPicker.similar(interests: i, books: b, passed: passed, nonfiction: nonfiction, today: today, page: page)
    }
    func contrast(_ i: [Topic], _ b: [Book] = [], page: Int = 0) -> [BookPick] {
        BookPicker.contrasting(interests: i, books: b, passed: [], nonfiction: true, today: today, page: page)
    }

    func testCatalogIsSound() {
        let titles = BookPicker.catalog.map(\.title)
        XCTAssertEqual(Set(titles).count, titles.count)
        for b in BookPicker.catalog { XCTAssertFalse(b.topics.isEmpty); if let c = b.counter { XCTAssertTrue(titles.contains(c), c) } }
        for t in Topic.allCases { XCTAssertGreaterThanOrEqual(BookPicker.catalog.filter { $0.topics[0] == t }.count, 30, t.rawValue) }
    }
    func testDescriptions() {
        for b in BookPicker.catalog {
            XCTAssertGreaterThanOrEqual(b.about.components(separatedBy: ". ").count, 2, b.title)
            XCTAssertTrue(b.about.hasSuffix("."), b.title)
            XCTAssertTrue((90...220).contains(b.about.count), b.title)
        }
        XCTAssertEqual(Set(BookPicker.catalog.map(\.about)).count, BookPicker.catalog.count)
    }
    func testInterestsLead() {
        let p = similar([.design, .nature])
        XCTAssertEqual(p.count, 3)
        for b in p { XCTAssertFalse(Set(b.book.topics).isDisjoint(with: [.design, .nature]), b.book.title) }
        XCTAssertTrue(p[0].why.hasPrefix("You chose"))
        XCTAssertTrue(similar([]).isEmpty)
        XCTAssertTrue(Set(similar([.design, .nature], page: 1).map(\.id)).isDisjoint(with: p.map(\.id)))
    }
    func testRatingsMoveThePicks() {
        let liked = BookPicker.taste(interests: [.design], books: [read("Entangled Life", 1)], passed: [], today: today)
        XCTAssertGreaterThan(liked.score[.nature]!, liked.score[.design]!)
        XCTAssertEqual(similar([.design], [read("Entangled Life", 1)])[0].why, "Because you read Entangled Life")
        let hated = [read("Entangled Life", -1)]
        XCTAssertFalse((similar([.design], hated) + contrast([.design], hated)).contains { $0.book.topics.contains(.nature) })
    }
    func testOldReadingFades() {
        func nature(_ day: String) -> Double { BookPicker.taste(interests: [], books: [read("Entangled Life", 1, on: day)], passed: [], today: today).score[.nature]! }
        XCTAssertEqual(nature("2026-11-03"), nature(today) / 2, accuracy: 0.001)   // 90 days
    }
    func testKnownAndPassedStayOut() {
        let first = similar([.habits])[0].book.title
        XCTAssertFalse(similar([.habits], passed: [first]).contains { $0.book.title == first })
        XCTAssertFalse(similar([.habits], [read(first.uppercased() + ": A Subtitle")]).contains { $0.book.title == first })
    }
    func testContrast() {
        XCTAssertEqual(contrast([.habits], [read("Atomic Habits", 1)])[0].book.title, "Four Thousand Weeks")
        let p = contrast([.design, .technology])
        XCTAssertEqual(p.count, 2)
        for b in p { XCTAssertFalse([.design, .technology].contains(b.book.topics[0]), b.book.title); XCTAssertEqual(b.why, b.book.topics[0].label) }
        XCTAssertTrue(Set(similar([.design, .technology]).map(\.id)).isDisjoint(with: p.map(\.id)))
    }
    func testFictionOnlyWhenAllowed() {
        XCTAssertFalse(similar([.fiction, .history]).contains { $0.book.topics.contains(.fiction) })
        XCTAssertTrue(similar([.fiction], nonfiction: false).contains { $0.book.topics[0] == .fiction })
    }
}

import XCTest
@testable import HabiscusCore

final class ShelfTests: XCTestCase {
    func testSearchWords() {
        func w(_ t: String, _ a: String) -> String { Shelf.words(title: t, author: a) }
        XCTAssertEqual(w("Deep Work", "Cal Newport"), "Deep Work Newport")
        XCTAssertEqual(w("The Mythical Man-Month", "Frederick P. Brooks Jr."), "The Mythical Man-Month Brooks")
        XCTAssertEqual(w("Noise", "Daniel Kahneman, Olivier Sibony and Cass R. Sunstein"), "Noise Kahneman")
        XCTAssertEqual(w("Inspired: How to (really) ship?", "Marty Cagan with Chris Jones"), "Inspired How to really ship Cagan")
        XCTAssertEqual(w("My zine", ""), "My zine")
    }
    func testLinks() {
        XCTAssertEqual(Shelf.campus.link(title: "Deep Work", author: "Cal Newport")?.absoluteString, "https://search.lib.umich.edu/catalog?query=Deep%20Work%20Newport")
        XCTAssertEqual(Shelf.city.link(title: "Either/Or", author: "")?.absoluteString, "https://aadl.org/search/catalog/Either%20Or")
        for b in BookPicker.catalog { for s in Shelf.allCases { XCTAssertEqual(s.link(title: b.title, author: b.author)?.scheme, "https", b.title) } }
    }
}

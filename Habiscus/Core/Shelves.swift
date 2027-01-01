import Foundation

/// Places near campus to find a book. Each one is a search page on the library's own site.
enum Shelf: CaseIterable {
    case campus, campusDigital, city, otherLibraries

    var name: String {
        switch self {
        case .campus: "U-M Library"
        case .campusDigital: "U-M OverDrive"
        case .city: "Ann Arbor District Library"
        case .otherLibraries: "Interlibrary loan"
        }
    }
    var offers: String {
        switch self {
        case .campus: "Print books and ebooks"
        case .campusDigital: "Ebooks and audiobooks"
        case .city: "Free card if you live in Ann Arbor"
        case .otherLibraries: "If U-M doesn't have it"
        }
    }
    var icon: String {
        switch self {
        case .campus: "building.columns"
        case .campusDigital: "headphones"
        case .city: "books.vertical"
        case .otherLibraries: "shippingbox"
        }
    }

    func link(title: String, author: String) -> URL? {
        let words = Self.words(title: title, author: author)
        func search(_ page: String) -> URL? {
            var c = URLComponents(string: page); c?.queryItems = [.init(name: "query", value: words)]; return c?.url
        }
        switch self {
        case .campus: return search("https://search.lib.umich.edu/catalog")
        case .campusDigital: return search("https://umich.overdrive.com/search")
        case .city: return URL(string: "https://aadl.org/search/catalog")?.appending(path: words.replacingOccurrences(of: "/", with: " "))
        case .otherLibraries: return URL(string: "https://www.lib.umich.edu/find-borrow-request/borrow-and-return/interlibrary-loan-services-ill")
        }
    }

    /// The title and the first author's last name. Full names miss books that libraries list with other initials.
    static func words(title: String, author: String) -> String {
        var first = author
        for cut in [",", " and ", " with ", " & "] { first = first.components(separatedBy: cut)[0] }
        let last = first.split(separator: " ").last { !["Jr.", "Jr", "Sr.", "II", "III", "PhD"].contains(String($0)) }.map(String.init) ?? ""
        // These mean something to the library's search box.
        let plain = String(title.map { ":()[]\"*?".contains($0) ? " " : $0 })
        return (plain + " " + last).split(separator: " ").joined(separator: " ")
    }
}

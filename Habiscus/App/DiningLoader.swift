import SwiftUI
import WebKit

/// Downloads menus from dining.umich.edu and keeps them for offline use.
/// The site only answers real browsers, so a web view opens it the way Safari would.
@MainActor @Observable
final class DiningLoader: NSObject {
    static let shared = DiningLoader()
    enum Problem: Equatable { case offline, needsCheck, changed }

    private(set) var menus: [String: [DiningHall: HallMenu]] = [:]
    /// Menus being downloaded, and what went wrong with the last try, by "date|hall".
    private var busy: Set<String> = []
    private var problems: [String: Problem] = [:]
    func isLoading(_ date: String, _ hall: DiningHall? = nil) -> Bool { hall.map { busy.contains(Self.id(date, $0)) } ?? busy.contains { $0.hasPrefix(date) } }
    func problem(_ date: String, _ hall: DiningHall) -> Problem? { problems[Self.id(date, hall)] }
    private static func id(_ date: String, _ hall: DiningHall) -> String { "\(date)|\(hall.rawValue)" }
    @ObservationIgnored private var jobs: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var opening: Task<Problem?, Never>?
    /// When an unposted menu was last checked, so paging past it doesn't ask again each time.
    @ObservationIgnored private var unposted: [String: Date] = [:]
    @ObservationIgnored private(set) lazy var web: WKWebView = {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .nonPersistent() // no cookies kept between launches
        let w = WKWebView(frame: .init(x: 0, y: 0, width: 390, height: 700), configuration: c)
        return w
    }()
    private static let home = URL(string: "https://dining.umich.edu/menus-locations/dining-halls/")!
    private let folder = URL.cachesDirectory.appending(path: "Menus")

    private func file(_ date: String) -> URL { folder.appending(path: "\(date).json") }

    /// Brings back a saved menu, if there is one. Quick enough to call while a screen opens.
    func restore(_ date: String) {
        guard menus[date] == nil, let data = try? Data(contentsOf: file(date)), let saved = try? JSONDecoder().decode([HallMenu].self, from: data) else { return }
        menus[date] = Dictionary(saved.compactMap { m in m.hall.map { ($0, m) } }, uniquingKeysWith: { $1 })
    }

    /// Loads the given halls for a date. Saved copies are used for 12 hours unless `fresh`.
    /// Each download is its own task, so leaving the screen or changing day can't cut one short, and no day waits for another.
    func load(_ halls: [DiningHall], date: String, fresh: Bool = false) async {
        restore(date)
        let age = (try? file(date).resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate).map { Date().timeIntervalSince($0) } ?? .infinity
        // Empty menus are checked again, since the dining site fills them in closer to the date.
        let wanted = halls.filter { h in
            let empty = (menus[date]?[h]?.meals ?? []).isEmpty, asked = unposted[Self.id(date, h)].map { Date().timeIntervalSince($0) < 600 } ?? false
            return fresh || (empty ? !asked : age > 12 * 3600)
        }
        let new = wanted.filter { jobs[Self.id(date, $0)] == nil }
        if !new.isEmpty {
            let ids = new.map { Self.id(date, $0) }
            busy.formUnion(ids)
            let job = Task { await fetch(new, date: date); for i in ids { jobs[i] = nil; busy.remove(i) } }
            for i in ids { jobs[i] = job; problems[i] = nil }
        }
        for h in wanted { await jobs[Self.id(date, h)]?.value }
    }

    /// Gets the next week ready, one day at a time, so paging ahead doesn't wait.
    func warm(_ hall: DiningHall, from date: String) async {
        for n in 1...6 where !Task.isCancelled {
            await load([hall], date: Day.adding(n, to: date))
            if problem(Day.adding(n, to: date), hall) != nil { return }
        }
    }

    private func fetch(_ halls: [DiningHall], date: String) async {
        func fail(_ p: Problem) { for h in halls { problems[Self.id(date, h)] = p } }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let p = await openSite() { fail(p); return }
        var asked = date
        #if DEBUG
        if let d = Demo.value("-menuday"), date <= Day.key(for: Date()) { asked = d } // another day's menu, shown as today's
        #endif
        do {
            let out = try await web.callAsyncJavaScript(DiningScript.source, arguments: ["slugs": halls.map(\.rawValue), "date": asked], contentWorld: .defaultClient)
            let got = try HallMenu.parse(out as? String ?? "")
            for m in got where m.error == nil {
                guard let h = m.hall else { continue }
                menus[date, default: [:]][h] = m
                unposted[Self.id(date, h)] = (m.meals ?? []).isEmpty ? Date() : nil
            }
            if got.allSatisfy({ $0.error != nil }) { fail(.changed); return }
            try? JSONEncoder().encode(Array(menus[date, default: [:]].values)).write(to: file(date), options: .atomic)
        } catch { fail(.changed) }
    }

    private func isReady() async -> Bool {
        (try? await web.evaluateJavaScript("location.host === 'dining.umich.edu' && !!document.querySelector('a[href*=\"/dining-halls/mosher-jordan\"]')")) as? Bool ?? false
    }

    /// Opens the site once, however many downloads are waiting for it. Returns what went wrong, if anything.
    private func openSite() async -> Problem? {
        if await isReady() { return nil }
        if let opening { return await opening.value }
        let job = Task { await open() }
        opening = job
        defer { opening = nil }
        return await job.value
    }
    private func open() async -> Problem? {
        if web.superview == nil, let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first {
            web.isUserInteractionEnabled = false; web.accessibilityElementsHidden = true
            window.insertSubview(web, at: 0) // behind everything; a detached web view is paused by iOS
        }
        web.load(URLRequest(url: Self.home, timeoutInterval: 20))
        for _ in 0..<200 {
            try? await Task.sleep(for: .milliseconds(100))
            if await isReady() { return nil }
        }
        let title = (try? await web.evaluateJavaScript("document.title")) as? String ?? ""
        return title.isEmpty ? .offline : .needsCheck
    }
}

/// Shows the dining site itself, for when it wants a person to tap something.
struct DiningSite: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView { let w = DiningLoader.shared.web; w.removeFromSuperview(); w.isUserInteractionEnabled = true; w.accessibilityElementsHidden = false; return w }
    func updateUIView(_ v: WKWebView, context: Context) {}
}

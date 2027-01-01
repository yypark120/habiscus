import SwiftUI
import WebKit

/// Downloads menus from dining.umich.edu and keeps them for offline use.
/// The site only answers real browsers, so a web view opens it the way Safari would.
@MainActor @Observable
final class DiningLoader: NSObject {
    static let shared = DiningLoader()
    enum Problem: Equatable { case offline, needsCheck, changed }

    private(set) var menus: [String: [DiningHall: HallMenu]] = [:]
    private(set) var loading = false
    private(set) var problem: Problem?
    @ObservationIgnored private(set) lazy var web: WKWebView = {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .nonPersistent() // no cookies kept between launches
        let w = WKWebView(frame: .init(x: 0, y: 0, width: 390, height: 700), configuration: c)
        return w
    }()
    private static let home = URL(string: "https://dining.umich.edu/menus-locations/dining-halls/")!
    private let folder = URL.cachesDirectory.appending(path: "Menus")

    private func file(_ date: String) -> URL { folder.appending(path: "\(date).json") }

    /// Loads the given halls for a date. Saved copies are used for 12 hours unless `fresh`.
    /// Requests run one at a time in their own task, so leaving the screen or changing day can't cut one short.
    func load(_ halls: [DiningHall], date: String, fresh: Bool = false) async {
        let before = last
        let job = Task { await before?.value; await fetch(halls, date: date, fresh: fresh) }
        last = job
        await job.value
    }
    @ObservationIgnored private var last: Task<Void, Never>?

    private func fetch(_ halls: [DiningHall], date: String, fresh: Bool) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if menus[date] == nil, let data = try? Data(contentsOf: file(date)), let saved = try? JSONDecoder().decode([HallMenu].self, from: data) {
            menus[date] = Dictionary(saved.compactMap { m in m.hall.map { ($0, m) } }, uniquingKeysWith: { $1 })
        }
        let age = (try? file(date).resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate).map { Date().timeIntervalSince($0) } ?? .infinity
        // Empty menus are checked again, since the dining site fills them in closer to the date.
        let wanted = halls.filter { h in fresh || age > 12 * 3600 || (menus[date]?[h]?.meals ?? []).isEmpty }
        guard !wanted.isEmpty else { problem = nil; return }
        loading = true; problem = nil
        defer { loading = false }
        guard await openSite() else { return }
        do {
            let out = try await web.callAsyncJavaScript(DiningScript.source, arguments: ["slugs": wanted.map(\.rawValue), "date": date], contentWorld: .defaultClient)
            let got = try HallMenu.parse(out as? String ?? "")
            for m in got where m.error == nil { if let h = m.hall { menus[date, default: [:]][h] = m } }
            if got.allSatisfy({ $0.error != nil }) { problem = .changed; return }
            try? JSONEncoder().encode(Array(menus[date, default: [:]].values)).write(to: file(date), options: .atomic)
        } catch { problem = .changed }
    }

    private func isReady() async -> Bool {
        (try? await web.evaluateJavaScript("location.host === 'dining.umich.edu' && !!document.querySelector('a[href*=\"/dining-halls/mosher-jordan\"]')")) as? Bool ?? false
    }

    private func openSite() async -> Bool {
        if await isReady() { return true }
        if web.superview == nil, let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first {
            web.isUserInteractionEnabled = false; web.accessibilityElementsHidden = true
            window.insertSubview(web, at: 0) // behind everything; a detached web view is paused by iOS
        }
        web.load(URLRequest(url: Self.home, timeoutInterval: 20))
        for _ in 0..<50 {
            try? await Task.sleep(for: .milliseconds(400))
            if await isReady() { return true }
        }
        let title = (try? await web.evaluateJavaScript("document.title")) as? String ?? ""
        problem = title.isEmpty ? .offline : .needsCheck
        return false
    }
}

/// Shows the dining site itself, for when it wants a person to tap something.
struct DiningSite: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView { let w = DiningLoader.shared.web; w.removeFromSuperview(); w.isUserInteractionEnabled = true; w.accessibilityElementsHidden = false; return w }
    func updateUIView(_ v: WKWebView, context: Context) {}
}

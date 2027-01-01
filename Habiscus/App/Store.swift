import Observation
import SwiftUI
import UIKit
import UserNotifications
import WidgetKit

/// All app data. One JSON file per day plus settings and books, kept in Documents so they show up
/// in the Files app and can be copied out.
@MainActor @Observable
final class Store {
    static let shared = Store()

    private(set) var settings = AppSettings()
    private(set) var days: [String: DayLog] = [:]
    private(set) var books: [Book] = []
    private(set) var today: String
    var saveError: String?
    /// Bumped when the last task of a day gets finished, to trigger the celebration.
    private(set) var blooms = 0

    @ObservationIgnored let root: URL
    private var photosDir: URL { root.appending(path: "Photos") }
    private var daysDir: URL { root.appending(path: "Days") }

    private init() {
        today = Day.key(for: Date(), rolloverHour: 3)
        var base = URL.documentsDirectory
        #if DEBUG
        if Demo.on { base = URL.temporaryDirectory.appending(path: "demo"); try? FileManager.default.removeItem(at: base) }
        #endif
        root = base
        for d in [photosDir, daysDir] { try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true) }
        load()
        #if DEBUG
        if Demo.on { Demo.fill(self) }
        #endif
        markAll()
        applyFeedback()
        refreshDay()
        share()
    }

    private var isDemo: Bool {
        #if DEBUG
        Demo.on
        #else
        false
        #endif
    }

    // MARK: Loading and saving

    /// The defaults, with your own starting values over them if you made a Habiscus/personal.json. It's kept out of Git.
    private func startingSettings() -> AppSettings {
        guard !isDemo, let url = Bundle.main.url(forResource: "personal", withExtension: "json"), let data = try? Data(contentsOf: url) else { return AppSettings() }
        do { return try Tolerant.decode(data, over: AppSettings()) } catch { saveError = "personal.json couldn't be read: \(error.localizedDescription)"; return AppSettings() }
    }

    private func load() {
        if !FileManager.default.fileExists(atPath: root.appending(path: "settings.json").path) { settings = startingSettings() }
        let file = root.appending(path: "settings.json")
        let old = (try? Data(contentsOf: file)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }.map { $0["revision"] == nil } ?? false
        settings = read(file, over: settings) ?? settings
        let shelf = root.appending(path: "books.json")
        if let data = try? Data(contentsOf: shelf) {
            let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
            do { books = try dec.decode([Book].self, from: data) } catch { setAside(shelf) }
        }
        let files = (try? FileManager.default.contentsOfDirectory(at: daysDir, includingPropertiesForKeys: nil)) ?? []
        for f in files where f.pathExtension == "json" {
            let key = f.deletingPathExtension().lastPathComponent
            if let d = read(f, over: DayLog(key: key, goals: Goals())) { days[key] = d }
        }
        if old { updateSettings { $0.modernize(today: today) } }
    }

    private func read<T: Codable>(_ url: URL, over fallback: T) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        do { return try Tolerant.decode(data, over: fallback) } catch {
            setAside(url)
            return nil
        }
    }
    /// Keeps an unreadable file under another name rather than writing over it.
    private func setAside(_ url: URL) {
        let aside = url.appendingPathExtension("unreadable-\(Int(Date().timeIntervalSince1970))")
        try? FileManager.default.moveItem(at: url, to: aside)
        saveError = "\(url.lastPathComponent) couldn't be read. It was kept as \(aside.lastPathComponent)."
    }

    private func write<T: Encodable>(_ value: T, _ url: URL) {
        do { try Tolerant.encode(value).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]); mark(url) }
        catch { saveError = "Couldn't save: \(error.localizedDescription)" }
    }

    /// Keeps the log out of iCloud Backup unless you turn that on. Saving replaces a file, so each save marks it again.
    private func mark(_ url: URL) {
        var u = url, v = URLResourceValues()
        v.isExcludedFromBackup = !settings.inBackups
        do { try u.setResourceValues(v) } catch { saveError = "Couldn't set the backup choice: \(error.localizedDescription)" }
    }
    private func markAll() {
        for u in [photosDir, daysDir, root.appending(path: "settings.json"), root.appending(path: "books.json")] where FileManager.default.fileExists(atPath: u.path) { mark(u) }
    }

    // MARK: Changing things

    func log(_ key: String) -> DayLog { days[key] ?? DayLog(key: key, goals: settings.goals) }

    func update(_ key: String, _ change: (inout DayLog) -> Void) {
        let before = log(key)
        var d = before
        change(&d)
        guard d != before else { return }
        days[key] = d
        write(d, daysDir.appending(path: "\(key).json"))
        if d.isComplete && !before.isComplete { blooms += 1; Feedback.play(.bloom) }
        else if d.doneCount > before.doneCount { Feedback.play(.wake) }
        Notifier.reschedule(self)
        share()
    }

    func updateSettings(_ change: (inout AppSettings) -> Void) {
        // Changed on a copy, because the change may itself read the settings.
        let before = settings
        var new = settings
        change(&new)
        guard new != before else { return }
        settings = new
        write(settings, root.appending(path: "settings.json"))
        if settings.inBackups != before.inBackups { markAll() }
        applyFeedback()
        if settings.rolloverHour != before.rolloverHour { refreshDay() }
        // Later days count too, since a meal can be added ahead.
        if settings.goals != before.goals { for k in days.keys where k >= today { update(k) { $0.goals = settings.goals } } }
        Notifier.reschedule(self)
        share()
    }

    @ObservationIgnored private var shared: WidgetData?
    /// Gives the widgets their numbers, when any of them changed.
    private func share() {
        let g = WidgetData(settings: settings, days: days, today: today)
        guard g != shared, let file = WidgetData.file else { return }
        do { try JSONEncoder().encode(g).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) } catch { return } // the log itself is safe, so this isn't worth an alert
        var u = file, v = URLResourceValues(); v.isExcludedFromBackup = true; try? u.setResourceValues(v)
        shared = g
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Puts every setting back to how it started. Your days, photos, books and day 1 stay.
    func resetSettings() {
        updateSettings { let old = $0; $0 = startingSettings(); $0.onboarded = old.onboarded; $0.starts = old.starts; $0.inBackups = old.inBackups }
    }

    /// Deletes everything you logged, then resets the settings. Day 1 becomes today.
    func eraseEverything() {
        let fm = FileManager.default
        do {
            for dir in [photosDir, daysDir] { for f in try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) { try fm.removeItem(at: f) } }
            let list = root.appending(path: "books.json")
            if fm.fileExists(atPath: list.path) { try fm.removeItem(at: list) }
        } catch { saveError = "Couldn't erase everything: \(error.localizedDescription)"; return }
        days = [:]; books = []
        resetSettings()
        updateSettings { $0.starts = [today] }
        share()
    }

    /// For SwiftUI controls that edit a setting directly.
    func bind<T>(_ path: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(get: { self.settings[keyPath: path] }, set: { v in self.updateSettings { $0[keyPath: path] = v } })
    }

    func saveBook(_ b: Book) {
        if let i = books.firstIndex(where: { $0.id == b.id }) { books[i] = b } else { books.insert(b, at: 0) }
        write(books, root.appending(path: "books.json"))
    }

    func hasReading(_ b: Book) -> Bool { days.values.contains { $0.reading.contains { $0.bookID == b.id } } }

    /// Takes a book off the list. The reading logged in it stays in your days unless `reading` is true.
    func deleteBook(_ id: UUID, reading: Bool = false) {
        if reading { for k in days.keys where days[k]!.reading.contains(where: { $0.bookID == id }) { update(k) { $0.reading.removeAll { $0.bookID == id } } } }
        books.removeAll { $0.id == id }
        write(books, root.appending(path: "books.json"))
    }

    func saveHabit(_ h: Habit) {
        updateSettings { s in if let i = s.goals.habits.firstIndex(where: { $0.id == h.id }) { s.goals.habits[i] = h } else { s.goals.habits.append(h) } }
    }
    func deleteHabit(_ id: UUID) { updateSettings { $0.goals.habits.removeAll { $0.id == id } } }

    func pagesRead(_ b: Book) -> Int {
        days.values.flatMap(\.reading).filter { $0.bookID == b.id }.reduce(0) { $0 + $1.pages }
    }

    /// "40 of 320 pages", "3 chapters read" or both, from what's been logged.
    func progress(_ b: Book) -> String {
        let read = pagesRead(b), chapters = days.values.flatMap(\.reading).filter { $0.bookID == b.id }.reduce(0) { $0 + ($1.chapters ?? 0) }
        let pages = b.totalPages.map { "\(read) of \($0) pages" } ?? "\(read) pages read"
        return chapters == 0 ? pages : "\(chapters) \(ReadingUnit.chapters.word(chapters)) read" + (read > 0 ? " · \(pages)" : "")
    }

    private func applyFeedback() {
        Feedback.sounds = settings.sounds
        Feedback.haptics = settings.haptics
        Feedback.strength = settings.hapticStrength
        Feedback.voices = settings.voices
        Feedback.volume = Float(settings.volume)
    }

    // MARK: The day

    var challenge: Challenge { Challenge(settings: settings, days: days, today: today) }

    func refreshDay(now: Date = Date()) {
        let k = Day.key(for: now, rolloverHour: settings.rolloverHour)
        if k != today { today = k; share() }
        // Save a snapshot for any earlier day that was logged but never saved.
        for (key, d) in days where key < today && d.hasContent && d.snapshot == nil { saveSnapshot(key) }
    }

    func saveSnapshot(_ key: String) {
        update(key) { $0.snapshot = Snapshot(savedAt: Date(), fields: settings.snapshotFields) }
    }

    // MARK: Food

    /// Average of the last week's weigh-ins, so one odd morning doesn't move the plan.
    var planWeight: Double {
        let recent = days.values.filter { $0.key <= today && Day.distance(from: $0.key, to: today) < 7 }.compactMap(\.weight)
        return recent.isEmpty ? (days.values.filter { $0.weight != nil }.max { $0.key < $1.key }?.weight ?? settings.startWeight) : recent.reduce(0, +) / Double(recent.count)
    }
    var targets: Targets { Targets(weightLb: planWeight, heightIn: settings.heightIn, plan: settings.food) }

    /// "520 of 2,100 cal", one per number being tracked. "At least" when some food was logged without that number.
    func progress(_ n: Nutrient, _ log: DayLog) -> String {
        let plan = settings.food, net = n == .carbs && plan.netCarbs
        let now = net ? max(0, log.total(.carbs) - log.total(.fiber)) : log.total(n)
        let some = [.sugar, .sodium].contains(n) && log.isPartial(n) ? "at least " : ""
        return some + "\(Int(now).formatted())" + (targets.amount(n).map { " of \($0.formatted())" } ?? "") + " \(n.unit)"
    }

    // MARK: Workouts

    private func past(_ path: KeyPath<DayLog, Session>, before key: String) -> [WorkoutPicker.Past] {
        days.values.compactMap { d in
            guard d.key < key, d[keyPath: path].minutes != nil, let p = d[keyPath: path].plan else { return nil }
            return .init(daysAgo: Day.distance(from: d.key, to: key), plan: p)
        }
    }

    func makePlan(_ task: TaskKind, key: String, variant: Int) -> WorkoutPlan {
        if task == .outdoor {
            let start = settings.outdoorStart
            if let start, variant == 0 { return start }
            return WorkoutPicker.fit(WorkoutPicker.outdoor(history: past(\.outdoor, before: key), mainHistory: past(\.main, before: key), variant: variant - (start == nil ? 0 : 1)), to: settings.goals.length(.outdoor))
        }
        let history = past(\.main, before: key), usable = settings.routines.filter { !$0.text.isEmpty }
        let mine: Routine? = switch settings.mainPlan {
        case .pick: nil
        case .rotate: WorkoutPicker.next(usable, history: history)
        case .week: usable.first { $0.id == settings.schedule[Day.weekday(key) - 1] }
        }
        if let mine, variant == 0 { return WorkoutPicker.parse(mine) }
        return WorkoutPicker.main(history: history, variant: variant - (mine == nil ? 0 : 1), equipment: settings.equipment, easyFirst: settings.mainPlan != .pick, skip: settings.skipFocuses, avoid: settings.avoidExercises)
    }

    func swapPlan(_ task: TaskKind, key: String) {
        let path = Self.path(task)
        let v = log(key)[keyPath: path].variant + 1
        let plan = makePlan(task, key: key, variant: v)
        update(key) { $0[keyPath: path].variant = v; $0[keyPath: path].plan = plan }
    }

    static func path(_ t: TaskKind) -> WritableKeyPath<DayLog, Session> { t == .outdoor ? \.outdoor : \.main }

    /// The weight used last time for an exercise, to show as a hint.
    func lastWeight(_ name: String, before key: String) -> Double? {
        days.values.filter { $0.key < key }.sorted { $0.key > $1.key }.lazy
            .compactMap { $0.main.plan?.exercises.first { $0.name == name && $0.weight != nil }?.weight }.first
    }

    // MARK: Photos

    enum PhotoSlot: Hashable { case progress, outfit, meal(UUID) }

    func savePhoto(_ image: UIImage, _ slot: PhotoSlot, key: String) {
        guard let name = storeImage(image, prefix: key) else { return }
        var old: String?
        update(key) { d in
            switch slot {
            case .progress: old = d.progressPhoto; d.progressPhoto = name
            case .outfit: old = d.outfitPhoto; d.outfitPhoto = name
            case .meal(let id):
                if let i = d.meals.firstIndex(where: { $0.id == id }) { old = d.meals[i].photo; d.meals[i].photo = name }
            }
        }
        if let old { deletePhoto(old) }
    }

    func storeImage(_ image: UIImage, prefix: String) -> String? {
        let side = max(image.size.width, image.size.height) * image.scale
        let k = min(1, 2000 / max(side, 1))
        let size = CGSize(width: image.size.width * image.scale * k, height: image.size.height * image.scale * k)
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1; fmt.opaque = true
        let small = UIGraphicsImageRenderer(size: size, format: fmt).image { _ in image.draw(in: .init(origin: .zero, size: size)) }
        let name = "\(prefix)-\(UUID().uuidString.prefix(8)).jpg"
        guard let data = small.jpegData(compressionQuality: 0.85) else { return nil }
        do {
            try data.write(to: photosDir.appending(path: name), options: [.atomic, .completeFileProtection])
            return name
        } catch { saveError = "Couldn't save the photo: \(error.localizedDescription)"; return nil }
    }

    func deletePhoto(_ name: String) { try? FileManager.default.removeItem(at: photosDir.appending(path: name)) }

    @ObservationIgnored private let cache = NSCache<NSString, UIImage>()

    /// Decodes at roughly the size needed, so scrolling through months of photos stays smooth.
    func image(_ name: String, maxPixels: Int) -> UIImage? {
        let id = "\(name)@\(maxPixels)" as NSString
        if let hit = cache.object(forKey: id) { return hit }
        let opts = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: maxPixels] as CFDictionary
        guard let src = CGImageSourceCreateWithURL(photosDir.appending(path: name) as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts) else { return nil }
        let img = UIImage(cgImage: cg)
        cache.setObject(img, forKey: id)
        return img
    }

    func previousPhoto(_ slot: PhotoSlot, before key: String) -> String? {
        let path: KeyPath<DayLog, String?> = slot == .progress ? \.progressPhoto : \.outfitPhoto
        return days.values.filter { $0.key < key && $0[keyPath: path] != nil }.max { $0.key < $1.key }?[keyPath: path]
    }

    /// Free signing lasts seven days. Nil in the simulator, where there is no profile.
    static let signingExpires: Date? = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let a = data.range(of: Data("<?xml".utf8)), let b = data.range(of: Data("</plist>".utf8)),
              let plist = try? PropertyListSerialization.propertyList(from: data[a.lowerBound..<b.upperBound], format: nil) as? [String: Any]
        else { return nil }
        return plist["ExpirationDate"] as? Date
    }()
}

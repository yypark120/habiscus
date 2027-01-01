#if DEBUG
import SwiftUI
import UIKit

/// Simulator-only sample data: launch with `-demo` and optionally `-tab journey -page Timelapse`.
/// Uses a temporary folder, never your real log.
@MainActor
enum Demo {
    nonisolated static var on: Bool { ProcessInfo.processInfo.arguments.contains("-demo") }
    /// Opens the plan importer straight away.
    static var importing: Bool { value("-import") != nil }
    nonisolated static func value(_ flag: String) -> String? {
        let a = ProcessInfo.processInfo.arguments
        return a.firstIndex(of: flag).flatMap { $0 + 1 < a.count ? a[$0 + 1] : nil }
    }

    /// `-hour 14.5` sets the sky to 2:30 PM today.
    nonisolated static var clock: Date? { value("-hour").flatMap(Double.init).map { Calendar.current.startOfDay(for: Date()) + $0 * 3600 } }

    static func fill(_ s: Store) {
        let n = 23
        s.updateSettings { $0.onboarded = value("-welcome") == nil; $0.starts = [Day.adding(-n, to: s.today)]; $0.sounds = false
            $0.goals.habits = value("-empty") == nil ? (value("-many") != nil ? Array(0..<9) : [0, 1, 4, 8]).map { Habit.ideas[$0] } : []
            if $0.goals.habits.count > 1 { $0.goals.habits[1].icon = "🌙"; $0.goals.habits[1].remind = true }
            $0.interests = value("-empty") == nil ? [.design, .data, .habits] : []
        }
        if value("-blank") != nil { return show(s) } // a phone with nothing logged yet
        let mine = s.settings.goals.habits
        let book = Book(title: "Sample Field Guide", author: "A. Writer", totalPages: 320)
        s.saveBook(book)
        if value("-empty") == nil { s.saveBook(Book(title: "Atomic Habits", author: "James Clear", totalPages: 320, finishedOn: Day.adding(-3, to: s.today), rating: 1)) }
        for i in 0...n {
            let key = Day.adding(i - n, to: s.today), isToday = i == n
            let main = s.makePlan(.main, key: key, variant: 0), out = s.makePlan(.outdoor, key: key, variant: 0)
            let shot = s.storeImage(picture(i, "photo-awake"), prefix: key), fit = s.storeImage(picture(i, "outdoor-awake"), prefix: key)
            s.update(key) { d in
                d.water = [.init(oz: isToday ? 56 : 128)]
                d.weight = 130 - Double(i) * 0.08 + sin(Double(i) * 1.9) * 0.9
                d.weight = (d.weight! * 10).rounded() / 10
                d.progressPhoto = shot; d.outfitPhoto = isToday ? nil : fit
                d.meals = [.init(at: Day.at(minutes: 510, on: key), name: "Eggs and toast", calories: 380), .init(at: Day.at(minutes: 760, on: key), name: "Chicken bowl", calories: 700, photo: fit, slot: "Lunch", place: "Sample Grill", rough: true)]
                d.outdoor.plan = out; d.outdoor.minutes = 48
                if !isToday && !(value("-miss") != nil && i == n - 1) {
                    d.main.plan = main; d.main.minutes = i == 9 ? 20 : 45
                    d.dietKept = true; d.mood = Mood.allCases[[0, 1, 0, 2, 1, 0][i % 6]]
                }
                for (n, h) in mine.enumerated() where (i + n) % 7 != 2 && !(isToday && n != 0) && h.isDue(key) && (h.weeklyGoal == nil || i % 3 == 0) { d.set(h, done: true) }
                d.reading = [.init(bookID: book.id, pages: isToday ? 4 : 12)]
            }
        }
        show(s)
    }

    private static func show(_ s: Store) {
        Feedback.haptics = false
        if value("-finish") != nil { Task { await finish(s) } }
        if let c = value("-case") { s.updateSettings { change(&$0, c) } }
        if let t = value("-tab").flatMap(Router.Tab.init) { Router.shared.tab = t }
        if value("-sheet") == "meal" { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { Router.shared.sheet = .meal(s.today) } }
        if let slot = (["progress": .progress, "outfit": .outfit] as [String: Store.PhotoSlot])[value("-sheet") ?? ""] { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { Router.shared.sheet = .photo(slot, s.today) } }
        if value("-sheet") == "habits" { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { Router.shared.sheet = .habits } }
        if value("-to") == "habits" { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { Router.shared.openHabits() } }
        if let k = value("-open").flatMap(Reminder.Kind.init) { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { Router.shared.open(k) } }
    }

    /// Finishes one task after another, to watch what each creature does: `-blank 1 -finish 1`.
    private static func finish(_ s: Store) async {
        let g = s.settings.goals, pic = s.storeImage(picture(0, "photo-awake"), prefix: s.today)
        for t in TaskKind.allCases {
            try? await Task.sleep(for: .seconds(3))
            s.update(s.today) { d in
                switch t {
                case .water: d.water = [.init(oz: g.waterOz)]
                case .main: d.main.minutes = g.length(.main)
                case .outdoor: d.outdoor.minutes = g.length(.outdoor)
                case .diet: d.dietKept = true
                case .reading: d.reading = [.init(bookID: UUID(), pages: g.readGoal)]
                case .photo: d.progressPhoto = pic
                }
            }
        }
    }

    /// Settings other people might choose: `-case keto`.
    private static func change(_ s: inout AppSettings, _ name: String) {
        switch name {
        case "keto": s.food.carbShare = EatingStyle.keto.share!; s.food.netCarbs = true; s.food.track = Nutrient.allCases; s.food.rules = ["No soda", "Veg with dinner"]
        case "kosher": s.food.diets = [.kosher, .nutFree]
        case "vegan": s.food.diets = [.vegan]; s.food.eats = ["Lunch", "Dinner"]
        case "gain": s.food.deficit = -300; s.goalWeight = 140
        case "plain": s.food.track = []; s.food.menus = false; s.cards = [.mood, .water, .workouts, .tools, .food]; s.tools = [.reading, .photo]; s.outfitPhotos = false
        case "metric": s.bodyUnit = .kg; s.goalWeight = 121; s.goals.readMinutes = 20; s.goals.outdoorMinutes = 30; s.outdoorKind = .walk; s.moodNames = [Mood.allCases[0].rawValue: "Sunny"]; s.bookGoal = 3
        default: break
        }
    }

    /// `-scroll 700` moves the form on screen down that far.
    static func scroll() async {
        guard let y = value("-scroll").flatMap(Double.init) else { return }
        try? await Task.sleep(for: .seconds(1.2))
        func lists(_ v: UIView) -> [UIScrollView] { (v as? UICollectionView).map { [$0] } ?? v.subviews.flatMap(lists) }
        let root = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        guard let root, let l = lists(root).last else { return }
        for _ in 0..<3 {
            l.setContentOffset(.init(x: 0, y: min(y, l.contentSize.height + l.adjustedContentInset.bottom - l.bounds.height)), animated: false)
            try? await Task.sleep(for: .seconds(0.2))
        }
    }

    @ViewBuilder static var page: some View {
        switch value("-set") {
        case "food": FoodPlanForm()
        case "diets": DietsForm()
        case "numbers": NumbersForm()
        case "body": BodyForm()
        case "cards": TodayCardsForm()
        case "mood": MoodForm()
        case "reminders": RemindersForm()
        case "reminder": ReminderForm(i: 0)
        case "goals": GoalsForm()
        case "workouts": RoutinesForm()
        case "water": WaterForm()
        case "look": LookForm()
        case "challenge": ChallengeForm()
        case "picks": PickingForm()
        case "meals": MealsForm()
        case "books": InterestsForm()
        case "health": HealthPage()
        case "credits": CreditsPage()
        case "privacy": PrivacyForm()
        default: EmptyView()
        }
    }

    /// A creature on a hill, standing in for a photo. The sky shifts a little each day so the timelapse moves.
    private static func picture(_ i: Int, _ creature: String) -> UIImage {
        UIGraphicsImageRenderer(size: .init(width: 600, height: 800)).image { g in
            UIColor(hue: 0.52 + CGFloat(i % 12) * 0.006, saturation: 0.28, brightness: 0.95, alpha: 1).setFill()
            g.fill(.init(x: 0, y: 0, width: 600, height: 800))
            UIColor(red: 0.55, green: 0.72, blue: 0.40, alpha: 1).setFill()
            UIBezierPath(ovalIn: .init(x: -250, y: 540, width: 1100, height: 600)).fill()
            for part in ["-grass", "", "-front"] { UIImage(named: creature + part)?.draw(in: .init(x: 90, y: 230, width: 420, height: 420)) }
        }
    }
}
#endif

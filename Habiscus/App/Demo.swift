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

    static func fill(_ s: Store) {
        let n = 23
        s.updateSettings { $0.onboarded = value("-welcome") == nil; $0.starts = [Day.adding(-n, to: s.today)]; $0.sounds = false
            $0.goals.habits = value("-empty") == nil ? [0, 1, 4, 8].map { Habit.ideas[$0] } : []
            if $0.goals.habits.count > 1 { $0.goals.habits[1].icon = "🌙"; $0.goals.habits[1].remind = true }
            $0.interests = value("-empty") == nil ? [.design, .data, .habits] : []
        }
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
        Feedback.haptics = false
        if let t = value("-tab").flatMap(Router.Tab.init) { Router.shared.tab = t }
        if value("-sheet") == "meal" { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { Router.shared.sheet = .meal(s.today) } }
        if value("-sheet") == "habits" { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { Router.shared.sheet = .habits } }
        if value("-to") == "habits" { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { Router.shared.openHabits() } }
        if let k = value("-open").flatMap(Reminder.Kind.init) { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { Router.shared.open(k) } }
    }

    /// A creature on a hill, standing in for a photo. The sky shifts a little each day so the timelapse moves.
    private static func picture(_ i: Int, _ creature: String) -> UIImage {
        UIGraphicsImageRenderer(size: .init(width: 600, height: 800)).image { g in
            UIColor(hue: 0.52 + CGFloat(i % 12) * 0.006, saturation: 0.28, brightness: 0.95, alpha: 1).setFill()
            g.fill(.init(x: 0, y: 0, width: 600, height: 800))
            UIColor(red: 0.55, green: 0.72, blue: 0.40, alpha: 1).setFill()
            UIBezierPath(ovalIn: .init(x: -250, y: 540, width: 1100, height: 600)).fill()
            UIImage(named: creature)?.draw(in: .init(x: 90, y: 230, width: 420, height: 420))
        }
    }
}
#endif

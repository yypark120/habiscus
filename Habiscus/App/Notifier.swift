import UIKit
import UserNotifications

@MainActor
enum Notifier {
    private static var pending: Task<Void, Never>?

    static func ask() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        reschedule(.shared)
    }

    static func setUp(_ s: AppSettings) {
        let water = s.sips.map { oz in
            UNNotificationAction(identifier: "water-\(oz)", title: "Log \(s.waterUnit.sip(oz, bottle: s.bottleOz))" + (s.waterUnit == .oz ? "" : " (\(oz) oz)"))
        }
        let moods = Mood.allCases.map {
            UNNotificationAction(identifier: "mood-\($0.rawValue)", title: s.name($0), options: [], icon: .init(systemImageName: $0.symbol))
        }
        UNUserNotificationCenter.current().setNotificationCategories([
            .init(identifier: "water", actions: water, intentIdentifiers: []),
            .init(identifier: "mood", actions: moods, intentIdentifiers: []),
            .init(identifier: "habit", actions: [.init(identifier: "habit-done", title: "Mark done", options: [], icon: .init(systemImageName: "checkmark"))], intentIdentifiers: []),
        ])
    }

    /// Rebuilds everything that's pending. Calls that arrive close together collapse into one.
    static func reschedule(_ store: Store) {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, store.settings.onboarded else { return }
            await rebuild(store)
        }
    }

    static func rebuild(_ store: Store) async {
        let center = UNUserNotificationCenter.current()
        setUp(store.settings)
        var plan = ReminderPlanner.plan(settings: store.settings, days: store.days, now: Date())
        if let end = Store.signingExpires {
            let warn = end.addingTimeInterval(-24 * 3600)
            if warn > Date() {
                plan.append(.init(id: "signing", kind: nil, date: warn, title: "Habiscus stops opening tomorrow",
                                  body: "Run install.sh on your Mac to renew it. Your data stays put."))
            }
        }
        center.removeAllPendingNotificationRequests()
        for p in plan {
            let c = UNMutableNotificationContent()
            c.title = p.title
            c.body = p.body
            if store.settings.sounds { c.sound = .init(named: .init("nudge.wav")) }
            if let k = p.kind {
                c.threadIdentifier = k.rawValue
                c.userInfo = ["kind": k.rawValue]
                if k == .water || k == .mood { c.categoryIdentifier = k.rawValue }
            }
            if let h = p.habit {
                c.threadIdentifier = h.uuidString
                c.userInfo = ["habit": h.uuidString]
                c.categoryIdentifier = "habit"
            }
            let when = Day.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: p.date)
            try? await center.add(.init(identifier: p.id, content: c, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Notifier.setUp(Store.shared.settings)
        return true
    }

    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    /// Runs for taps and for the buttons on the notification, including from the lock screen.
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse) async {
        let action = r.actionIdentifier
        let kind = (r.notification.request.content.userInfo["kind"] as? String).flatMap(Reminder.Kind.init)
        let habit = (r.notification.request.content.userInfo["habit"] as? String).flatMap(UUID.init)
        let sent = r.notification.date
        await MainActor.run {
            let store = Store.shared
            // Credit the day the reminder was for, even if it's answered the next morning.
            let key = Day.key(for: sent, rolloverHour: store.settings.rolloverHour)
            if action.hasPrefix("water-"), let oz = Int(action.dropFirst(6)) {
                store.refreshDay()
                store.update(store.today) { $0.water.append(.init(oz: oz)) }
            } else if action.hasPrefix("mood-"), let m = Mood(rawValue: String(action.dropFirst(5))) {
                store.update(key) { $0.mood = m }
            } else if let habit {
                if action == "habit-done" {
                    if let h = store.settings.goals.habits.first(where: { $0.id == habit }) { store.update(key) { $0.set(h, done: true) } }
                } else { Router.shared.openHabits() }
            } else if let kind {
                Router.shared.open(kind)
            }
        }
        // Finish scheduling before iOS suspends the app again.
        await Notifier.rebuild(.shared)
    }
}

import SwiftUI

@main
struct HabiscusApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var store = Store.shared
    @State private var router = Router.shared

    init() { Crayon.dressBars() }

    var body: some Scene {
        WindowGroup {
            RootView().environment(store).environment(router)
                .tint(Palette.moss).fontDesign(.rounded)
        }
    }
}

/// Which tab and sheet are showing. Notifications use this to land in the right place.
@MainActor @Observable
final class Router {
    static let shared = Router()
    enum Tab: String { case today, eat, move, journey, settings }
    enum Sheet: Identifiable, Hashable {
        case photo(Store.PhotoSlot, String), meal(String), reading(String), weight(String), snapshot(String), habits
        var id: Self { self }
    }
    var tab = Tab.today
    var sheet: Sheet?
    var workout = TaskKind.main
    var journey = JourneyView.Page.days
    /// Bumped to bring the habits card on Today into view.
    var toHabits = 0

    /// The creature crossing from Today to a tab, and where each one stands in its own tab.
    var flight: Flight?
    @ObservationIgnored var landing: [TaskKind: CGRect] = [:]

    /// Opens a creature's tab, with the creature hopping across while the two screens fade into each other.
    func visit(_ task: TaskKind, key: String, from: CGRect, awake: Bool) {
        guard [.main, .outdoor, .diet].contains(task) else { return open(task, key: key) }
        let still = UIAccessibility.isReduceMotionEnabled
        Fader.fade(0.4) { if !still { flight = .init(kind: task, awake: awake, at: from) }; open(task, key: key) }
        guard !still else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(40)) // the tab lays itself out first
            for _ in 0..<12 where landing[task] == nil { try? await Task.sleep(for: .milliseconds(25)) }
            if let to = landing[task] {
                withAnimation(.spring(duration: 0.5, bounce: 0.22)) { flight?.at = to }
                try? await Task.sleep(for: .milliseconds(560))
            }
            flight = nil
        }
    }

    func openHabits() { Store.shared.refreshDay(); sheet = nil; tab = .today; toHabits += 1 }
    func openBooks() { sheet = nil; journey = .books; tab = .journey }

    func open(_ kind: Reminder.Kind) {
        let store = Store.shared
        store.refreshDay()
        let key = store.today
        tab = .today
        switch kind {
        case .weighIn: sheet = .weight(key)
        case .progressPhoto: sheet = .photo(.progress, key)
        case .outfitPhoto: sheet = .photo(.outfit, key)
        case .meal: sheet = nil; tab = .eat
        case .reading: sheet = .reading(key)
        case .snapshot: sheet = .snapshot(key)
        case .mainWorkout: sheet = nil; workout = .main; tab = .move
        case .outdoorWorkout: sheet = nil; workout = .outdoor; tab = .move
        case .water, .mood: sheet = nil
        }
    }

    func open(_ task: TaskKind, key: String) {
        switch task {
        case .main, .outdoor: workout = task; tab = .move
        case .diet: tab = .eat
        case .reading: sheet = .reading(key)
        case .photo: sheet = .photo(.progress, key)
        case .water: break
        }
    }
}

extension EnvironmentValues {
    /// The light on the hill right now.
    @Entry var daypart = Daypart.midday
}

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.scenePhase) private var phase
    @Environment(\.colorScheme) private var scheme
    @State private var sun = RootView.now
    private static var now: Daypart {
        #if DEBUG
        if let p = Demo.value("-sun").flatMap(Daypart.init) { return p }
        #endif
        return .at(Date())
    }

    private var look: Look { store.settings.appearance }
    private var shade: ColorScheme? { look == .phone ? nil : look == .sun ? (sun == .night ? .dark : .light) : look == .dark ? .dark : .light }

    var body: some View {
        @Bindable var router = router
        @Bindable var store = store
        ZStack { // the tabs only exist once setup is done, so VoiceOver can't wander behind it
            if store.settings.onboarded {
                TabView(selection: $router.tab) {
                    Tab("Today", systemImage: "leaf.fill", value: .today) { TodayView() }
                    Tab("Eat", systemImage: "fork.knife", value: .eat) { EatView() }
                    Tab("Move", systemImage: "figure.walk", value: .move) { MoveView() }
                    Tab("Journey", systemImage: "point.topleft.down.to.point.bottomright.curvepath.fill", value: .journey) { JourneyView() }
                    Tab("Settings", systemImage: "gearshape.fill", value: .settings) { SettingsView() }
                }
                .tabBarMinimizeBehavior(.never)
                .transition(.opacity)
            } else {
                OnboardingView().transition(.opacity)
            }
            FlightPath()
        }
        .sheet(item: $router.sheet) { SheetView(sheet: $0).scrollDismissesKeyboard(.immediately) }
        .scrollDismissesKeyboard(.immediately) // number pads have no return key
        .alert("Something went wrong", isPresented: .init(get: { store.saveError != nil }, set: { if !$0 { store.saveError = nil } })) {} message: {
            Text(store.saveError ?? "")
        }
        .environment(\.daypart, look == .sun ? sun : sun.fitting(dark: look == .phone ? scheme == .dark : look == .dark))
        .preferredColorScheme(shade)
        .onChange(of: phase, initial: true) { _, p in
            if p == .active { Feedback.ready(); sun = Self.now; store.refreshDay(); Notifier.reschedule(store) }
        }
        .task { // notices the day turning over and the light changing while the app is open
            while !Task.isCancelled { try? await Task.sleep(for: .seconds(60)); store.refreshDay(); if sun != Self.now { Fader.fade(1.5) { sun = Self.now } } }
        }
    }
}

struct SheetView: View {
    var sheet: Router.Sheet
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        Group {
            switch sheet {
            case .photo(let slot, let key):
                CaptureView(title: slot == .progress ? "Progress photo" : "Outfit photo",
                            ghost: slot == .progress ? store.previousPhoto(slot, before: key).flatMap { store.image($0, maxPixels: 1200) } : nil) {
                    store.savePhoto($0, slot, key: key)
                }
            case .meal(let key): MealSheet(key: key)
            case .reading(let key): ReadingSheet(key: key)
            case .weight(let key): WeightSheet(key: key)
            case .snapshot(let key): SnapshotSheet(key: key)
            case .habits: NavigationStack { HabitsForm().navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } } }
            }
        }
        .fontDesign(.rounded)
        .tint(Palette.moss)
    }
}

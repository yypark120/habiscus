import SwiftUI

/// The first thing a new person sees: one page for each tab, saying what it's for and letting them set it up.
/// The creatures share one hill, and hop to new places as the pages change.
struct OnboardingView: View {
    @Environment(Store.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var step = OnboardingView.first

    enum Step: Int, CaseIterable {
        case hello, today, eat, move, journey, settings
        var title: String {
            switch self {
            case .hello: "Habiscus"
            case .today: "Today"
            case .eat: "Eat"
            case .move: "Move"
            case .journey: "Journey"
            case .settings: "Settings"
            }
        }
        var use: String {
            switch self {
            case .hello: "Finish a task to wake its creature."
            case .today: "Your checklist for the day."
            case .eat: "Track food and get dining hall picks."
            case .move: "Two workouts a day, with a timer."
            case .journey: "Your 75 days, photos, weight and books."
            case .settings: "Change any of this later."
            }
        }
    }

    private static var first: Step {
        #if DEBUG
        if let n = Demo.value("-step").flatMap(Int.init), let s = Step(rawValue: n) { return s }
        #endif
        return .hello
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                SetupHill(step: step)
                ZStack {
                    Form {
                        Section {
                            VStack(spacing: 2) {
                                Text(step.title).crayon(.largeTitle).accessibilityAddTraits(.isHeader)
                                Text(step.use)
                            }
                            .foregroundStyle(Palette.ink).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                        }
                        .listRowBackground(Color.clear).listRowSeparator(.hidden).listRowInsets(.init(top: 0, leading: 4, bottom: 0, trailing: 4))
                        options
                    }
                    .contentMargins(.top, 6, for: .scrollContent)
                    .id(step)
                    .transition(still ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(y: 28)).animation(.smooth(duration: 0.45).delay(0.12)), removal: .opacity.animation(.easeOut(duration: 0.15))))
                }
                .formPage()
                .safeAreaInset(edge: .bottom, spacing: 0) { footer }
            }
            .ignoresSafeArea(edges: .top).background(Palette.page)
            .navigationTitle(step.title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) } // the title is on the page
                if step != .hello {
                    ToolbarItem(placement: .topBarLeading) { Button("Back", systemImage: "chevron.left") { go(step.rawValue - 1) } }
                }
                if step != .settings {
                    ToolbarItem(placement: .topBarTrailing) { Button("Skip") { go(Step.settings.rawValue) } }
                }
            }
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        }
        .fontDesign(.rounded).tint(Palette.moss)
    }

    private func go(_ n: Int) {
        guard let s = Step(rawValue: n) else { return }
        Feedback.play(.tap)
        withAnimation(.smooth(duration: 0.45)) { step = s }
        UIAccessibility.post(notification: .screenChanged, argument: nil)
    }

    private var footer: some View {
        VStack(spacing: 12) {
            HStack(spacing: 6) {
                ForEach(Step.allCases, id: \.self) { s in
                    Capsule().fill(s == step ? Palette.moss : Palette.soft.opacity(0.45)).frame(width: s == step ? 22 : 8, height: 8)
                }
            }
            .accessibilityElement().accessibilityLabel("Step \(step.rawValue + 1) of \(Step.allCases.count)")
            Button {
                guard step == .settings else { return go(step.rawValue + 1) }
                Feedback.play(.bloom)
                withAnimation(.smooth(duration: 0.7)) { store.updateSettings { $0.onboarded = true } }
                Task { await Notifier.ask() }
            } label: { Text(step == .settings ? "Start" : "Next").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6) }
            .buttonStyle(MainButton())
        }
        .padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 8)
        .background(Palette.page.ignoresSafeArea())
    }

    @ViewBuilder private var options: some View {
        let s = store.settings
        switch step {
        case .hello:
            Section { LookPicker(full: false) }
        case .today:
            Section {
                WaterGoalStepper()
                Picker("Show water in", selection: store.bind(\.waterUnit)) { ForEach(WaterUnit.allCases) { Text($0.label).tag($0) } }
                BottleField()
            }
            Section { ReadingGoal() }
            Section {
                NavigationLink("Cards on Today") { TodayCardsForm() }
                NavigationLink { HabitsForm() } label: { LabeledContent("Habits", value: s.goals.habits.isEmpty ? "None yet" : "\(s.goals.habits.count)") }
                NavigationLink("Mood words") { MoodForm() }
                NavigationLink("Daily goals") { GoalsForm() }
            }
            HealthSection("A gallon of water is more than most people need. Spread it out, or pick a lower goal.")
        case .eat:
            Section { BodyFields() }
            Section { FoodGoalFields() }
            Section {
                NavigationLink { DietsForm() } label: { LabeledContent("Diets", value: s.food.diets.isEmpty ? "None" : s.food.diets.map(\.label).joined(separator: ", ")) }
                NavigationLink("Food plan") { FoodPlanForm() }
            }
            Section("Michigan Dining") {
                Toggle("Suggest plates from the menus", isOn: store.bind(\.food.menus))
                if s.food.menus { Picker("Main dining hall", selection: store.bind(\.food.hall)) { ForEach(DiningHall.allCases) { Text($0.label).tag($0) } } }
            }
            HealthSection("Estimates, not medical advice.")
        case .move:
            Section { MainWorkoutFields() }
            Section("Outdoor workout") { OutdoorStart() }
            Section { WorkoutLengths() }
            Section { NavigationLink("Workouts") { RoutinesForm() } }
            HealthSection("General guidelines, not medical advice. Stop if something hurts.")
        case .journey:
            Section {
                StartDatePicker()
                MissRulePicker()
            } footer: {
                Text("Days end at \(s.rolloverHour == 0 ? "midnight" : "\(s.rolloverHour) AM").")
            }
            Section {
                Toggle("Outfit photos", isOn: store.bind(\.outfitPhotos))
                NavigationLink { BodyForm() } label: { LabeledContent("Goal weight", value: s.goalWeight.map(s.bodyUnit.text) ?? "None") }
                NavigationLink { InterestsForm() } label: { LabeledContent("Book interests", value: s.interests.isEmpty ? "None yet" : "\(s.interests.count)") }
            }
        case .settings:
            Section { SoundFields() }
            Section {
                NavigationLink("Reminders") { RemindersForm() }
                NavigationLink("Creatures") { CompanionsForm() }
                NavigationLink("App icon") { AppIconForm() }
            }
            Section("Before you start") {
                Text("General guidelines for healthy adults, not medical advice.")
                Text(HealthPage.ask)
                NavigationLink("Health and safety") { HealthPage() }
            }
        }
    }
}

/// The hill across the top of every setup page. All six creatures live on it, and each page calls for some of them.
private struct SetupHill: View {
    var step: OnboardingView.Step
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var awake = 0
    @State private var hops = 0
    @State private var moving = false

    /// Where the feet are, as a share of the hill, and how big the creature is, as a share of its width.
    private struct Spot { var x: Double, y: Double, size: Double }
    private func spot(_ t: TaskKind) -> Spot {
        let n = Double(TaskKind.allCases.firstIndex(of: t)!)
        let row = Spot(x: 0.13 + n * 0.148, y: n.truncatingRemainder(dividingBy: 2) == 0 ? 0.84 : 0.91, size: 0.215)
        let here: Spot? = switch (step, t) {
        case (.hello, .water): .init(x: 0.19, y: 0.53, size: 0.29)
        case (.hello, .main): .init(x: 0.50, y: 0.50, size: 0.29)
        case (.hello, .outdoor): .init(x: 0.81, y: 0.53, size: 0.29)
        case (.hello, .diet): .init(x: 0.19, y: 0.84, size: 0.33)
        case (.hello, .reading): .init(x: 0.50, y: 0.81, size: 0.33)
        case (.hello, .photo): .init(x: 0.81, y: 0.84, size: 0.33)
        case (.today, .water): .init(x: 0.24, y: 0.88, size: 0.33)
        case (.today, .reading): .init(x: 0.50, y: 0.84, size: 0.33)
        case (.today, .photo): .init(x: 0.76, y: 0.88, size: 0.33)
        case (.eat, .diet): .init(x: 0.50, y: 0.88, size: 0.42)
        case (.move, .outdoor): .init(x: 0.36, y: 0.88, size: 0.38)
        case (.move, .main): .init(x: 0.65, y: 0.86, size: 0.38)
        case (.journey, _), (.settings, _): row
        default: nil
        }
        // Everyone else waits just past the nearer edge.
        return here ?? .init(x: n.truncatingRemainder(dividingBy: 3) < 1.5 ? -0.25 : 1.25, y: 0.88, size: 0.3)
    }
    private var height: Double { (step == .hello ? 420 : 262) - (type.isAccessibilitySize ? 60 : 0) }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                Hill().frame(width: w, height: h, alignment: .top).clipped()
                LinearGradient(colors: [Palette.page.opacity(0), Palette.page], startPoint: .top, endPoint: .bottom).frame(height: 44).position(x: w / 2, y: h - 22)
                ForEach(Array(TaskKind.allCases.enumerated()), id: \.element) { n, t in
                    let s = spot(t), size = w * s.size
                    PlayfulCritter(kind: t, awake: awake > n || step != .hello, size: size, nudge: hops, onHill: true, grass: !moving || still)
                        .position(x: w * s.x, y: h * s.y - size * (Critter.feet - 0.5))
                        .animation(still ? .smooth(duration: 0.4) : .spring(duration: 0.6, bounce: 0.28).delay(Double(n) * 0.04), value: step)
                        .zIndex(s.y)
                    if step == .hello {
                        Text(Critter.name(t)).crayon(.headline).foregroundStyle(Palette.ink).lineLimit(1).minimumScaleFactor(0.5)
                            .padding(.horizontal, 11).padding(.bottom, 4).background(Palette.page, in: .capsule)
                            .frame(maxWidth: w * 0.3).dynamicTypeSize(...DynamicTypeSize.accessibility1)
                            .position(x: w * s.x, y: h * s.y + 16).zIndex(1)
                            .transition(.opacity.animation(.easeOut(duration: 0.2)))
                    }
                }
            }
        }
        .frame(height: height)
        .task { // they wake one by one, as they do when a task is finished
            try? await Task.sleep(for: .milliseconds(700))
            while awake < TaskKind.allCases.count { withAnimation(.smooth) { awake += 1 }; try? await Task.sleep(for: .milliseconds(170)) }
        }
        .onChange(of: step) { // the grass stays behind while they hop across
            guard !still else { return }
            hops += 1
            withAnimation(.easeOut(duration: 0.1)) { moving = true }
            Task { try? await Task.sleep(for: .milliseconds(650)); withAnimation(.easeIn(duration: 0.25)) { moving = false } }
        }
    }
}

import SwiftUI

/// The first thing a new person sees: one page for each tab, saying what it's for and letting them set it up.
/// The creatures share one hill, and hop to new places as the pages change.
struct OnboardingView: View {
    @Environment(Store.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var step = OnboardingView.first

    enum Step: Int, CaseIterable {
        case hello, today, day, eat, food, move, journey, settings
        var title: String {
            switch self {
            case .hello: "Habiscus"
            case .today: "Today"
            case .day: "Your day"
            case .eat: "Eat"
            case .food: "Food"
            case .move: "Move"
            case .journey: "Journey"
            case .settings: "Settings"
            }
        }
        var use: String {
            switch self {
            case .hello: "Finish a task to wake its creature."
            case .today: "Your checklist for the day."
            case .day: "Choose what to track."
            case .eat: "A daily estimate to eat by."
            case .food: "What to eat more or less of."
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
                        if step == .hello {
                            Section {
                                VStack(spacing: 2) {
                                    Text(step.title).crayon(.largeTitle).accessibilityAddTraits(.isHeader)
                                    Text(step.use)
                                }
                                .foregroundStyle(Palette.ink).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                            }
                            .listRowBackground(Color.clear).listRowSeparator(.hidden).listRowInsets(.init(top: 0, leading: 4, bottom: 0, trailing: 4))
                        }
                        options
                    }
                    .contentMargins(.top, 6, for: .scrollContent).snug().moreBelow()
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
        VStack(spacing: 10) {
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
            HealthSection("64 oz suits most adults. The original 75 Hard asks for 128.")
        case .day:
            Section {
                NavigationLink("Cards on Today") { TodayCardsForm() }
                NavigationLink { HabitsForm() } label: { LabeledContent("Habits", value: s.goals.habits.isEmpty ? "None yet" : "\(s.goals.habits.count)") }
                NavigationLink("Mood words") { MoodForm() }
                NavigationLink("Daily goals") { GoalsForm() }
            }
        case .eat:
            Section { BodyFields() }
            Section { FoodGoalFields() }
            HealthSection("Estimates, not medical advice.")
        case .food:
            Section {
                NavigationLink { DietsForm() } label: { LabeledContent("Diets", value: s.food.diets.isEmpty ? "None" : s.food.diets.map(\.label).joined(separator: ", ")) }
                FoodHabits()
            }
            Section("Michigan Dining") { DiningFields() }
            Section { NavigationLink("Food plan") { FoodPlanForm() } }
        case .move:
            Section { ImportButton() }
            Section { MainWorkoutFields() }
            Section("Outdoor workout") { OutdoorStart() }
            Section { NavigationLink("More workout options") { RoutinesForm() } }
            HealthSection("General guidelines, not medical advice. Stop if something hurts.")
        case .journey:
            Section {
                StartDatePicker()
                MissRulePicker()
            } footer: {
                Text("Days end at \(s.rolloverHour == 0 ? "midnight" : "\(s.rolloverHour) AM").")
            }
            Section {
                Toggle("Progress photos", isOn: store.daily(.photo))
                NavigationLink { BodyForm() } label: { LabeledContent("Goal weight", value: s.goalWeight.map(s.bodyUnit.text) ?? "None") }
                NavigationLink { InterestsForm() } label: { LabeledContent("Book interests", value: s.interests.isEmpty ? "None yet" : "\(s.interests.count)") }
            }
        case .settings:
            Section { SoundFields() }
            Section {
                NavigationLink("Reminders") { RemindersForm() }
                NavigationLink("App icon") { AppIconForm() }
            }
            HealthSection("General guidelines for healthy adults, not medical advice. " + HealthPage.ask)
        }
    }
}

/// The hill across the top of every setup page, with the page's title on it. All six creatures live here, and each page calls for some of them.
private struct SetupHill: View {
    var step: OnboardingView.Step
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var awake = 0
    @State private var hops = 0

    /// Where the feet are, as a share of the hill, and how big the creature is, as a share of its width.
    private struct Spot { var x: Double, y: Double, size: Double }
    private func spot(_ t: TaskKind) -> Spot {
        let n = Double(TaskKind.allCases.firstIndex(of: t)!)
        let here: Spot? = switch (step, t) {
        case (.hello, .water): .init(x: 0.19, y: 0.575, size: 0.29)
        case (.hello, .main): .init(x: 0.50, y: 0.55, size: 0.29)
        case (.hello, .outdoor): .init(x: 0.81, y: 0.575, size: 0.29)
        case (.hello, .diet): .init(x: 0.19, y: 0.90, size: 0.33)
        case (.hello, .reading): .init(x: 0.50, y: 0.87, size: 0.33)
        case (.hello, .photo): .init(x: 0.81, y: 0.90, size: 0.33)
        case (.today, .water): .init(x: 0.68, y: 0.86, size: 0.25)
        case (.today, .reading): .init(x: 0.87, y: 0.91, size: 0.25)
        case (.day, .photo): .init(x: 0.68, y: 0.88, size: 0.25)
        case (.day, .main): .init(x: 0.87, y: 0.90, size: 0.25)
        case (.eat, .diet): .init(x: 0.79, y: 0.90, size: 0.30)
        case (.food, .diet): .init(x: 0.70, y: 0.87, size: 0.25)
        case (.food, .water): .init(x: 0.88, y: 0.91, size: 0.25)
        case (.move, .outdoor): .init(x: 0.68, y: 0.87, size: 0.25)
        case (.move, .main): .init(x: 0.87, y: 0.91, size: 0.25)
        case (.journey, .photo): .init(x: 0.68, y: 0.90, size: 0.25)
        case (.journey, .reading): .init(x: 0.87, y: 0.88, size: 0.25)
        case (.settings, .outdoor): .init(x: 0.79, y: 0.90, size: 0.30)
        default: nil
        }
        // Everyone else waits just past the nearer edge.
        return here ?? .init(x: n.truncatingRemainder(dividingBy: 3) < 1.5 && step == .hello ? -0.25 : 1.25, y: 0.88, size: 0.25)
    }
    private var big: Bool { step == .hello }
    private var height: Double { big ? (type.isAccessibilitySize ? 340 : 410) : 214 }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                Hill().offset(y: big ? 0 : -45).frame(width: w, height: h, alignment: .top).clipped()
                if !big { // keeps the words clear of the grass
                    LinearGradient(colors: [Palette.page.opacity(0.75), Palette.page.opacity(0.6), Palette.page.opacity(0)], startPoint: .leading, endPoint: .trailing)
                        .mask(LinearGradient(colors: [.clear, .black, .black], startPoint: .top, endPoint: .bottom)).frame(width: w * 0.68, height: 120).position(x: w * 0.34, y: h - 60).transition(.opacity)
                }
                LinearGradient(colors: [Palette.page.opacity(0), Palette.page], startPoint: .top, endPoint: .bottom).frame(height: 32).position(x: w / 2, y: h - 16)
                ForEach(Array(TaskKind.allCases.enumerated()), id: \.element) { n, t in
                    let s = spot(t), size = w * s.size
                    PlayfulCritter(kind: t, awake: awake > n || !big, size: size, nudge: hops, onHill: true, grass: false)
                        .position(x: w * s.x, y: h * s.y - size * (Critter.feet - 0.5))
                        .animation(still ? .smooth(duration: 0.4) : .spring(duration: 0.6, bounce: 0.28).delay(Double(n) * 0.04), value: step)
                        .zIndex(s.y)
                }
            }
        }
        .overlay(alignment: .topLeading) {
            if !big {
                VStack(alignment: .leading, spacing: 0) {
                    Text(step.title).crayon(.largeTitle).lineLimit(1).minimumScaleFactor(0.5).accessibilityAddTraits(.isHeader)
                    Text(step.use).font(.subheadline.weight(.medium)).lineLimit(3).minimumScaleFactor(0.7)
                }
                .foregroundStyle(Palette.sky).dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .frame(maxWidth: 200, alignment: .leading).padding(.leading, 24).padding(.top, 104)
                .id(step).transition(.opacity.animation(.easeInOut(duration: 0.3)))
            }
        }
        .frame(height: height)
        .task { // they wake one by one, as they do when a task is finished
            try? await Task.sleep(for: .milliseconds(700))
            while awake < TaskKind.allCases.count { withAnimation(.smooth) { awake += 1 }; try? await Task.sleep(for: .milliseconds(170)) }
        }
        .onChange(of: step) { if !still { hops += 1 } }
    }
}

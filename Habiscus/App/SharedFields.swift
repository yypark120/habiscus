import SwiftUI

// Groups of settings shown both in the first setup and in Settings.

/// What a missed day does.
struct MissRulePicker: View {
    @Environment(Store.self) private var store
    var body: some View {
        Picker("If you miss a day", selection: store.bind(\.missRule)) {
            Text("Back to day 1").tag(MissRule.restart)
            Text("Keep my count").tag(MissRule.keepGoing)
        }
    }
}

/// Automatic, light or dark. Automatic can follow the time of day or the iPhone.
struct LookPicker: View {
    /// Whether to also offer what automatic follows.
    var full = true
    @Environment(Store.self) private var store
    private enum Mode: String, CaseIterable { case automatic = "Automatic", light = "Light", dark = "Dark" }
    var body: some View {
        let look = store.settings.appearance
        Picker("Light and dark", selection: .init(get: { look == .light ? Mode.light : look == .dark ? .dark : .automatic }, set: { m in
            Feedback.play(.tap)
            store.updateSettings { $0.appearance = m == .light ? .light : m == .dark ? .dark : .sun }
        })) { ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
            .pickerStyle(.segmented).labelsHidden()
        if full, look == .sun || look == .phone {
            Picker("Automatic follows", selection: store.bind(\.appearance)) { ForEach([Look.sun, .phone]) { Text($0.label).tag($0) } }
        }
    }
}

/// Sounds, voices, volume and haptics.
struct SoundFields: View {
    @Environment(Store.self) private var store
    var body: some View {
        Toggle("Sounds", isOn: store.bind(\.sounds)).onChange(of: store.settings.sounds) { Feedback.play(.wake) }
        if store.settings.sounds {
            Toggle("Creature voices", isOn: store.bind(\.voices)).onChange(of: store.settings.voices) { Feedback.voice(.water, .hello) }
            LabeledContent("Volume") { Slider(value: store.bind(\.volume), in: 0.1...1) { Text("Volume") } onEditingChanged: { if !$0 { Feedback.play(.wake) } } }
        }
        Toggle("Haptics", isOn: store.bind(\.haptics)).onChange(of: store.settings.haptics) { Feedback.play(.wake) }
    }
}

/// How long each workout lasts.
struct WorkoutLengths: View {
    @Environment(Store.self) private var store
    var body: some View {
        let g = store.settings.goals
        Stepper("Main workout: \(g.minutes) min", value: .init(get: { g.minutes }, set: { v in store.updateSettings { $0.goals.outdoorMinutes = $0.goals.length(.outdoor); $0.goals.minutes = v } }), in: 5...180, step: 5)
        Stepper("Outdoor workout: \(g.length(.outdoor)) min", value: .init(get: { g.length(.outdoor) }, set: { v in store.updateSettings { $0.goals.outdoorMinutes = v } }), in: 5...180, step: 5)
    }
}

/// Pages or minutes a day.
struct ReadingGoal: View {
    @Environment(Store.self) private var store
    var body: some View {
        let g = store.settings.goals
        Picker("Count reading in", selection: .init(get: { g.readMinutes != nil }, set: { m in store.updateSettings { $0.goals.readMinutes = m ? 20 : nil } })) { Text("Pages").tag(false); Text("Minutes").tag(true) }
        if let m = g.readMinutes {
            Stepper("Reading: \(m) minutes", value: .init(get: { m }, set: { v in store.updateSettings { $0.goals.readMinutes = v } }), in: 5...240, step: 5)
        } else { Stepper("Reading: \(g.pages) pages", value: store.bind(\.goals.pages), in: 1...200) }
    }
}

/// Equipment, and where the main workout comes from.
struct MainWorkoutFields: View {
    @Environment(Store.self) private var store
    var body: some View {
        Picker("Equipment", selection: store.bind(\.equipment)) { ForEach(Equipment.allCases) { Text($0.label).tag($0) } }
        Picker("Main workout", selection: store.bind(\.mainPlan)) {
            Text("My routines in turn").tag(MainPlan.rotate)
            Text("By weekday").tag(MainPlan.week)
            Text("Pick for me").tag(MainPlan.pick)
        }
    }
}

/// What the outdoor workout starts as.
struct OutdoorStart: View {
    @Environment(Store.self) private var store
    private enum Outdoor: Hashable { case kind(OutdoorKind), mine(UUID), pick }
    private var outdoor: Binding<Outdoor> {
        .init(get: {
            let s = store.settings
            return !s.morningRun ? .pick : s.outdoorKind == .routine ? s.outdoorRoutine.map { .mine($0) } ?? .pick : .kind(s.outdoorKind)
        }, set: { o in store.updateSettings { s in
            s.morningRun = o != .pick
            switch o {
            case .kind(let k): s.outdoorKind = k
            case .mine(let id): s.outdoorKind = .routine; s.outdoorRoutine = id
            case .pick: break
            }
        } })
    }

    var body: some View {
        let s = store.settings
        Picker("Start with", selection: outdoor) {
            Text("Run").tag(Outdoor.kind(.run)); Text("Walk").tag(Outdoor.kind(.walk)); Text("Bike ride").tag(Outdoor.kind(.ride))
            ForEach(s.routines.filter { !$0.text.isEmpty }) { Text($0.name).tag(Outdoor.mine($0.id)) }
            Text("Pick for me").tag(Outdoor.pick)
        }
        if s.morningRun, [.run, .ride].contains(s.outdoorKind) {
            Stepper("\(s.outdoorKind == .run ? "Run" : "Ride") for \(min(s.outdoorActive, s.goals.length(.outdoor))) min", value: .init(get: { min(s.outdoorActive, s.goals.length(.outdoor)) }, set: { v in store.updateSettings { $0.outdoorActive = v } }), in: 5...max(5, s.goals.length(.outdoor)), step: 5)
        }
    }
}

/// Lose, stay or gain, how fast, and how active you are.
struct FoodGoalFields: View {
    @Environment(Store.self) private var store
    private enum Goal: Hashable { case lose, stay, gain }
    private var goal: Binding<Goal> {
        .init(get: { let d = store.settings.food.deficit; return d > 0 ? .lose : d < 0 ? .gain : .stay },
              set: { g in store.updateSettings { $0.food.deficit = switch g { case .lose: 300; case .stay: 0; case .gain: -300 } } })
    }
    var body: some View {
        let f = store.settings.food
        Picker("I want to", selection: goal) { Text("Lose weight").tag(Goal.lose); Text("Stay the same").tag(Goal.stay); Text("Gain weight").tag(Goal.gain) }
        if f.own(.calories) != nil { Text("You set your own calories, so the goal doesn't change them.").font(.subheadline).foregroundStyle(Palette.soft) }
        else if f.deficit != 0 {
            Stepper("\(abs(f.deficit)) cal \(f.deficit > 0 ? "under" : "over") what I burn", value: .init(get: { abs(f.deficit) }, set: { v in store.updateSettings { $0.food.deficit = f.deficit > 0 ? v : -v } }), in: 50...1000, step: 50)
        }
        Picker("Activity", selection: store.bind(\.food.activity)) {
            Text("Mostly sitting").tag(1.2)
            Text("Mostly sitting, light workouts").tag(1.35)
            Text("Two workouts, one easy").tag(1.5)
            Text("Two hard workouts, lots of walking").tag(1.65)
            Text("Physical job or team training").tag(1.8)
        }
    }
}

import PhotosUI
import SwiftUI

struct SettingsView: View {
    @Environment(Store.self) private var store
    @State private var notifications = UNAuthorizationStatus.authorized

    var body: some View {
        NavigationStack {
            Form {
                if notifications == .denied {
                    Section { Button("Notifications are off. Open Settings to turn them on.") { UIApplication.shared.open(URL(string: UIApplication.openNotificationSettingsURLString)!) } }
                }
                Section("Challenge") {
                    StartDatePicker()
                    Picker("If you miss a day", selection: store.bind(\.missRule)) {
                        Text("Back to day 1").tag(MissRule.restart)
                        Text("Keep my count").tag(MissRule.keepGoing)
                    }
                    NavigationLink("Daily goals") { GoalsForm() }
                    Picker("New day starts at", selection: store.bind(\.rolloverHour)) { ForEach(0..<6) { Text($0 == 0 ? "Midnight" : "\($0) AM").tag($0) } }
                }
                Section("My plan") {
                    NavigationLink("Food plan") { FoodPlanForm() }
                    NavigationLink("Workouts") { RoutinesForm() }
                    NavigationLink("Weight and height") { BodyForm() }
                    NavigationLink("Books") { InterestsForm() }
                    NavigationLink("Habits") { HabitsForm() }
                    NavigationLink("Mood words") { MoodForm() }
                    NavigationLink("Reminders") { RemindersForm() }
                }
                Section("Look and feel") {
                    NavigationLink("Cards on Today") { TodayCardsForm() }
                    NavigationLink("Snapshot contents") { SnapshotForm() }
                    NavigationLink("Creatures") { CompanionsForm() }
                    NavigationLink("App icon") { AppIconForm() }
                    Picker("Light and dark", selection: store.bind(\.appearance)) { ForEach(Look.allCases) { Text($0.label).tag($0) } }
                }
                Section("Sound and touch") {
                    Toggle("Sounds", isOn: store.bind(\.sounds)).onChange(of: store.settings.sounds) { Feedback.play(.wake) }
                    if store.settings.sounds {
                        Toggle("Creature voices", isOn: store.bind(\.voices)).onChange(of: store.settings.voices) { Feedback.voice(.water, .hello) }
                        LabeledContent("Volume") { Slider(value: store.bind(\.volume), in: 0.1...1) { Text("Volume") } onEditingChanged: { if !$0 { Feedback.play(.wake) } } }
                    }
                    Toggle("Haptics", isOn: store.bind(\.haptics)).onChange(of: store.settings.haptics) { Feedback.play(.wake) }
                }
                Section { NavigationLink("Health and safety") { HealthPage() } } footer: { Text("General guidelines, not medical advice.") }
                Section {
                    Toggle("Include in iPhone backups", isOn: store.bind(\.inBackups))
                } header: { Text("Privacy") } footer: {
                    Text("Nothing you log is uploaded. Habiscus only goes online for menus from dining.umich.edu. With backups off, losing this iPhone means losing your log.")
                }
                Section {
                    if let d = Store.signingExpires { LabeledContent("Reinstall by", value: d.formatted(date: .abbreviated, time: .shortened)) }
                } footer: {
                    Text("Deleting the app deletes your days and photos. You can copy them out in the Files app, under On My iPhone.")
                }
            }
            .formPage()
            .navigationTitle("Settings")
            #if DEBUG
            .navigationDestination(isPresented: .constant(Demo.value("-icons") != nil)) { AppIconForm() }
            .navigationDestination(isPresented: .constant(Demo.value("-set") != nil)) { Demo.page.task { await Demo.scroll() } }
            .navigationDestination(isPresented: .constant(Demo.importing)) { RoutinesForm() }
            #endif
            .task { notifications = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus }
        }
    }
}

struct StartDatePicker: View {
    @Environment(Store.self) private var store
    var body: some View {
        DatePicker("Day 1", selection: .init(get: { Day.date(store.settings.start) }, set: { d in
            store.updateSettings { s in
                s.starts.removeLast()
                s.starts.removeAll { $0 >= Day.key(for: d) }
                s.starts.append(Day.key(for: d))
            }
        }), displayedComponents: .date)
    }
}

struct GoalsForm: View {
    @Environment(Store.self) private var store
    var body: some View {
        Form {
            Section {
                WaterGoalStepper()
                let g = store.settings.goals
                Stepper("Main workout: \(g.minutes) min", value: .init(get: { g.minutes }, set: { v in store.updateSettings { $0.goals.outdoorMinutes = $0.goals.length(.outdoor); $0.goals.minutes = v } }), in: 5...180, step: 5)
                Stepper("Outdoor workout: \(g.length(.outdoor)) min", value: .init(get: { g.length(.outdoor) }, set: { v in store.updateSettings { $0.goals.outdoorMinutes = v } }), in: 5...180, step: 5)
                Picker("Count reading in", selection: .init(get: { g.readMinutes != nil }, set: { m in store.updateSettings { $0.goals.readMinutes = m ? 20 : nil } })) { Text("Pages").tag(false); Text("Minutes").tag(true) }
                if let m = g.readMinutes {
                    Stepper("Reading: \(m) minutes", value: .init(get: { m }, set: { v in store.updateSettings { $0.goals.readMinutes = v } }), in: 5...240, step: 5)
                } else { Stepper("Reading: \(g.pages) pages", value: store.bind(\.goals.pages), in: 1...200) }
            }
            Section { HealthNote("Goals are general guidelines, not medical advice. A gallon of water is more than most people need, so spread it out.") }
            Section {
                Picker("Show water in", selection: store.bind(\.waterUnit)) { ForEach(WaterUnit.allCases) { Text($0.label).tag($0) } }
                Stepper("My bottle: \(store.settings.bottleOz) oz (\(WaterUnit.metric.text(store.settings.bottleOz, bottle: 1)))", value: store.bind(\.bottleOz), in: 8...80)
            } header: { Text("Water units") }
            Section {
                ForEach(store.settings.sips.indices, id: \.self) { i in
                    Stepper("\(store.settings.sips[i]) oz (\(WaterUnit.metric.text(store.settings.sips[i], bottle: 1)))", value: .init(get: { i < store.settings.sips.count ? store.settings.sips[i] : 8 }, set: { v in store.updateSettings { $0.sips[i] = v } }), in: 1...64)
                }
                .onDelete(perform: store.settings.sips.count > 1 ? { set in store.updateSettings { $0.sips.remove(atOffsets: set) } } : nil)
                if store.settings.sips.count < 4 { Button("Add a button") { store.updateSettings { $0.sips.append(min(($0.sips.max() ?? 8) + 8, 64)) } } }
            } header: { Text("Quick-add water") } footer: { Text("Swipe one to remove it.") }
            Section("What a full day needs") {
                ForEach(TaskKind.allCases) { t in
                    Toggle(t.label, isOn: .init(get: { store.settings.goals.tasks.contains(t) }, set: { on in
                        store.updateSettings { s in s.goals.tasks = TaskKind.allCases.filter { $0 == t ? on : s.goals.tasks.contains($0) } }
                    }))
                    .disabled(store.settings.goals.tasks == [t])
                }
            }
        }
        .formPage().navigationTitle("Daily goals")
    }
}

struct WaterGoalStepper: View {
    @Environment(Store.self) private var store
    var body: some View {
        let s = store.settings
        Stepper(value: store.bind(\.goals.waterOz), in: 16...160, step: 8) {
            Text("Water: \(s.water(s.goals.waterOz))")
            Text(s.waterUnit.others(s.goals.waterOz, bottle: s.bottleOz)).font(.footnote).foregroundStyle(Palette.soft)
        }
    }
}

struct RoutinesForm: View {
    @Environment(Store.self) private var store
    @State private var importing = false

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
        Form {
            Section {
                Picker("Equipment", selection: store.bind(\.equipment)) { ForEach(Equipment.allCases) { Text($0.label).tag($0) } }
                Picker("Main workout", selection: store.bind(\.mainPlan)) {
                    Text("My routines in turn").tag(MainPlan.rotate)
                    Text("By weekday").tag(MainPlan.week)
                    Text("Pick for me").tag(MainPlan.pick)
                }
            }
            Section {
                Picker("Start with", selection: outdoor) {
                    Text("Run").tag(Outdoor.kind(.run)); Text("Walk").tag(Outdoor.kind(.walk)); Text("Bike ride").tag(Outdoor.kind(.ride))
                    ForEach(s.routines.filter { !$0.text.isEmpty }) { Text($0.name).tag(Outdoor.mine($0.id)) }
                    Text("Pick for me").tag(Outdoor.pick)
                }
                if s.morningRun, [.run, .ride].contains(s.outdoorKind) {
                    Stepper("\(s.outdoorKind == .run ? "Run" : "Ride") for \(min(s.outdoorActive, s.goals.length(.outdoor))) min", value: .init(get: { min(s.outdoorActive, s.goals.length(.outdoor)) }, set: { v in store.updateSettings { $0.outdoorActive = v } }), in: 5...max(5, s.goals.length(.outdoor)), step: 5)
                }
            } header: { Text("Outdoor workout") } footer: { Text("Set how long each workout lasts in Daily goals.") }
            Section("My routines") {
                ForEach(store.settings.routines) { r in NavigationLink(r.name.isEmpty ? "Untitled" : r.name) { RoutineEditor(id: r.id) } }
                    .onDelete { set in
                        store.updateSettings { s in
                            let gone = Set(set.map { s.routines[$0].id })
                            s.routines.remove(atOffsets: set)
                            if let o = s.outdoorRoutine, gone.contains(o) { s.outdoorRoutine = nil; s.outdoorKind = .walk }
                            s.schedule = s.schedule.map { $0.flatMap { gone.contains($0) ? nil : $0 } }
                        }
                    }
                Button("New routine", systemImage: "plus") { store.updateSettings { $0.routines.append(.init(name: "Routine \($0.routines.count + 1)", text: "")) } }
                Button("Import from text or a photo", systemImage: "text.viewfinder") { importing = true }
            }
            if store.settings.mainPlan == .week {
                Section {
                    ForEach(1...7, id: \.self) { d in
                        Picker(Day.calendar.weekdaySymbols[d - 1], selection: .init(get: { store.settings.schedule[d - 1] }, set: { v in store.updateSettings { $0.schedule[d - 1] = v } })) {
                            Text("Easy day").tag(UUID?.none)
                            ForEach(store.settings.routines) { Text($0.name).tag(UUID?.some($0.id)) }
                        }
                    }
                } header: { Text("Week") }
            }
            Section {
                ForEach(WorkoutPicker.choices, id: \.self) { f in
                    Toggle(f.label, isOn: .init(get: { !s.skipFocuses.contains(f) }, set: { on in store.updateSettings { $0.skipFocuses = WorkoutPicker.choices.filter { $0 == f ? !on : s.skipFocuses.contains($0) } } }))
                        .disabled(!s.skipFocuses.contains(f) && s.skipFocuses.count == WorkoutPicker.choices.count - 1)
                }
            } header: { Text("Kinds to pick from") } footer: { Text("Used for easy days, swaps and Pick for me.") }
            WordList(title: "Never pick", prompt: "Squat, press…", words: store.bind(\.avoidExercises), lowercase: true, footer: "Leaves out any exercise with that word, for an injury or one you dislike. Your own routines stay as written.")
        }
        .formPage().navigationTitle("Workouts")
        #if DEBUG
        .task { if Demo.importing { try? await Task.sleep(for: .seconds(1)); importing = true } }
        #endif
        .sheet(isPresented: $importing) { ImportRoutines().fontDesign(.rounded).tint(Palette.moss) }
    }
}

struct RoutineEditor: View {
    var id: UUID
    @Environment(Store.self) private var store
    @State private var draft = Routine(name: "", text: "")
    var body: some View {
        Form {
            Section { TextField("Name", text: $draft.name) }
            Section {
                TextField("Bench press 3x10\nRow 3x12\nTreadmill 20 min", text: $draft.text, axis: .vertical).lineLimit(6...30)
            } header: { Text("One exercise per line") }
        }
        .formPage().navigationTitle("Routine").navigationBarTitleDisplayMode(.inline)
        .onAppear { draft = store.settings.routines.first { $0.id == id } ?? draft }
        .onChange(of: draft) { _, d in
            store.updateSettings { s in if let i = s.routines.firstIndex(where: { $0.id == id }), d.id == id { s.routines[i] = d } }
        }
    }
}

struct SnapshotForm: View {
    @Environment(Store.self) private var store
    var body: some View {
        Form {
            Section {
                ForEach(SnapshotField.allCases) { f in
                    Toggle(f.label, isOn: .init(get: { store.settings.snapshotFields.contains(f) }, set: { on in
                        store.updateSettings { s in s.snapshotFields = SnapshotField.allCases.filter { $0 == f ? on : s.snapshotFields.contains($0) } }
                    }))
                }
            }
        }
        .formPage().navigationTitle("Snapshot contents")
    }
}

struct AppIconForm: View {
    @State private var current = UIApplication.shared.alternateIconName
    @State private var failed: String?
    /// The pear is the icon Habiscus is built with, so it has no name of its own.
    private func name(_ t: TaskKind) -> String? { t == .diet ? nil : "AppIcon-\(t.rawValue)" }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: .init(.flexible(), spacing: 16), count: 3), spacing: 20) {
                ForEach(TaskKind.allCases) { t in
                    let on = current == name(t)
                    Button {
                        Feedback.play(.tap)
                        Task {
                            do { try await UIApplication.shared.setAlternateIconName(name(t)); current = name(t) } catch { failed = error.localizedDescription }
                        }
                    } label: {
                        VStack(spacing: 8) {
                            Image("icon-\(t.rawValue)").resizable().scaledToFit().clipShape(.rect(cornerRadius: 22))
                                .overlay { if on { RoundedRectangle(cornerRadius: 22).stroke(Palette.moss, lineWidth: 4) } }
                            Text(Critter.name(t)).font(.subheadline.weight(on ? .bold : .regular)).foregroundStyle(Palette.ink)
                        }
                    }
                    .buttonStyle(.plain).accessibilityLabel(Critter.name(t)).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(20)
        }
        .background(Palette.page).navigationTitle("App icon")
        .alert("Couldn't change the icon", isPresented: .init(get: { failed != nil }, set: { if !$0 { failed = nil } })) {} message: { Text(failed ?? "") }
    }
}

struct CompanionsForm: View {
    @Environment(Store.self) private var store
    @State private var picking: TaskKind?
    @State private var item: PhotosPickerItem?
    var body: some View {
        Form {
            Section {
                ForEach(TaskKind.allCases) { t in
                    let custom = store.settings.companionImages[t.rawValue]
                    SideBySide(spacing: 14) {
                        PlayfulCritter(kind: t, awake: true, size: 64).padding(-8)
                            .background(Circle().fill(Color(red: 0.74, green: 0.86, blue: 0.80)).frame(width: 64, height: 64)).padding(.vertical, 6)
                        VStack(alignment: .leading) {
                            TextField(Critter.original(t), text: .init(get: { store.settings.creatureNames[t.rawValue] ?? "" }, set: { v in store.updateSettings { $0.creatureNames[t.rawValue] = v.isEmpty ? nil : String(v.prefix(16)) } }), placeholder: Palette.ink).font(.headline).accessibilityLabel("Name for the \(t.label) creature")
                            Text(t.label).font(.subheadline).foregroundStyle(Palette.soft)
                        }
                        Spacer()
                        Menu("Change") {
                            Button("Use my own picture", systemImage: "photo") { picking = t }
                            if let custom {
                                Button("Use \(Critter.original(t))'s picture", systemImage: "arrow.uturn.backward") {
                                    store.updateSettings { $0.companionImages[t.rawValue] = nil }
                                    store.deletePhoto(custom)
                                }
                            }
                        }
                    }
                }
            }
        }
        .formPage().navigationTitle("Creatures")
        .photosPicker(isPresented: .init(get: { picking != nil && item == nil }, set: { if !$0 && item == nil { picking = nil } }), selection: $item, matching: .images)
        .onChange(of: item) { _, new in
            guard let new, let t = picking else { return }
            Task {
                if let d = try? await new.loadTransferable(type: Data.self), let img = UIImage(data: d),
                   let name = store.storeImage(img, prefix: "creature-\(t.rawValue)", keepTransparency: true) {
                    let old = store.settings.companionImages[t.rawValue]
                    store.updateSettings { $0.companionImages[t.rawValue] = name }
                    if let old { store.deletePhoto(old) }
                }
                (picking, item) = (nil, nil)
            }
        }
    }
}

struct OnboardingView: View {
    @Environment(Store.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 12) {
                        LazyVGrid(columns: Array(repeating: .init(.flexible()), count: type.isAccessibilitySize ? 2 : 3), spacing: 10) {
                            ForEach(TaskKind.allCases) { t in
                                VStack(spacing: 0) {
                                    PlayfulCritter(kind: t, awake: true, size: 120).frame(height: 96)
                                    Text(Critter.name(t)).font(.headline).foregroundStyle(Palette.ink).lineLimit(1).minimumScaleFactor(0.5)
                                    Text(t.label).font(.caption).multilineTextAlignment(.center).foregroundStyle(Palette.soft)
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                        Text("Each creature has one daily task, and sleeps until you finish it.")
                            .font(.subheadline).foregroundStyle(Palette.soft).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                }
                .listRowBackground(Color.clear)
                Section {
                    StartDatePicker()
                    BodyFields()
                    Picker("Equipment", selection: store.bind(\.equipment)) { ForEach(Equipment.allCases) { Text($0.label).tag($0) } }
                }
                Section {
                    NavigationLink { FoodPlanForm() } label: { LabeledContent("Food plan", value: store.settings.food.diets.first?.label ?? (store.settings.food.deficit > 0 ? "Lose weight" : store.settings.food.deficit < 0 ? "Gain weight" : "Stay the same")) }
                    NavigationLink("Workouts") { RoutinesForm() }
                    NavigationLink("Daily goals") { GoalsForm() }
                    NavigationLink("Cards on Today") { TodayCardsForm() }
                    NavigationLink { HabitsForm() } label: { LabeledContent("Habits", value: store.settings.goals.habits.isEmpty ? "Add" : "\(store.settings.goals.habits.count)") }
                    NavigationLink { InterestsForm() } label: { LabeledContent("Book interests", value: store.settings.interests.isEmpty ? "Choose" : "\(store.settings.interests.count)") }
                } header: { Text("Make it yours") } footer: { Text("You can change all of this later in Settings.") }
                Section {
                    Picker("If you miss a day", selection: store.bind(\.missRule)) {
                        Text("Back to day 1").tag(MissRule.restart)
                        Text("Keep my count").tag(MissRule.keepGoing)
                    }
                } footer: {
                    Text("A day is missed if anything is unfinished at \(store.settings.rolloverHour == 0 ? "midnight" : "\(store.settings.rolloverHour) AM").")
                }
                Section {
                    WaterGoalStepper()
                } footer: {
                    Text("Spread it through the day rather than drinking a lot at once.")
                }
                Section("Before you start") {
                    Text(HealthPage.short)
                    Text(HealthPage.ask)
                    NavigationLink("Health and safety") { HealthPage() }
                }
            }
            .formPage()
            .navigationTitle("Welcome to Habiscus").fittingTitle()
            .safeAreaInset(edge: .bottom) {
                Button {
                    Feedback.play(.bloom)
                    store.updateSettings { $0.onboarded = true }
                    Task { await Notifier.ask() }
                } label: { Text("Start").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6) }
                .buttonStyle(MainButton()).padding(.horizontal, 24).padding(.bottom, 8)
            }
        }
        .fontDesign(.rounded).tint(Palette.moss)
    }
}

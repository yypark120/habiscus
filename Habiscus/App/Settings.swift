import PhotosUI
import SwiftUI

struct SettingsView: View {
    @Environment(Store.self) private var store
    @State private var notifications = UNAuthorizationStatus.authorized

    var body: some View {
        NavigationStack {
            Form {
                if notifications == .denied {
                    Section { Button("Turn on notifications in iPhone Settings") { UIApplication.shared.open(URL(string: UIApplication.openNotificationSettingsURLString)!) } }
                }
                Section("Challenge") {
                    StartDatePicker()
                    MissRulePicker()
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
                    NavigationLink("Daily snapshot") { SnapshotForm() }
                    NavigationLink("Creatures") { CompanionsForm() }
                    NavigationLink("App icon") { AppIconForm() }
                }
                Section("Light and dark") { LookPicker() }
                Section("Sound and touch") {
                    SoundFields()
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
                WorkoutLengths()
                ReadingGoal()
            }
            HealthSection("General guidelines, not medical advice. A gallon of water is more than most people need, so spread it out.")
            Section {
                Picker("Show water in", selection: store.bind(\.waterUnit)) { ForEach(WaterUnit.allCases) { Text($0.label).tag($0) } }
                BottleField()
            } header: { Text("Water units") }
            Section {
                ForEach(store.settings.sips.indices, id: \.self) { i in
                    Stepper("\(store.settings.sips[i]) oz (\(WaterUnit.metric.text(store.settings.sips[i], bottle: 1)))", value: .init(get: { i < store.settings.sips.count ? store.settings.sips[i] : 8 }, set: { v in store.updateSettings { $0.sips[i] = v } }), in: 1...200)
                }
                .onDelete(perform: store.settings.sips.count > 1 ? { set in store.updateSettings { $0.sips.remove(atOffsets: set) } } : nil)
                if store.settings.sips.count < 4 { Button("Add an amount") { store.updateSettings { $0.sips.append(min(($0.sips.max() ?? 8) + 8, 64)) } } }
            } header: { Text("Quick-add water") } footer: { if store.settings.sips.count > 1 { Text("Swipe to remove.") } }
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

/// Type the size of your bottle, in ounces or millilitres.
struct BottleField: View {
    @Environment(Store.self) private var store
    @State private var typed = ""
    @FocusState private var focused: Bool
    private var size: String { "\(store.settings.bottleML ?? store.settings.bottleOz)" }
    var body: some View {
        HStack(spacing: 4) { // not LabeledContent, which would read "My bottle" again on both controls
            Text("My bottle").accessibilityHidden(true)
            TextField(size, text: $typed).keyboardType(.numberPad).multilineTextAlignment(.trailing).focused($focused)
                .foregroundStyle(Palette.soft).accessibilityLabel("Bottle size")
            Picker("Bottle unit", selection: .init(get: { store.settings.bottleML != nil }, set: { metric in
                store.updateSettings { s in s.setBottle(metric ? WaterUnit.ml(s.bottleOz) : s.bottleOz, metric: metric) }
                typed = size
            })) { Text("oz").tag(false); Text("mL").tag(true) }.labelsHidden().fixedSize()
        }
        .toolbar { if focused { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { focused = false } } } }
        .onAppear { typed = size }
        .onChange(of: typed) { if focused, let n = Int(typed) { store.updateSettings { s in s.setBottle(n, metric: s.bottleML != nil) } } }
        .onChange(of: focused) { typed = focused ? "" : size } // starts empty with the old size as a hint; leaving puts back the last good one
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

    var body: some View {
        let s = store.settings
        Form {
            Section {
                MainWorkoutFields()
            }
            Section {
                OutdoorStart()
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
            WordList(title: "Never pick", prompt: "Squat, press…", words: store.bind(\.avoidExercises), lowercase: true, footer: "Skips exercises with these words. Your own routines aren't changed.")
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
        .formPage().navigationTitle("Daily snapshot")
    }
}

struct AppIconForm: View {
    @State private var current = UIApplication.shared.alternateIconName
    @State private var failed: String?
    /// The hibiscus is the icon Habiscus is built with, so it has no name of its own.
    private func name(_ t: TaskKind) -> String? { t == .outdoor ? nil : "AppIcon-\(t.rawValue)" }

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
                        DiscCritter(kind: t, size: 64).padding(.horizontal, -8).padding(.vertical, -2)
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

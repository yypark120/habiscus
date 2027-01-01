import SwiftUI

struct ChallengeForm: View {
    @Environment(Store.self) private var store
    var body: some View {
        Form {
            Section {
                StartDatePicker()
                MissRulePicker()
                DayStartPicker()
            }
        }
        .formPage().snug().barTitle("Challenge")
    }
}

struct TodayForm: View {
    var body: some View {
        Form {
            Section {
                NavigationLink("Cards on Today") { TodayCardsForm() }
                NavigationLink("Daily snapshot") { SnapshotForm() }
                NavigationLink("Mood words") { MoodForm() }
            }
        }
        .formPage().snug().barTitle("Today screen")
    }
}

struct LookForm: View {
    var body: some View {
        Form {
            Section("Light and dark") { LookPicker() }
            Section("Sound and touch") { SoundFields() }
        }
        .formPage().snug().barTitle("Look and sound")
    }
}

struct PrivacyForm: View {
    @Environment(Store.self) private var store
    var body: some View {
        Form {
            Section { Toggle("Include in iPhone backups", isOn: store.bind(\.inBackups)) } footer: {
                Note("Nothing you log is uploaded. Habiscus only goes online for menus from dining.umich.edu. Links open in your browser. With backups off, losing this iPhone means losing your log.")
            }
            Section {
                if let d = Store.signingExpires { LabeledContent("Reinstall by", value: d.formatted(date: .abbreviated, time: .shortened)) }
            } footer: {
                Note("Deleting the app deletes your days and photos. You can copy them out in the Files app, under On My iPhone.")
            }
        }
        .formPage().snug().barTitle("Privacy and backups")
    }
}

extension Store {
    /// Whether a task is part of a full day. The last one left can't be turned off.
    func daily(_ t: TaskKind) -> Binding<Bool> {
        .init(get: { self.settings.goals.tasks.contains(t) }, set: { on in
            guard on || self.settings.goals.tasks != [t] else { return }
            self.updateSettings { s in s.goals.tasks = TaskKind.allCases.filter { $0 == t ? on : s.goals.tasks.contains($0) } }
        })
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

/// The hour one day ends and the next begins.
struct DayStartPicker: View {
    @Environment(Store.self) private var store
    var body: some View {
        Picker("New day starts at", selection: store.bind(\.rolloverHour)) { ForEach(0..<6) { Text($0 == 0 ? "Midnight" : "\($0) AM").tag($0) } }
    }
}

struct GoalsForm: View {
    @Environment(Store.self) private var store
    var body: some View {
        let tasks = store.settings.goals.tasks
        Form {
            Section {
                WaterGoalStepper()
                NavigationLink("Water amounts and bottle") { WaterForm() }
            }
            Section { ReadingGoal() }
            Section { WorkoutLengths() }
            Section("What a full day needs") {
                ChipGrid(items: TaskKind.allCases, label: \.label, isOn: tasks.contains, locked: { tasks == [$0] }) { t in
                    Feedback.play(.tap)
                    store.daily(t).wrappedValue.toggle()
                }
                .listRowInsets(.init(top: 10, leading: 10, bottom: 10, trailing: 10))
            }
            HealthSection("General guidelines, not medical advice.")
        }
        .formPage().snug().moreBelow().barTitle("Daily goals")
    }
}

/// How water is shown, the bottle, and the quick-add buttons.
struct WaterForm: View {
    @Environment(Store.self) private var store
    var body: some View {
        Form {
            Section {
                Picker("Show water in", selection: store.bind(\.waterUnit)) { ForEach(WaterUnit.allCases) { Text($0.label).tag($0) } }
                BottleField()
            }
            WaterAmounts()
        }
        .formPage().snug().barTitle("Water")
    }
}

/// What each "+" button on the Water card adds: up to three amounts, all different.
struct WaterAmounts: View {
    @Environment(Store.self) private var store
    private func dial(_ oz: Int) -> Dial {
        let s = store.settings
        switch s.waterUnit {
        case .oz: return Dial("", "\(oz)", "oz")
        case .metric: return Dial("", s.sipML(oz).formatted(), "mL")
        case .bottles:
            let said = s.sip(oz), unit = s.bottleML == nil ? "oz" : "mL"
            return Dial("", s.bottleML == nil ? "\(oz)" : s.sipML(oz).formatted(), said.hasSuffix(unit) ? unit : "\(unit) · \(said)")
        }
    }
    var body: some View {
        let sips = store.settings.sips
        Section {
            ForEach(sips.indices, id: \.self) { i in
                Stepper(value: .init(get: { i < store.settings.sips.count ? store.settings.sips[i] : 8 }, set: { v in store.updateSettings { $0.setSip(i, v) } }), in: 1...200) { dial(sips[i]) }
            }
            .onDelete(perform: sips.count > 1 ? { set in store.updateSettings { $0.sips.remove(atOffsets: set) } } : nil)
            if sips.count < AppSettings.sipLimit { Button("Add an amount") { Feedback.play(.tap); store.updateSettings { $0.addSip() } } }
        } header: { Text("Quick-add amounts") } footer: { if sips.count > 1 { Text("Swipe to remove.") } }
    }
}

/// The amounts on a page of their own, for setup.
struct WaterAmountsForm: View {
    var body: some View {
        Form { WaterAmounts() }.formPage().snug().barTitle("Water")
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
        Stepper(value: store.bind(\.goals.waterOz), in: 16...128, step: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Dial("Water", s.water(s.goals.waterOz))
                Text(s.waterUnit.others(s.goals.waterOz, bottle: s.bottleOz)).font(.footnote).foregroundStyle(Palette.soft)
            }
        }
    }
}

/// Opens the plan importer.
struct ImportButton: View {
    @State private var importing = false
    var body: some View {
        Button { Feedback.play(.tap); importing = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "text.viewfinder").font(.title2).foregroundStyle(Palette.moss)
                VStack(alignment: .leading) {
                    Text("Import my workout plan").font(.headline).foregroundStyle(Palette.ink)
                    Text("From text or a photo").font(.subheadline).foregroundStyle(Palette.soft)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(Palette.soft)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        #if DEBUG
        .task { if Demo.importing { try? await Task.sleep(for: .seconds(1)); importing = true } }
        #endif
        .sheet(isPresented: $importing) { ImportRoutines().fontDesign(.rounded).tint(Palette.moss) }
    }
}

struct RoutinesForm: View {
    @Environment(Store.self) private var store

    var body: some View {
        let s = store.settings
        Form {
            Section { ImportButton() }
            Section("My routines") {
                ForEach(s.routines) { r in NavigationLink(r.name.isEmpty ? "Untitled" : r.name) { RoutineEditor(id: r.id) } }
                    .onDelete { set in
                        store.updateSettings { s in
                            let gone = Set(set.map { s.routines[$0].id })
                            s.routines.remove(atOffsets: set)
                            s.schedule = s.schedule.map { $0.flatMap { gone.contains($0) ? nil : $0 } }
                        }
                    }
                Button("New routine", systemImage: "plus") { store.updateSettings { $0.routines.append(.init(name: "Routine \($0.routines.count + 1)", text: "")) } }
            }
            Section("Main workout") {
                MainWorkoutFields()
                if s.mainPlan == .week { NavigationLink("Week") { WeekForm() } }
                NavigationLink("What Habiscus can pick") { PickingForm() }
            }
            Section("Outdoor workout") { OutdoorStart() }
            Section { NavigationLink("How long each lasts") { Form { Section { WorkoutLengths() } }.formPage().snug().barTitle("Workout length") } }
        }
        .formPage().snug().moreBelow().barTitle("Workouts")
    }
}

/// A routine for each weekday.
struct WeekForm: View {
    @Environment(Store.self) private var store
    var body: some View {
        Form {
            Section {
                ForEach(1...7, id: \.self) { d in
                    Picker(Day.calendar.weekdaySymbols[d - 1], selection: .init(get: { store.settings.schedule[d - 1] }, set: { v in store.updateSettings { $0.schedule[d - 1] = v } })) {
                        Text("Easy day").tag(UUID?.none)
                        ForEach(store.settings.routines) { Text($0.name).tag(UUID?.some($0.id)) }
                    }
                }
            }
        }
        .formPage().snug().barTitle("Week")
    }
}

/// Limits on the workouts the app picks itself.
struct PickingForm: View {
    @Environment(Store.self) private var store
    var body: some View {
        let s = store.settings
        Form {
            Section {
                ChipGrid(items: WorkoutPicker.choices, label: \.label, isOn: { !s.skipFocuses.contains($0) },
                         locked: { !s.skipFocuses.contains($0) && s.skipFocuses.count == WorkoutPicker.choices.count - 1 }) { f in
                    Feedback.play(.tap)
                    store.updateSettings { $0.skipFocuses = WorkoutPicker.choices.filter { $0 == f ? !s.skipFocuses.contains(f) : s.skipFocuses.contains($0) } }
                }
                .listRowInsets(.init(top: 10, leading: 10, bottom: 10, trailing: 10))
            } header: { Text("Kinds of workout") } footer: { Note("Used for easy days, swaps and Pick for me.") }
            WordList(title: "Never pick", prompt: "Squat, press…", words: store.bind(\.avoidExercises), lowercase: true, footer: "Skips exercises with these words. Your own routines aren't changed.")
        }
        .formPage().snug().barTitle("What Habiscus can pick")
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
        .formPage().barTitle("Routine")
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
                let on = store.settings.snapshotFields
                ChipGrid(items: SnapshotField.allCases.filter { $0 != .outfitPhoto || store.settings.outfitPhotos }, label: \.label, isOn: on.contains) { f in
                    Feedback.play(.tap)
                    store.updateSettings { s in s.snapshotFields = SnapshotField.allCases.filter { $0 == f ? !on.contains(f) : on.contains($0) } }
                }
                .listRowInsets(.init(top: 10, leading: 10, bottom: 10, trailing: 10))
            }
        }
        .formPage().snug().barTitle("Daily snapshot")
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

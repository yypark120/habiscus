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
                }
                Section("Routine") {
                    NavigationLink("Habits") { HabitsForm() }
                    NavigationLink("Reminders") { RemindersForm() }
                    NavigationLink("Food plan") { FoodPlanForm() }
                    NavigationLink("Workouts") { RoutinesForm() }
                    NavigationLink("Book interests") { InterestsForm() }
                    NavigationLink("Snapshot contents") { SnapshotForm() }
                }
                Section("Look and feel") {
                    NavigationLink("App icon") { AppIconForm() }
            #if DEBUG
            .navigationDestination(isPresented: .constant(Demo.importing)) { RoutinesForm() }
            #endif
                    NavigationLink("Creatures") { CompanionsForm() }
                    Toggle("Sounds", isOn: store.bind(\.sounds))
                    Toggle("Haptics", isOn: store.bind(\.haptics))
                }
                Section {
                    Toggle("Include in iPhone backups", isOn: store.bind(\.inBackups))
                } header: { Text("Privacy") } footer: {
                    Text("No account, and nothing you log is uploaded. Habiscus only goes online to download menus from dining.umich.edu. With backups off, your log is on this iPhone alone: if you lose the phone, you lose the log.")
                }
                Section {
                    Picker("New day starts at", selection: store.bind(\.rolloverHour)) { ForEach(0..<6) { Text($0 == 0 ? "Midnight" : "\($0) AM").tag($0) } }
                    if let d = Store.signingExpires { LabeledContent("Reinstall by", value: d.formatted(date: .abbreviated, time: .shortened)) }
                } footer: {
                    Text("Your days and photos are in the Files app under On My iPhone, Habiscus. You can copy them out from there. Deleting the app deletes them.")
                }
            }
            .scrollContentBackground(.hidden).background(Palette.page)
            .navigationTitle("Settings")
            #if DEBUG
            .navigationDestination(isPresented: .constant(Demo.value("-icons") != nil)) { AppIconForm() }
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
                Stepper("Reading: \(store.settings.goals.pages) pages", value: store.bind(\.goals.pages), in: 1...100)
                Stepper("Each workout: \(store.settings.goals.minutes) min", value: store.bind(\.goals.minutes), in: 10...120, step: 5)
            } footer: { Text("75 Hard asks for 128 oz, 10 pages and 45 minutes. Changes apply from today on.") }
            Section {
                Picker("Show water in", selection: store.bind(\.waterUnit)) { ForEach(WaterUnit.allCases) { Text($0.label).tag($0) } }
                Stepper("My bottle: \(store.settings.bottleOz) oz (\(WaterUnit.metric.text(store.settings.bottleOz, bottle: 1)))", value: store.bind(\.bottleOz), in: 8...80)
            } header: { Text("Water units") } footer: { Text("The other two units show underneath.") }
            Section("Quick-add water") {
                ForEach(0..<3) { i in
                    Stepper("\(store.settings.sips[i]) oz (\(WaterUnit.metric.text(store.settings.sips[i], bottle: 1)))", value: store.bind(\.sips[i]), in: 5...60, step: 5)
                }
            }
            Section("What a full day needs") {
                ForEach(TaskKind.allCases) { t in
                    Toggle(t.label, isOn: .init(get: { store.settings.goals.tasks.contains(t) }, set: { on in
                        store.updateSettings { s in s.goals.tasks = TaskKind.allCases.filter { $0 == t ? on : s.goals.tasks.contains($0) } }
                    }))
                    .disabled(store.settings.goals.tasks == [t])
                }
            }
        }
        .scrollContentBackground(.hidden).background(Palette.page).navigationTitle("Daily goals")
    }
}

struct WaterGoalStepper: View {
    @Environment(Store.self) private var store
    var body: some View {
        let s = store.settings
        Stepper(value: store.bind(\.goals.waterOz), in: 32...160, step: 8) {
            Text("Water: \(s.water(s.goals.waterOz))")
            Text(s.waterUnit.others(s.goals.waterOz, bottle: s.bottleOz)).font(.footnote).foregroundStyle(Palette.soft)
        }
    }
}

struct RemindersForm: View {
    @Environment(Store.self) private var store
    var body: some View {
        Form {
            ForEach(store.settings.reminders.indices, id: \.self) { i in
                let r = store.settings.reminders[i]
                Section {
                    Toggle(Reminder.label(r.kind), isOn: store.bind(\.reminders[i].on))
                    if r.on {
                        ForEach(r.times.indices, id: \.self) { j in
                            DatePicker(r.times.count > 1 ? "Time \(j + 1)" : "Time", selection: .init(
                                get: { j < store.settings.reminders[i].times.count ? Day.at(minutes: store.settings.reminders[i].times[j], on: store.today) : Date() },
                                set: { d in
                                    let c = Day.calendar.dateComponents([.hour, .minute], from: d)
                                    store.updateSettings { $0.reminders[i].times[j] = c.hour! * 60 + c.minute! }
                                }), displayedComponents: .hourAndMinute)
                        }
                        .onDelete(perform: r.times.count > 1 ? { set in store.updateSettings { $0.reminders[i].times.remove(atOffsets: set) } } : nil)
                        if [.water, .meal].contains(r.kind), r.times.count < 10 {
                            Button("Add a time") {
                                store.updateSettings { s in s.reminders[i].times.append(min((s.reminders[i].times.max() ?? 540) + 60, 1439)) }
                            }
                        }
                    }
                } footer: {
                    if r.kind == .water { Text("Skipped when you're already on pace. Ends after the last time, so it never asks you to catch up at night.") }
                }
            }
        }
        .scrollContentBackground(.hidden).background(Palette.page).navigationTitle("Reminders")
    }
}

struct RoutinesForm: View {
    @Environment(Store.self) private var store
    @State private var importing = false
    var body: some View {
        Form {
            Section {
                Picker("Equipment", selection: store.bind(\.equipment)) { ForEach(Equipment.allCases) { Text($0.label).tag($0) } }
                Picker("Main workout", selection: store.bind(\.mainPlan)) {
                    Text("My routines in turn").tag(MainPlan.rotate)
                    Text("My routines by weekday").tag(MainPlan.week)
                    Text("Pick for me").tag(MainPlan.pick)
                }
                Toggle("Outdoor: 30-minute morning run", isOn: store.bind(\.morningRun))
            } footer: {
                Text("By weekday follows the week below, with cardio, stretching or core on easy days. In turn means one of your routines every day. Pick for me rotates muscle groups, with no more than four strength days in a week.")
            }
            Section("My routines") {
                ForEach(store.settings.routines) { r in NavigationLink(r.name.isEmpty ? "Untitled" : r.name) { RoutineEditor(id: r.id) } }
                    .onDelete { set in
                        store.updateSettings { s in
                            let gone = Set(set.map { s.routines[$0].id })
                            s.routines.remove(atOffsets: set)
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
        }
        .scrollContentBackground(.hidden).background(Palette.page).navigationTitle("Workouts")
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
            } header: { Text("One exercise per line") } footer: { Text("You can paste a whole routine.") }
        }
        .scrollContentBackground(.hidden).background(Palette.page).navigationTitle("Routine").navigationBarTitleDisplayMode(.inline)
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
            } footer: { Text("Applies to snapshots saved from now on.") }
        }
        .scrollContentBackground(.hidden).background(Palette.page).navigationTitle("Snapshot contents")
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
                    HStack(spacing: 14) {
                        Group {
                            if let custom, let i = store.image(custom, maxPixels: 300) { Image(uiImage: i).resizable().scaledToFit() } else { Critter(kind: t, awake: true) }
                        }
                        .frame(width: 48, height: 48)
                        VStack(alignment: .leading) {
                            Text(custom == nil ? Critter.name(t) : "Your picture")
                            Text(t.label).font(.subheadline).foregroundStyle(Palette.soft)
                        }
                        Spacer()
                        Menu("Change") {
                            Button("Use my own picture", systemImage: "photo") { picking = t }
                            if let custom {
                                Button("Use \(Critter.name(t))", systemImage: "arrow.uturn.backward") {
                                    store.updateSettings { $0.companionImages[t.rawValue] = nil }
                                    store.deletePhoto(custom)
                                }
                            }
                        }
                    }
                }
            } footer: { Text("Pictures with a transparent background look best.") }
        }
        .scrollContentBackground(.hidden).background(Palette.page).navigationTitle("Creatures")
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
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 12) {
                        HStack(spacing: 2) { ForEach(TaskKind.allCases) { Critter(kind: $0, awake: true) } }
                        Text("Six creatures sleep in the moss. Each one wakes when you finish its task for the day.")
                            .font(.subheadline).foregroundStyle(Palette.soft).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                }
                .listRowBackground(Color.clear)
                Section {
                    StartDatePicker()
                    LabeledContent("Starting weight (lb)") { TextField("Weight", value: store.bind(\.startWeight), format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                    Stepper("Height: \(Int(store.settings.heightIn) / 12) ft \((store.settings.heightIn.truncatingRemainder(dividingBy: 12)).lbs) in", value: store.bind(\.heightIn), in: 54...84, step: 0.5)
                    Stepper("Body fat: \(store.settings.food.bodyFat.lbs)%", value: store.bind(\.food.bodyFat), in: 8...50, step: 0.5)
                    Picker("Equipment", selection: store.bind(\.equipment)) { ForEach(Equipment.allCases) { Text($0.label).tag($0) } }
                } footer: {
                    Text("Used for your food targets. A rough body fat guess is fine, and all of this stays on this iPhone.")
                }
                Section("Make it yours") {
                    NavigationLink { HabitsForm() } label: { LabeledContent("Habits", value: store.settings.goals.habits.isEmpty ? "Add" : "\(store.settings.goals.habits.count)") }
                    NavigationLink { InterestsForm() } label: { LabeledContent("Book interests", value: store.settings.interests.isEmpty ? "Choose" : "\(store.settings.interests.count)") }
                }
                Section {
                    Picker("If you miss a day", selection: store.bind(\.missRule)) {
                        Text("Back to day 1").tag(MissRule.restart)
                        Text("Keep my count").tag(MissRule.keepGoing)
                    }
                } footer: {
                    Text("The original rules send you back to day 1. A day is missed if anything is unfinished at 3 AM.")
                }
                Section {
                    WaterGoalStepper()
                } footer: {
                    Text("The original rules ask for a gallon, 128 oz. Spread it through the day rather than drinking a lot at once.")
                }
            }
            .scrollContentBackground(.hidden).background(Palette.page)
            .navigationTitle("Welcome to Habiscus")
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

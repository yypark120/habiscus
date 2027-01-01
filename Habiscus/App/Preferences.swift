import SwiftUI

/// Units, weight, height and a goal weight.
struct BodyForm: View {
    @Environment(Store.self) private var store
    var body: some View {
        Form {
            Section { BodyFields() }
            Section {
                Toggle("Goal weight", isOn: .init(get: { store.settings.goalWeight != nil }, set: { on in store.updateSettings { $0.goalWeight = on ? store.planWeight : nil } }))
                if let g = store.settings.goalWeight {
                    WeightField(label: "Goal", value: .init(get: { g }, set: { v in store.updateSettings { $0.goalWeight = v } }))
                }
            } footer: {
                if let g = store.settings.goalWeight, g * 703 / (store.settings.heightIn * store.settings.heightIn) < 18.5 {
                    Text("This is under a BMI of 18.5, which counts as underweight for most adults. Talk to a doctor before aiming for it.")
                } else if store.settings.goalWeight != nil { Text("Doesn't change your calories.") }
            }
            HealthSection("Calorie and protein targets are estimates, not medical advice.")
        }
        .formPage().snug().navigationTitle("Weight and height").navigationBarTitleDisplayMode(.inline)
    }
}

struct BodyFields: View {
    @Environment(Store.self) private var store
    var body: some View {
        let u = store.settings.bodyUnit
        Picker("Units", selection: store.bind(\.bodyUnit)) { ForEach(BodyUnit.allCases) { Text($0.label).tag($0) } }
        WeightField(label: "Starting weight", value: store.bind(\.startWeight))
        if u == .lb {
            Stepper(value: store.bind(\.heightIn), in: 48...90, step: 0.5) { Dial("Height", u.height(store.settings.heightIn)) }
        } else {
            Stepper(value: .init(get: { Int((store.settings.heightIn * 2.54).rounded()) }, set: { v in store.updateSettings { $0.heightIn = Double(v) / 2.54 } }), in: 122...229) { Dial("Height", u.height(store.settings.heightIn)) }
        }
    }
}

/// Types in pounds or kilograms, stores pounds.
struct WeightField: View {
    var label: String
    @Binding var value: Double
    @Environment(Store.self) private var store
    var body: some View {
        let u = store.settings.bodyUnit
        LabeledContent("\(label) (\(u.rawValue))") {
            TextField("Weight", value: .init(get: { u.shown(value) }, set: { if $0 > 0 { value = u.stored($0) } }), format: .number.precision(.fractionLength(0...1)))
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).accessibilityLabel(label)
        }
    }
}

struct TodayCardsForm: View {
    @Environment(Store.self) private var store
    var body: some View {
        let s = store.settings, hidden = TodayCard.allCases.filter { !s.isShown($0) }
        List {
            Section {
                ForEach(s.shownCards) { c in
                    let fixed = c.tasks.contains(where: s.goals.tasks.contains)
                    HStack {
                        Text(c.label)
                        Spacer()
                        if fixed { Text("Needed").font(.subheadline).foregroundStyle(Palette.soft) }
                        else { Button("Hide") { Feedback.play(.rustle); withAnimation { store.updateSettings { $0.cards.removeAll { $0 == c } } } }.buttonStyle(.borderless) }
                    }
                }
                .onMove { from, to in store.updateSettings { var c = $0.shownCards; c.move(fromOffsets: from, toOffset: to); $0.cards = c } }
            } footer: { Text("To hide a needed card, turn its task off in Daily goals.") }
            if !hidden.isEmpty {
                Section("Hidden") {
                    ForEach(hidden) { c in
                        HStack { Text(c.label); Spacer(); Button("Show") { Feedback.play(.rustle); withAnimation { store.updateSettings { $0.cards = $0.shownCards + [c] } } }.buttonStyle(.borderless) }
                    }
                }
            }
            Section { Toggle("Add an outfit photo", isOn: store.bind(\.outfitPhotos)) }
        }
        .environment(\.editMode, .constant(.active))
        .formPage().snug().navigationTitle("Cards on Today").navigationBarTitleDisplayMode(.inline)
    }
}

struct MoodForm: View {
    @Environment(Store.self) private var store
    var body: some View {
        Form {
            Section {
                ForEach(Mood.allCases) { m in
                    HStack(spacing: 12) {
                        Image(systemName: m.symbol).symbolRenderingMode(.hierarchical).foregroundStyle(m.color).frame(width: 30).accessibilityHidden(true)
                        TextField(m.label, text: .init(get: { store.settings.moodNames[m.rawValue] ?? "" }, set: { v in store.updateSettings { $0.moodNames[m.rawValue] = v.isEmpty ? nil : String(v.prefix(14)) } }), placeholder: Palette.ink).accessibilityLabel("Word for \(m.label)")
                    }
                }
            } footer: { Text("Also used in the mood reminder.") }
            HealthSection("The mood check-in is a diary, not a screening.")
        }
        .formPage().snug().navigationTitle("Mood words").navigationBarTitleDisplayMode(.inline)
    }
}

struct RemindersForm: View {
    @Environment(Store.self) private var store
    var body: some View {
        Form {
            Section {
                ForEach(store.settings.reminders.indices.filter { store.settings.reminders[$0].kind != .outfitPhoto || store.settings.outfitPhotos }, id: \.self) { i in
                    let r = store.settings.reminders[i]
                    NavigationLink { ReminderForm(i: i) } label: { LabeledContent(Reminder.label(r.kind), value: r.on ? summary(r) : "Off") }
                }
            } footer: { Text("Habits have their own reminders, in Habits.") }
        }
        .formPage().snug().navigationTitle("Reminders").navigationBarTitleDisplayMode(.inline)
    }
    private func summary(_ r: Reminder) -> String {
        let t = r.times.count == 1 ? Day.at(minutes: r.times[0], on: store.today).formatted(date: .omitted, time: .shortened) : "\(r.times.count) times"
        return (r.days?.count ?? 7) == 7 ? t : "\(t), \(r.days!.count) days"
    }
}

struct ReminderForm: View {
    var i: Int
    @Environment(Store.self) private var store
    var body: some View {
        let r = store.settings.reminders[i]
        Form {
            Section {
                Toggle("Remind me", isOn: store.bind(\.reminders[i].on))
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
                    if r.times.count < 10 {
                        Button("Add a time") { store.updateSettings { s in s.reminders[i].times.append(min((s.reminders[i].times.max() ?? 540) + 60, 1439)) } }
                    }
                }
            } footer: { if r.on && r.times.count > 1 { Text("Swipe a time to remove it.") } }
            if r.on {
                Section {
                    WeekdayPicker(days: .init(get: { r.days ?? Array(1...7) }, set: { d in if !d.isEmpty { store.updateSettings { $0.reminders[i].days = d.count == 7 ? nil : d } } }))
                }
                Section { TextField("Default message", text: .init(get: { r.message ?? "" }, set: { v in store.updateSettings { $0.reminders[i].message = v.isEmpty ? nil : v } }), axis: .vertical) } header: { Text("Message") }
            }
        }
        .formPage().navigationTitle(Reminder.label(r.kind)).navigationBarTitleDisplayMode(.inline)
    }
}

/// Seven round buttons, Monday first.
struct WeekdayPicker: View {
    @Binding var days: [Int]
    var tint = Palette.moss
    var body: some View {
        HStack(spacing: 6) {
            ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { d in
                let on = days.contains(d)
                Button { Feedback.play(.rustle); days = on ? days.filter { $0 != d } : (days + [d]).sorted() } label: {
                    Text(Day.calendar.veryShortWeekdaySymbols[d - 1]).font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(on ? Palette.card : Palette.ink).background(on ? tint : Palette.well, in: .circle)
                }
                .buttonStyle(.plain).accessibilityLabel(Day.calendar.weekdaySymbols[d - 1]).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

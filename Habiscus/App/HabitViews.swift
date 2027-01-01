import SwiftUI
import UIKit

extension HabitTint {
    var color: Color {
        switch self {
        case .moss: Palette.moss
        case .water: Palette.water
        case .clay: Palette.clay
        case .sun: Palette.sun
        case .plum: Palette.plum
        }
    }
}

struct HabitIcon: View {
    var habit: Habit
    var size = 38.0
    var body: some View {
        Group {
            if habit.isEmoji { Text(habit.icon).font(.system(size: size * 0.55)) }
            else { Image(systemName: habit.icon).font(.system(size: size * 0.44, weight: .medium)).foregroundStyle(habit.tint.color) }
        }
        .frame(width: size, height: size).background(habit.tint.color.opacity(0.16), in: .circle).accessibilityHidden(true)
    }
}

/// The day's own habits, in the order of the day.
struct HabitsCard: View {
    var key: String
    @Environment(Store.self) private var store

    var body: some View {
        let log = store.log(key), due = log.dueHabits
        Card(title: "Habits", done: !due.isEmpty && due.allSatisfy { log.isDone($0) }) {
            if due.isEmpty, !log.goals.habits.isEmpty {
                Text("Nothing due today.").font(.subheadline).foregroundStyle(Palette.soft)
            }
            ForEach(due) { h in HabitRow(habit: h, key: key) }
        }
    }
}

/// A habit as one button. Tap it to move it along. Hold it to take that back.
struct HabitChip: View {
    var habit: Habit
    var key: String
    @Environment(\.dynamicTypeSize) private var type
    @Environment(Store.self) private var store

    private func change(_ sound: Feedback.Moment = .tap, _ f: @escaping (inout DayLog) -> Void) {
        Feedback.play(sound)
        withAnimation(.snappy) { store.update(key, f) }
    }

    var body: some View {
        let log = store.log(key), done = log.isDone(habit), amount = log.progress(habit)
        Group {
            if habit.kind == .steps {
                Menu {
                    ForEach(habit.steps, id: \.self) { s in
                        Toggle(s, isOn: .init(get: { store.log(key).entry(habit).steps.contains(s) }, set: { _ in change(.rustle) { $0.toggle(habit, step: s) } }))
                    }
                    Button(done ? "Clear" : "Mark all done") { change { $0.set(habit, done: !done) } }
                } label: { face(done, amount) }
            } else {
                Button {
                    change { d in
                        switch habit.kind {
                        case _ where done: d.set(habit, done: false)
                        case .count: d.set(habit, amount: amount + 1)
                        case .minutes: d.set(habit, amount: amount + 5)
                        default: d.set(habit, done: true)
                        }
                    }
                } label: { face(done, amount) }
                .contextMenu {
                    if !done { Button("Mark done", systemImage: "checkmark") { change { $0.set(habit, done: true) } } }
                    if amount > 0 {
                        if habit.kind == .count { Button("Take one back", systemImage: "minus") { change { $0.set(habit, amount: amount - 1) } } }
                        if habit.kind == .minutes { Button("Take 5 min back", systemImage: "minus") { change { $0.set(habit, amount: amount - 5) } } }
                        Button("Clear", systemImage: "arrow.uturn.backward") { change { $0.set(habit, done: false) } }
                    }
                    if !habit.note.isEmpty { Text(habit.note) }
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(habit.title).accessibilityValue(done ? "Done" : habit.kind == .check ? "Not done" : "\(amount) of \(habit.goal)")
    }

    private func face(_ done: Bool, _ amount: Int) -> some View {
        HStack(spacing: 9) {
            HabitIcon(habit: habit, size: 34).progressRing(done ? 1 : Double(amount) / Double(max(habit.goal, 1)), done: done, tint: habit.tint.color)
            VStack(alignment: .leading, spacing: 0) {
                Text(habit.title).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink).lineLimit(type.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.75)
                if habit.kind != .check { Text("\(amount) of \(habit.goal)\(habit.kind == .minutes ? " min" : "")").font(.caption).foregroundStyle(Palette.soft).contentTransition(.numericText(value: Double(amount))) }
            }
            .multilineTextAlignment(.leading)
        }
        .padding(.leading, 8).padding(.trailing, 10).padding(.vertical, 7).frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
        .background(done ? habit.tint.color.opacity(0.14) : Palette.well.opacity(0.6), in: .rect(cornerRadius: 16)).contentShape(.rect(cornerRadius: 16))
    }
}

extension View {
    /// A ring showing how far along something is, with a checkmark once it's done.
    func progressRing(_ share: Double, done: Bool, tint: Color) -> some View {
        overlay { if share > 0 { Circle().trim(from: 0, to: share).stroke(tint, style: .init(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90)) } }
            .overlay(alignment: .bottomTrailing) {
                if done { Image(systemName: "checkmark.circle.fill").font(.system(size: 14)).foregroundStyle(Palette.card, Palette.moss).offset(x: 4, y: 3) }
            }
    }
}
extension Habit {
    static func new(on day: String) -> Habit { var h = Habit(); h.startsOn = day; return h }
}

private struct HabitRow: View {
    var habit: Habit
    var key: String
    @Environment(Store.self) private var store

    private func change(_ sound: Feedback.Moment = .tap, _ f: @escaping (inout DayLog) -> Void) {
        Feedback.play(sound)
        withAnimation(.snappy) { store.update(key, f) }
    }

    var body: some View {
        let log = store.log(key), done = log.isDone(habit), amount = log.progress(habit)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                HabitIcon(habit: habit)
                VStack(alignment: .leading, spacing: 1) {
                    Text(habit.title)
                    let s = subtitle(log)
                    if !s.isEmpty { Text(s).font(.subheadline).foregroundStyle(Palette.soft) }
                }
                Spacer(minLength: 4)
                if !done, habit.kind == .count || habit.kind == .minutes {
                    let step = habit.kind == .minutes ? 5 : 1
                    Button("+\(step)") { change { $0.set(habit, amount: amount + step) } }.buttonStyle(.glass).accessibilityLabel("Add \(step) to \(habit.title)")
                }
                Button { change { $0.set(habit, done: !done) } } label: {
                    Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(done ? Palette.moss : Palette.soft).frame(width: 40, height: 40).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityLabel(habit.title).accessibilityValue(done ? "Done" : "Not done")
            }
            if habit.kind == .steps && !done {
                ForEach(habit.steps, id: \.self) { s in
                    let on = log.entry(habit).steps.contains(s)
                    Button { change(.rustle) { $0.toggle(habit, step: s) } } label: {
                        Label(s, systemImage: on ? "checkmark.square.fill" : "square").font(.subheadline)
                            .foregroundStyle(on ? Palette.soft : Palette.ink).frame(maxWidth: .infinity, minHeight: 30, alignment: .leading).contentShape(.rect)
                    }
                    .buttonStyle(.plain).padding(.leading, 50).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .contentShape(.rect)
        .contextMenu {
            if amount > 0 {
                if habit.kind == .count { Button("Take one back", systemImage: "minus") { change { $0.set(habit, amount: amount - 1) } } }
                if habit.kind == .minutes { Button("Take 5 min back", systemImage: "minus") { change { $0.set(habit, amount: amount - 5) } } }
                Button("Clear", systemImage: "arrow.uturn.backward") { change { $0.set(habit, done: false) } }
            }
            if !habit.note.isEmpty { Text(habit.note) }
        }
    }

    private func subtitle(_ log: DayLog) -> String {
        let n = log.progress(habit)
        var out: [String] = []
        switch habit.kind {
        case .check: break
        case .count: out.append("\(n) of \(habit.goal)" + (habit.unit.isEmpty ? "" : " \(habit.unit)"))
        case .minutes: out.append("\(n) of \(habit.goal) min")
        case .steps: out.append("\(n) of \(habit.goal)")
        }
        if let w = habit.weeklyGoal { out.append("\(HabitStats.timesThisWeek(habit, days: store.days, on: key)) of \(w) this week") }
        let s = HabitStats.streak(habit, days: store.days, today: key)
        if s > 1 { out.append(habit.weeklyGoal == nil ? "\(s) in a row" : "\(s) weeks in a row") }
        if out.isEmpty && habit.part != .anytime { out.append(habit.part.label) }
        return out.joined(separator: " · ")
    }
}

struct HabitsForm: View {
    @Environment(Store.self) private var store
    @State private var editing: Habit?

    init() {
        #if DEBUG
        if Demo.value("-habit") != nil { _editing = State(initialValue: Store.shared.settings.goals.habits.first) }
        #endif
    }

    var body: some View {
        let mine = store.settings.goals.habits
        List {
            Section {
                ForEach(mine) { h in
                    Button { Feedback.play(.tap); editing = h } label: {
                        HStack(spacing: 12) {
                            HabitIcon(habit: h)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(h.title).foregroundStyle(Palette.ink)
                                Text([h.paused ? "Paused" : h.frequencyText, h.required && h.canBeRequired ? "Needed for a full day" : nil].compactMap { $0 }.joined(separator: " · "))
                                    .font(.subheadline).foregroundStyle(Palette.soft)
                            }
                            Spacer()
                            if h.remind { Image(systemName: "bell.fill").font(.footnote).foregroundStyle(Palette.soft).accessibilityLabel("Reminder on") }
                        }
                    }
                }
                .onMove { a, b in store.updateSettings { $0.goals.habits.move(fromOffsets: a, toOffset: b) } }
                Button("New habit", systemImage: "plus") { editing = .new(on: store.today) }
            }
            let ideas = Habit.ideas.filter { i in !mine.contains { $0.title == i.title } }
            if !ideas.isEmpty {
                Section("Ideas") {
                    ForEach(ideas) { i in
                        Button { Feedback.play(.tap); var h = i; h.id = UUID(); h.startsOn = store.today; editing = h } label: {
                            HStack(spacing: 12) { HabitIcon(habit: i, size: 32); Text(i.title).foregroundStyle(Palette.ink); Spacer(); Image(systemName: "plus").foregroundStyle(Palette.soft) }
                        }
                    }
                }
            }
        }
        .formPage().navigationTitle("Habits")
        .toolbar { if mine.count > 1 { EditButton() } }
        .sheet(item: $editing) { HabitEditor(habit: $0).fontDesign(.rounded).tint(Palette.moss) }
    }
}

struct HabitEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var h: Habit
    @State private var steps: String
    @State private var emoji: Bool
    @State private var deleting = false

    init(habit: Habit) {
        _h = State(initialValue: habit); _steps = State(initialValue: habit.steps.joined(separator: "\n")); _emoji = State(initialValue: habit.isEmoji)
    }

    static let symbols = ["sparkles", "sun.max.fill", "moon.stars.fill", "drop.fill", "face.smiling", "mouth.fill", "shower.fill", "comb.fill", "pills.fill", "heart.fill", "bed.double.fill", "alarm.fill",
                          "figure.flexibility", "figure.yoga", "figure.walk", "dumbbell.fill", "bicycle", "brain.head.profile", "fork.knife", "carrot.fill", "cup.and.saucer.fill", "book.fill", "graduationcap.fill", "pencil.and.scribble",
                          "laptopcomputer", "iphone.slash", "phone.fill", "person.2.fill", "pawprint.fill", "leaf.fill", "washer.fill", "trash.fill", "dollarsign.circle.fill", "music.note", "paintpalette.fill", "camera.fill"]

    private enum Often: Hashable { case daily, weekdays, everyDays, perWeek }
    private var often: Binding<Often> {
        .init(get: { switch h.frequency { case .daily: .daily; case .weekdays: .weekdays; case .everyDays: .everyDays; case .perWeek: .perWeek } },
              set: { h.frequency = switch $0 { case .daily: .daily; case .weekdays: .weekdays([2, 3, 4, 5, 6]); case .everyDays: .everyDays(2); case .perWeek: .perWeek(3) } })
    }
    private var stepList: [String] {
        var seen = Set<String>()
        return steps.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && seen.insert($0).inserted }
    }
    private var ready: Bool {
        if case .weekdays(let d) = h.frequency, d.isEmpty { return false }
        return !h.title.trimmingCharacters(in: .whitespaces).isEmpty && (h.kind != .steps || !stepList.isEmpty)
    }
    private var existing: Bool { store.settings.goals.habits.contains { $0.id == h.id } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) { HabitIcon(habit: h, size: 44); TextField("Habit name", text: $h.title).font(.title3) }
                    TextField("Note to yourself (optional)", text: $h.note, axis: .vertical)
                }
                if existing { history }
                icon
                type
                frequency
                reminders
                Section {
                    Toggle("Needed for a full day", isOn: $h.required).disabled(!h.canBeRequired)
                    if existing { Toggle("Paused", isOn: $h.paused) }
                } footer: {
                    Text(!h.canBeRequired ? "Weekly habits have no set day, so they can't decide whether a day is full." : store.settings.missRule == .restart ? "When on, missing it sends you back to day 1." : "When on, a day without it counts as missed.")
                }
                if existing { Section { Button("Delete habit", role: .destructive) { Feedback.play(.tap); deleting = true }.foregroundStyle(Palette.red) } }
            }
            .formPage()
            .navigationTitle(existing ? "Edit habit" : "New habit").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(!ready) }
            }
            .confirmationDialog("Delete \(h.title)?", isPresented: $deleting, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { store.deleteHabit(h.id); dismiss() }
            } message: { Text("Earlier days keep their record.") }
        }
    }

    private func save() {
        h.title = h.title.trimmingCharacters(in: .whitespaces)
        if h.kind == .steps { h.steps = stepList }
        if !h.canBeRequired { h.required = false }
        h.times = Array(Set(h.times)).sorted()
        Feedback.play(.wake)
        store.saveHabit(h)
        if h.remind && store.settings.onboarded { Task { await Notifier.ask() } }
        dismiss()
    }

    /// The last five weeks, Monday first.
    private var history: some View {
        let end = HabitStats.weekStart(store.today), keys = (0..<35).map { Day.adding($0 - 28, to: end) }
        let n = HabitStats.streak(h, days: store.days, today: store.today)
        return Section {
            LazyVGrid(columns: Array(repeating: .init(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(keys, id: \.self) { k in
                    let done = store.days[k]?.isDone(h) == true
                    RoundedRectangle(cornerRadius: 7).fill(done ? h.tint.color : Palette.well).frame(height: 22)
                        .opacity(k > store.today ? 0.35 : 1)
                        .overlay { if k == store.today { RoundedRectangle(cornerRadius: 7).stroke(Palette.ink, lineWidth: 1.5) } }
                }
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .ignore).accessibilityLabel("Done on \(keys.filter { store.days[$0]?.isDone(h) == true }.count) of the last 35 days")
        } header: { Text("Last five weeks") } footer: { Text(n == 0 ? "Weeks run Monday to Sunday." : "\(n) \(h.weeklyGoal == nil ? (n == 1 ? "time" : "times") : (n == 1 ? "week" : "weeks")) in a row.") }
    }

    private var icon: some View {
        Section("Icon") {
            Segments("Icon type", selection: $emoji, [(false, "Symbol"), (true, "Emoji")])
                .onChange(of: emoji) { _, e in if !e && h.isEmoji { h.icon = "leaf.fill" } }
            if emoji {
                LabeledContent("Tap to choose") { EmojiField(text: .init(get: { h.isEmoji ? h.icon : "" }, set: { if !$0.isEmpty { h.icon = $0 } })).frame(width: 60, height: 40) }
            } else {
                LazyVGrid(columns: [.init(.adaptive(minimum: 42), spacing: 8)], spacing: 8) {
                    ForEach(Self.symbols, id: \.self) { s in
                        Button { Feedback.play(.rustle); h.icon = s } label: {
                            Image(systemName: s).frame(width: 42, height: 42).foregroundStyle(h.icon == s ? Palette.card : Palette.ink)
                                .background(h.icon == s ? h.tint.color : Palette.well, in: .rect(cornerRadius: 12))
                        }
                        .buttonStyle(.plain).accessibilityAddTraits(h.icon == s ? .isSelected : [])
                    }
                }
                .padding(.vertical, 4)
            }
            HStack {
                Text("Color"); Spacer()
                ForEach(HabitTint.allCases) { t in
                    Button { Feedback.play(.rustle); h.tint = t } label: {
                        Circle().fill(t.color).frame(width: 28, height: 28).overlay { if h.tint == t { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(Palette.card) } }.padding(4)
                    }
                    .buttonStyle(.plain).accessibilityLabel(t.rawValue).accessibilityAddTraits(h.tint == t ? .isSelected : [])
                }
            }
        }
    }

    private var type: some View {
        Section {
            Picker("Type", selection: $h.kind) { ForEach(HabitKind.allCases) { Text($0.label).tag($0) } }
            switch h.kind {
            case .check: EmptyView()
            case .count:
                Stepper("Goal: \(h.goal)", value: $h.target, in: 1...100)
                TextField("What you're counting, e.g. blocks", text: $h.unit)
            case .minutes: Stepper("Goal: \(h.goal) min", value: $h.target, in: 1...240, step: h.target < 5 ? 1 : 5)
            case .steps: TextField("Cleanser\nMoisturizer", text: $steps, axis: .vertical).lineLimit(3...15)
            }
        }
        .onChange(of: h.kind) { _, k in h.target = k == .minutes ? 10 : 1 }
    }

    private var frequency: some View {
        Section("How often") {
            Picker("Repeat", selection: often) {
                Text("Every day").tag(Often.daily); Text("Certain days").tag(Often.weekdays); Text("Every few days").tag(Often.everyDays); Text("Times a week").tag(Often.perWeek)
            }
            switch h.frequency {
            case .daily: EmptyView()
            case .weekdays(let days):
                WeekdayPicker(days: .init(get: { days }, set: { h.frequency = .weekdays($0) }), tint: h.tint.color)
            case .everyDays(let n): Stepper(h.frequencyText, value: .init(get: { n }, set: { h.frequency = .everyDays($0) }), in: 2...30)
            case .perWeek(let n): Stepper(h.frequencyText, value: .init(get: { n }, set: { h.frequency = .perWeek($0) }), in: 1...7)
            }
            Picker("Time of day", selection: $h.part) { ForEach(PartOfDay.allCases) { Text($0.label).tag($0) } }
            DatePicker("Starts", selection: .init(get: { Day.date(h.startsOn.isEmpty ? store.today : h.startsOn) }, set: { h.startsOn = Day.key(for: $0) }), displayedComponents: .date)
        }
    }

    private var reminders: some View {
        Section {
            Toggle("Remind me", isOn: $h.remind)
                .onChange(of: h.remind) { _, on in if on && h.times.isEmpty { h.times = [[.morning: 480, .afternoon: 840, .evening: 1260][h.part] ?? 720] } }
            if h.remind {
                ForEach(h.times.indices, id: \.self) { i in
                    DatePicker(h.times.count > 1 ? "Time \(i + 1)" : "Time", selection: .init(
                        get: { Day.at(minutes: i < h.times.count ? h.times[i] : 0, on: store.today) },
                        set: { d in let c = Day.calendar.dateComponents([.hour, .minute], from: d); if i < h.times.count { h.times[i] = c.hour! * 60 + c.minute! } }), displayedComponents: .hourAndMinute)
                }
                .onDelete(perform: h.times.count > 1 ? { h.times.remove(atOffsets: $0) } : nil)
                if h.times.count < 6 { Button("Add a time") { h.times.append(min((h.times.max() ?? 720) + 60, 1439)) } }
                TextField("Message (optional)", text: $h.message)
            }
        }
    }
}

/// A one-character field that opens on the emoji keyboard.
private struct EmojiField: UIViewRepresentable {
    @Binding var text: String

    final class Field: UITextField {
        override var textInputContextIdentifier: String? { "" }
        override var textInputMode: UITextInputMode? { UITextInputMode.activeInputModes.first { $0.primaryLanguage == "emoji" } ?? super.textInputMode }
    }
    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: EmojiField
        init(_ p: EmojiField) { parent = p }
        func textField(_ f: UITextField, shouldChangeCharactersIn r: NSRange, replacementString s: String) -> Bool {
            if let c = s.last, c.unicodeScalars.contains(where: { $0.properties.isEmojiPresentation || $0.value == 0xFE0F }) {
                parent.text = String(c); f.text = String(c); f.resignFirstResponder()
            }
            return false
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> Field {
        let f = Field(); f.delegate = context.coordinator; f.textAlignment = .center; f.font = .systemFont(ofSize: 26); f.placeholder = "🙂"; f.tintColor = .clear
        f.accessibilityLabel = "Emoji"
        return f
    }
    func updateUIView(_ f: Field, context: Context) { context.coordinator.parent = self; if f.text != text { f.text = text } }
}

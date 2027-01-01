import SwiftUI

/// Everything about how you eat: the goal, the diet, the numbers, the meals and your own rules.
struct FoodPlanForm: View {
    @Environment(Store.self) private var store

    private var style: Binding<EatingStyle> {
        .init(get: { store.settings.food.style }, set: { s in
            guard let share = s.share else { return }
            store.updateSettings { $0.food.carbShare = share; $0.food.netCarbs = s == .keto; $0.food.own["carbs"] = nil }
        })
    }

    var body: some View {
        let t = store.targets, f = store.settings.food
        Form {
            Section {
                ForEach(f.track) { n in if let v = t.amount(n) { LabeledContent(n == .carbs && f.netCarbs ? "Net carbs" : n.label, value: (n.isLimit ? "up to " : n == .fiber ? "at least " : n == .fat ? "about " : "") + "\(v.formatted()) \(n.unit)") } }
                if f.track.contains(.calories) {
                    if t.burn != t.calories { LabeledContent("Estimated burn", value: "\(t.burn.formatted()) cal") }
                    if abs(t.poundsPerWeek) >= 0.05 { LabeledContent(t.poundsPerWeek > 0 ? "Expected loss" : "Expected gain", value: "about \(store.settings.bodyUnit.text(abs(t.poundsPerWeek))) a week") }
                }
                NavigationLink("Numbers and targets") { NumbersForm() }
            } footer: {
                if t.holding && t.calories == t.burn && (f.deficit > 0 || f.own(.calories) != nil) { Text("Your weight is already low for your height, so this won't go below what you burn.") }
                else if t.floored { Text("Raised to your estimated resting burn.") }
            }
            Section("Goal") {
                FoodGoalFields()
                NavigationLink("Weight and height") { BodyForm() }
            }
            Section("Diet") {
                NavigationLink { DietsForm() } label: { LabeledContent("Diets", value: f.diets.isEmpty ? "None" : f.diets.map(\.label).joined(separator: ", ")) }
                Picker("Carbs", selection: style) { ForEach(EatingStyle.allCases.filter { $0 != .own || f.style == .own }) { Text($0.label).tag($0) } }
                if f.own(.carbs) == nil {
                    Stepper("\(Int((f.carbShare * 100).rounded()))% of calories from carbs", value: .init(get: { Int((f.carbShare * 100).rounded()) }, set: { v in store.updateSettings { $0.food.carbShare = Double(v) / 100 } }), in: 5...70, step: 5)
                }
                Toggle("Count net carbs", isOn: store.bind(\.food.netCarbs))
                Toggle("Leave out sweets", isOn: store.bind(\.food.skipSweets))
                Toggle("Less oil", isOn: store.bind(\.food.lessOil))
            }
            WordList(title: "My own diet goals", prompt: "No soda, veg with dinner…", words: store.bind(\.food.rules), footer: "Shown on Today beside Stuck to my plan.")
            WordList(title: "Never suggest", prompt: "Add a food or allergen", words: store.bind(\.food.avoid), lowercase: true, footer: "For an allergy, check the label at the hall too.")
            Section {
                ForEach(["Breakfast", "Lunch", "Dinner"], id: \.self) { m in
                    Toggle(m, isOn: .init(get: { f.eats.contains(m) }, set: { on in
                        store.updateSettings { $0.food.eats = ["Breakfast", "Lunch", "Dinner"].filter { $0 == m ? on : f.eats.contains($0) } }
                    }))
                    .disabled(f.eats == [m])
                }
                Stepper(f.snacks == 0 ? "Snacks: none" : "Snacks: \(f.snacks) cal", value: store.bind(\.food.snacks), in: 0...1000, step: 50)
            } header: { Text("Meals I eat") }
            Section("Michigan Dining") {
                Toggle("Suggest plates from the menus", isOn: store.bind(\.food.menus))
                if f.menus { Picker("Main dining hall", selection: store.bind(\.food.hall)) { ForEach(DiningHall.allCases) { Text($0.label).tag($0) } } }
            }
            HealthSection("Estimates, not medical advice. Talk to a doctor or dietitian before a big change.")
        }
        .formPage().navigationTitle("Food plan")
    }
}

struct DietsForm: View {
    @Environment(Store.self) private var store
    var body: some View {
        Form {
            Section {
                ForEach(Diet.allCases) { d in
                    let on = store.settings.food.diets.contains(d)
                    Button {
                        Feedback.play(.rustle)
                        store.updateSettings { s in s.food.diets = Diet.allCases.filter { $0 == d ? !on : s.food.diets.contains($0) } }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(d.label).foregroundStyle(Palette.ink)
                                if let t = d.detail { Text(t).font(.subheadline).foregroundStyle(Palette.soft) }
                            }
                            Spacer()
                            Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Palette.moss : Palette.soft)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                }
            } footer: {
                Text("Based on Michigan Dining's labels, allergen lists and dish names. Habiscus can't check certification or cross-contact, so ask the staff if it matters for your faith or an allergy.")
            }
        }
        .formPage().navigationTitle("Diets").navigationBarTitleDisplayMode(.inline)
    }
}

/// Which numbers to show, and your own value for any of them.
struct NumbersForm: View {
    @Environment(Store.self) private var store
    var body: some View {
        let auto = Targets(weightLb: store.planWeight, heightIn: store.settings.heightIn, plan: { var p = store.settings.food; p.own = [:]; return p }()), t = store.targets
        Form {
            Section {
                ForEach(Nutrient.allCases) { n in
                    Toggle(n.label, isOn: .init(get: { store.settings.food.track.contains(n) }, set: { on in
                        store.updateSettings { s in s.food.track = Nutrient.allCases.filter { $0 == n ? on : s.food.track.contains($0) } }
                    }))
                }
            } header: { Text("Show") } footer: { Text("Turn them all off to log food without any numbers.") }
            if !store.settings.food.track.isEmpty {
                Section {
                    ForEach(store.settings.food.track) { n in
                        LabeledContent(n == .calories ? n.label : "\(n.label) (\(n.unit))") {
                            TextField(auto.amount(n).map { "\($0) (auto)" } ?? "No limit", value: .init(get: { store.settings.food.own(n) }, set: { v in store.updateSettings { $0.food.own[n.rawValue] = v } }), format: .number.grouping(.never))
                                .keyboardType(.numberPad).multilineTextAlignment(.trailing).accessibilityLabel("\(n.label) target")
                        }
                    }
                    if !store.settings.food.own.isEmpty { Button("Back to automatic") { store.updateSettings { $0.food.own = [:] } } }
                } header: { Text("Daily targets") } footer: {
                    let apart = t.sumOfParts - t.calories
                    Text((abs(apart) > 60 ? "Protein, carbs and fat add up to \(t.sumOfParts) cal, which is \(abs(apart)) \(apart > 0 ? "over" : "under") your calories." : "")
                         + (t.floored ? "\(abs(apart) > 60 ? " " : "")Calories stay at or above \(t.resting), your estimated resting burn." : ""))
                }
            }
            HealthSection("Estimates, not medical advice.")
        }
        .formPage().navigationTitle("Numbers and targets").navigationBarTitleDisplayMode(.inline)
    }
}

/// A short list you type into, swipe to delete.
struct WordList: View {
    var title: String, prompt: String
    @Binding var words: [String]
    var lowercase = false
    var footer: String?
    @State private var word = ""
    var body: some View {
        Section {
            ForEach(words, id: \.self) { Text($0) }.onDelete { words.remove(atOffsets: $0) }
            TextField(prompt, text: $word).onSubmit {
                var w = word.trimmingCharacters(in: .whitespaces)
                if lowercase { w = w.lowercased() }
                if !w.isEmpty, !words.contains(w) { words.append(w) }
                word = ""
            }
        } header: { Text(title) } footer: { if let footer { Text(footer) } }
    }
}

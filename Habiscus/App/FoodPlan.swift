import SwiftUI

/// Everything about how you eat: the goal, the diet, the numbers, the meals and your own rules.
struct FoodPlanForm: View {
    @Environment(Store.self) private var store
    @Environment(\.dynamicTypeSize) private var type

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
                let shown = f.track.filter { t.amount($0) != nil }
                if !shown.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        LazyVGrid(columns: Array(repeating: .init(.flexible(), alignment: .topLeading), count: type.isAccessibilitySize ? 1 : 3), alignment: .leading, spacing: 8) {
                            ForEach(shown) { n in
                                VStack(alignment: .leading, spacing: 0) {
                                    Text("\(t.amount(n)!.formatted()) \(n.unit)").font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                                    Text((n == .carbs && f.netCarbs ? "Net carbs" : n.label) + (n.isLimit ? ", at most" : n == .fiber ? ", at least" : "")).font(.footnote).foregroundStyle(Palette.soft)
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                        if f.track.contains(.calories) { Text(rate(t)).font(.footnote).foregroundStyle(Palette.soft) }
                    }
                }
                NavigationLink("Weight and height") { BodyForm() }
                NavigationLink("Numbers and targets") { NumbersForm() }
            } header: { Text("Estimate based on your info") } footer: {
                if t.holding && t.calories == t.burn && (f.deficit > 0 || f.own(.calories) != nil) { Note("Your weight is already low for your height, so this won't go below what you burn.") }
                else if t.floored { Note("Raised to your estimated resting burn.") }
            }
            Section { FoodGoalFields() }
            Section {
                NavigationLink { DietsForm() } label: { LabeledContent("Diets", value: f.diets.isEmpty ? "None" : f.diets.map(\.label).joined(separator: ", ")) }
                Picker("Carbs", selection: style) { ForEach(EatingStyle.allCases.filter { $0 != .own || f.style == .own }) { Text($0.label).tag($0) } }
                if f.own(.carbs) == nil {
                    let share = Int((f.carbShare * 100).rounded())
                    Stepper(value: .init(get: { share }, set: { v in store.updateSettings { $0.food.carbShare = Double(v) / 100 } }), in: 5...70, step: 5) { Dial("", "\(share)%", "of calories from carbs") }
                }
                FoodHabits()
            }
            PhotoGuessSwitch()
            Section {
                NavigationLink("My own rules and foods to avoid") { FoodRulesForm() }
                NavigationLink("Meals and dining hall") { MealsForm() }
            }
            HealthSection("Estimates, not medical advice. Talk to a doctor or dietitian before a big change.")
        }
        .formPage().snug().moreBelow().barTitle("Food plan")
    }

    private func rate(_ t: Targets) -> String {
        let week = abs(t.poundsPerWeek) < 0.05 ? "" : " Expect to \(t.poundsPerWeek > 0 ? "lose" : "gain") about \(store.settings.bodyUnit.text(abs(t.poundsPerWeek))) a week."
        return "You burn about \(t.burn.formatted()) cal a day." + week
    }
}

/// Whether meal photos can be guessed at all. Not shown on a phone that never could.
struct PhotoGuessSwitch: View {
    @Environment(Store.self) private var store
    var body: some View {
        if Guesser.possible {
            Section {
                Toggle(isOn: store.bind(\.food.photoGuess)) {
                    Text("Guess food from photos")
                    Text("Apple Intelligence, on this iPhone only").font(.footnote).foregroundStyle(Palette.soft)
                }
            }
        }
    }
}

/// Small changes to what gets suggested.
struct FoodHabits: View {
    @Environment(Store.self) private var store
    var body: some View {
        Toggle(isOn: store.bind(\.food.netCarbs)) {
            Text("Count net carbs")
            Text("Carbs minus fiber").font(.footnote).foregroundStyle(Palette.soft)
        }
        Toggle("Less sweets", isOn: store.bind(\.food.skipSweets))
        Toggle("Less oil", isOn: store.bind(\.food.lessOil))
    }
}

/// How big each meal you eat should be.
struct MealSizes: View {
    @Environment(Store.self) private var store
    var body: some View {
        let f = store.settings.food
        ForEach(f.eats, id: \.self) { m in
            Picker(m, selection: .init(get: { f.size(m) }, set: { v in store.updateSettings { $0.food.sizes[m] = v } })) { ForEach(MealSize.allCases) { Text($0.label).tag($0) } }
        }
    }
}

struct DiningFields: View {
    @Environment(Store.self) private var store
    var body: some View {
        Toggle("Suggest plates from the menus", isOn: store.bind(\.food.menus))
        if store.settings.food.menus { Picker("Main dining hall", selection: store.bind(\.food.hall)) { ForEach(DiningHall.allCases) { Text($0.label).tag($0) } } }
    }
}

struct FoodRulesForm: View {
    @Environment(Store.self) private var store
    var body: some View {
        Form {
            WordList(title: "My own rules", prompt: "No soda, veg with dinner…", words: store.bind(\.food.rules), footer: "Shown on Today beside On plan.")
            WordList(title: "Never suggest", prompt: "Add a food or allergen", words: store.bind(\.food.avoid), lowercase: true, footer: "For an allergy, check the label at the hall too.")
        }
        .formPage().snug().barTitle("Rules and foods to avoid")
    }
}

struct MealsForm: View {
    @Environment(Store.self) private var store
    var body: some View {
        let f = store.settings.food
        Form {
            Section("Meals I eat") {
                ForEach(["Breakfast", "Lunch", "Dinner"], id: \.self) { m in
                    Toggle(m, isOn: .init(get: { f.eats.contains(m) }, set: { on in
                        store.updateSettings { $0.food.eats = ["Breakfast", "Lunch", "Dinner"].filter { $0 == m ? on : f.eats.contains($0) } }
                    }))
                    .disabled(f.eats == [m])
                }
                Stepper(value: store.bind(\.food.snacks), in: 0...1000, step: 50) { Dial("Snacks", f.snacks == 0 ? "None" : "\(f.snacks)", f.snacks == 0 ? "" : "cal") }
            }
            Section("Meal sizes") { MealSizes() }
            Section("Michigan Dining") { DiningFields() }
        }
        .formPage().snug().barTitle("Meals and dining hall")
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
                                if let t = d.detail { Note(t).font(.subheadline).foregroundStyle(Palette.soft) }
                            }
                            Spacer()
                            Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Palette.moss : Palette.soft)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                }
            } footer: {
                Note("Based on Michigan Dining's labels, allergen lists and dish names. Habiscus can't check certification or cross-contact, so ask the staff if it matters for your faith or an allergy.")
            }
        }
        .formPage().snug().moreBelow().barTitle("Diets")
    }
}

/// Which numbers to show, and your own value for any of them.
struct NumbersForm: View {
    @Environment(Store.self) private var store
    var body: some View {
        let auto = Targets(weightLb: store.planWeight, heightIn: store.settings.heightIn, plan: { var p = store.settings.food; p.own = [:]; return p }()), t = store.targets
        Form {
            Section {
                let on = store.settings.food.track
                ChipGrid(items: Nutrient.allCases, label: \.label, isOn: on.contains) { n in
                    Feedback.play(.tap)
                    store.updateSettings { s in s.food.track = Nutrient.allCases.filter { $0 == n ? !on.contains(n) : on.contains($0) } }
                }
                .listRowInsets(.init(top: 10, leading: 10, bottom: 10, trailing: 10))
            } header: { Text("Show") } footer: { Note("Turn them all off to log food without any numbers.") }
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
                    Note((abs(apart) > 60 ? "Protein, carbs and fat add up to \(t.sumOfParts) cal, which is \(abs(apart)) \(apart > 0 ? "over" : "under") your calories." : "")
                         + (t.floored ? "\(abs(apart) > 60 ? " " : "")Calories stay at or above \(t.resting), your estimated resting burn." : ""))
                }
            }
            HealthSection("Estimates, not medical advice.")
        }
        .formPage().snug().barTitle("Numbers and targets")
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

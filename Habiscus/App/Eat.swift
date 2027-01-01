import SwiftUI

/// What to eat at each meal, from today's Michigan Dining menus.
struct EatView: View {
    @Environment(Store.self) private var store
    @State private var dining = DiningLoader.shared
    @State private var date = ""
    @State private var hall = DiningHall.mosherJordan
    @State private var meal = ""
    @State private var options: [Plate] = []
    @State private var pick = 0
    @State private var plate = Plate(items: [])
    @State private var ranking: [(hall: DiningHall, plate: Plate)] = []
    @State private var checking = false
    @State private var adding = false

    private var menu: [HallMeal] { dining.menus[date]?[hall]?.meals ?? [] }
    private var items: [FoodItem] { menu.first { $0.name == meal }?.items ?? [] }
    private var isToday: Bool { date == store.today }
    private var eaten: [Meal] { store.log(date).meals }
    private var logged: Bool { eaten.contains { $0.slot == meal } }
    private var aim: MealAim { aim(for: menu) }
    private func aim(for menu: [HallMeal]) -> MealAim {
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return MealPlanner.aim(for: meal, served: menu.map(\.name), eaten: eaten, targets: store.targets, minuteNow: isToday ? c.hour! * 60 + c.minute! : nil)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    today
                    where_
                    if dining.loading && menu.isEmpty {
                        ProgressView("Getting the menu").frame(maxWidth: .infinity).padding(40)
                    } else if menu.isEmpty { empty } else {
                        Picker("Meal", selection: $meal) { ForEach(menu, id: \.name) { Text($0.name).tag($0.name) } }.pickerStyle(.segmented)
                        suggestion
                        halls
                        everything
                    }
                    Text("Nutrition is per serving, as published by Michigan Dining. Kitchens vary, so treat it as an estimate.").font(.footnote).foregroundStyle(Palette.soft)
                }
                .foregroundStyle(Palette.ink).padding(.horizontal, 16).padding(.bottom, 24)
            }
            #if DEBUG
            .defaultScrollAnchor(Demo.value("-anchor") == "mid" ? .center : Demo.value("-anchor") == "end" ? .bottom : .top)
            #endif
            .background(Palette.page).navigationTitle("Eat")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Previous day", systemImage: "chevron.left") { step(-1) }.disabled(date <= store.today)
                    Button("Next day", systemImage: "chevron.right") { step(1) }
                }
            }
            .refreshable { await dining.load([hall], date: date, fresh: true); replan() }
        }
        .onAppear {
            guard date.isEmpty else { return }
            hall = store.settings.food.hall; date = store.today
            #if DEBUG
            if let d = Demo.value("-date") { date = d }
            #endif
        }
        .onChange(of: store.today) { _, d in date = d }
        .task(id: "\(date)|\(hall.rawValue)") {
            guard !date.isEmpty else { return }
            ranking = []
            await dining.load([hall], date: date)
            if !Task.isCancelled { replan(chooseMeal: true) }
            #if DEBUG
            if Demo.value("-compare") != nil { try? await Task.sleep(for: .seconds(1)); await compare() }
            #endif
        }
        .onChange(of: meal) { ranking = []; replan() }
        .onChange(of: store.settings.food) { replan() }
        #if DEBUG
        .sheet(isPresented: .constant(Demo.value("-foodplan") != nil)) { NavigationStack { FoodPlanForm() } }
        #endif
        .sheet(isPresented: $adding, onDismiss: { replan() }) { MealSheet(key: date, slot: meal.isEmpty || meal == "Brunch" ? nil : meal) }
        .sheet(isPresented: $checking, onDismiss: { Task { await dining.load([hall], date: date); replan(chooseMeal: true) } }) {
            NavigationStack {
                DiningSite().navigationTitle("Michigan Dining").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { checking = false } } }
            }
        }
    }

    private func replan(chooseMeal: Bool = false) {
        if chooseMeal || !menu.contains(where: { $0.name == meal }) {
            let hour = Calendar.current.component(.hour, from: Date())
            let next = menu.filter { m in !eaten.contains { $0.slot == m.name } }.map(\.name)
            let guess = !isToday ? next.first : hour < 11 ? next.first : hour < 15 ? next.first { $0 != "Breakfast" } : next.last
            meal = guess ?? menu.last?.name ?? ""
        }
        let a = aim
        options = MealPlanner.plates(items, aim: a, plan: store.settings.food)
        pick = 0
        plate = options.first ?? Plate(items: [])
    }

    // MARK: Sections

    private var today: some View {
        let t = store.targets, log = store.log(date), left = t.calories - log.caloriesTotal, carbs = log.carbsTotal
        return Card(title: isToday ? "Today" : date.isEmpty ? "" : date.dayTitle, symbol: "flame.fill", tint: Palette.clay) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(abs(left))").font(.title.bold()).contentTransition(.numericText(value: Double(left)))
                Text(left >= 0 ? "cal left of \(t.calories)" : "cal over \(t.calories)").foregroundStyle(Palette.soft)
            }
            Meter(value: Double(log.caloriesTotal) / Double(t.calories), tint: Palette.clay)
            HStack(alignment: .firstTextBaseline) {
                Text("Protein").font(.subheadline.weight(.medium)); Spacer()
                Text("\(Int(log.proteinTotal)) of \(t.protein) g").font(.subheadline).foregroundStyle(Palette.soft)
            }
            Meter(value: log.proteinTotal / Double(t.protein), tint: Palette.moss)
            HStack(alignment: .firstTextBaseline) {
                Text("Carbs").font(.subheadline.weight(.medium)); Spacer()
                Text("\(Int(carbs)) of at most \(t.carbs) g").font(.subheadline).foregroundStyle(Palette.soft)
            }
            Meter(value: carbs / Double(max(t.carbs, 1)), tint: Palette.sun)
            HStack(alignment: .firstTextBaseline) {
                Text("Fiber").font(.subheadline.weight(.medium)); Spacer()
                Text("\(Int(log.fiberTotal)) of \(t.fiber) g").font(.subheadline).foregroundStyle(Palette.soft)
            }
            Meter(value: log.fiberTotal / Double(max(t.fiber, 1)), tint: Palette.plum)
            if isToday && !menu.isEmpty { Button("Ate something else", systemImage: "plus") { adding = true }.buttonStyle(.glass) }
        }
    }

    private var where_: some View {
        HStack {
            Label("Dining hall", systemImage: "building.2.fill").font(.subheadline.weight(.medium)).foregroundStyle(Palette.soft)
            Spacer()
            Picker("Dining hall", selection: $hall) { ForEach(DiningHall.allCases) { Text($0.label).tag($0) } }.pickerStyle(.menu).fixedSize()
        }
        .padding(.horizontal, 4)
    }
    private func step(_ n: Int) { Feedback.play(.tap); date = Day.adding(n, to: date) }

    private var empty: some View {
        Card(title: dining.problem == nil ? "No menu posted" : "Couldn't get the menu", symbol: "fork.knife", tint: Palette.soft) {
            switch dining.problem {
            case nil: Text("\(hall.label) has nothing listed for this day. It may be closed, or the menu isn't up yet. Try another hall or day, or add food by hand.")
            case .offline: Text("The dining site didn't answer. Check your connection and try again.")
            case .needsCheck: Text("The dining site is checking that you're a person. Open it, wait for the page to appear, then tap Done.")
            case .changed: Text("The dining site answered, but its menu couldn't be read. Its page layout may have changed.")
            }
            HStack {
                if dining.problem == .needsCheck || dining.problem == .changed { Button("Open the site") { checking = true } }
                if dining.problem != nil { Button("Try again") { Task { await dining.load([hall], date: date, fresh: true); replan(chooseMeal: true) } } }
                if isToday { Button("Add food", systemImage: "plus") { adding = true } }
            }
            .buttonStyle(.glass)
        }
    }

    private var suggestion: some View {
        let a = aim, t = plate.total
        return Card(title: logged ? "\(meal), logged" : "Your \(meal.lowercased())", symbol: "fork.knife", tint: Palette.moss, done: logged) {
            Text("Aim for about \(Int(a.calories)) cal and \(Int(a.protein)) g protein, with no more than \(Int(a.carbs)) g carbs.").font(.subheadline).foregroundStyle(Palette.soft)
            if plate.items.isEmpty { Text("Nothing here fits the plan. Add dishes from the full menu below.") }
            ForEach(plate.items) { i in
                FoodRow(food: i.food, servings: i.servings) { n in
                    withAnimation(.snappy) {
                        if n <= 0 { plate.items.removeAll { $0.id == i.id } } else if let k = plate.items.firstIndex(where: { $0.id == i.id }) { plate.items[k].servings = n }
                    }
                }
                Divider()
            }
            if !plate.items.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(Int(t.calories.rounded())) cal").font(.title2.bold()).contentTransition(.numericText(value: t.calories))
                    Text("\(Int(t.protein)) g protein · \(Int(t.carbs)) g carbs · \(Int(t.fiber)) g fiber").font(.subheadline.weight(.medium))
                    Text("\(Int(t.fat)) g fat · \(Int(t.sugar)) g sugar · \(Int(t.satFat)) g saturated fat · \(Int(t.sodium)) mg sodium").font(.footnote).foregroundStyle(Palette.soft)
                }
                HStack(spacing: 10) {
                    Button { log(t) } label: { Text(logged ? "Log again" : isToday ? "I ate this" : "Only for today").frame(maxWidth: .infinity).padding(.vertical, 4) }
                        .buttonStyle(MainButton()).disabled(!isToday)
                    if options.count > 1 {
                        Button { Feedback.play(.rustle); pick = (pick + 1) % options.count; withAnimation { plate = options[pick] } } label: {
                            Label("Swap", systemImage: "arrow.triangle.2.circlepath").padding(.vertical, 4)
                        }
                        .buttonStyle(.glass)
                    }
                }
            }
        }
    }

    private func log(_ t: Nutrition) {
        store.update(date) { $0.meals.append(Meal(name: plate.title, calories: Int(t.calories.rounded()), protein: t.protein, carbs: t.carbs, fat: t.fat, fiber: t.fiber, slot: meal)) }
        Feedback.play(.tap)
    }

    private var halls: some View {
        Card(title: "Other halls", symbol: "building.2.fill", tint: Palette.water) {
            if ranking.isEmpty {
                Button { Task { await compare() } } label: {
                    HStack { Text("Compare every hall for \(meal.lowercased())"); if dining.loading { ProgressView() } }
                }
                .buttonStyle(.glass).disabled(dining.loading)
            }
            ForEach(ranking, id: \.hall) { r in
                Button { Feedback.play(.tap); hall = r.hall } label: {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.hall.label + (r.hall == hall ? " (showing)" : "")).fontWeight(.medium)
                            Text(r.plate.title).font(.footnote).foregroundStyle(Palette.soft).multilineTextAlignment(.leading)
                        }
                        Spacer()
                        Text("\(Int(r.plate.total.calories)) cal\n\(Int(r.plate.total.protein)) g").font(.footnote).multilineTextAlignment(.trailing).foregroundStyle(Palette.soft)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            if !ranking.isEmpty { Text("Best fit first.").font(.footnote).foregroundStyle(Palette.soft) }
        }
    }

    private func compare() async {
        await dining.load(DiningHall.allCases, date: date)
        var found: [(DiningHall, Plate, Double)] = []
        for h in DiningHall.allCases {
            let all = dining.menus[date]?[h]?.meals ?? []
            guard let m = all.first(where: { $0.name == meal }) else { continue }
            let a = aim(for: all)
            if let p = MealPlanner.plates(m.items, aim: a, plan: store.settings.food, limit: 1).first {
                found.append((h, p, MealPlanner.fit(p, aim: a, plan: store.settings.food)))
            }
        }
        withAnimation { ranking = found.sorted { $0.2 < $1.2 }.map { ($0.0, $0.1) } }
    }

    private var everything: some View {
        Card(title: "Full menu", symbol: "list.bullet", tint: Palette.soft) {
            ForEach(items.map(\.station).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }, id: \.self) { s in
                Text(s).font(.subheadline.bold()).foregroundStyle(Palette.soft).padding(.top, 4)
                ForEach(items.filter { $0.station == s }) { f in
                    FoodRow(food: f, servings: plate.items.first { $0.id == f.id }?.servings ?? 0) { n in
                        withAnimation(.snappy) {
                            plate.items.removeAll { $0.id == f.id }
                            if n > 0 { plate.items.append(.init(food: f, servings: n)) }
                        }
                    }
                }
            }
        }
    }
}

/// A dish with its per-serving facts and a serving counter. Tap it for the rest of the label.
struct FoodRow: View {
    var food: FoodItem
    var servings: Double
    var set: (Double) -> Void
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10) {
                Button { withAnimation(.snappy) { open.toggle() } } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(food.name).fontWeight(.medium)
                        Text(food.hasFacts ? "\(Int(food.calories)) cal · \(Int(food.protein)) g protein · \(Int(food.carbs)) g carbs · \(Int(food.fiber)) g fiber\nper \(food.serving)" : "No nutrition facts published")
                            .font(.footnote).foregroundStyle(Palette.soft)
                    }
                    .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityHint("Shows all nutrition facts")
                if food.hasFacts {
                    HStack(spacing: 2) {
                        if servings > 0 {
                            step("minus", "Less \(food.name)", servings - 0.5)
                            Text(servings.formatted()).font(.subheadline.weight(.semibold)).monospacedDigit().frame(minWidth: 26).accessibilityLabel("\(servings.formatted()) servings")
                        }
                        step("plus", "More \(food.name)", servings == 0 ? 1 : servings + 0.5)
                    }
                }
            }
            if open && food.hasFacts {
                Text("\(Int(food.sugar)) g sugar · \(Int(food.fat)) g fat · \(Int(food.satFat)) g saturated\n\(Int(food.sodium)) mg sodium" + (food.allergens.isEmpty ? "" : "\nContains: " + food.allergens.joined(separator: ", ")))
                    .font(.footnote).foregroundStyle(Palette.soft)
            }
        }
    }
    private func step(_ icon: String, _ label: String, _ n: Double) -> some View {
        Button(label, systemImage: icon) { Feedback.play(.rustle); set(n) }
            .labelStyle(.iconOnly).font(.subheadline.bold()).frame(width: 36, height: 36).background(Palette.well, in: .circle).buttonStyle(.plain)
    }
}

struct FoodPlanForm: View {
    @Environment(Store.self) private var store
    @State private var word = ""
    var body: some View {
        let t = store.targets
        Form {
            Section {
                LabeledContent("Eat each day", value: "\(t.calories) cal")
                LabeledContent("Protein", value: "\(t.protein) g")
                LabeledContent("Fiber", value: "at least \(t.fiber) g")
                LabeledContent("Carbs and fat", value: "up to \(t.carbs) g and about \(t.fat) g")
                LabeledContent("Estimated burn", value: "\(t.burn) cal")
                LabeledContent("Expected loss", value: "about \(t.poundsPerWeek.lbs) lb a week")
            } footer: {
                Text("Based on your average weight this week (\(store.planWeight.lbs) lb) and body fat. " + (t.holding ? "Your weight is already low for your height, so there's no cut." : t.floored ? "Held at your resting burn, so this is less than the cut you chose." : "It never goes below your resting burn of \(t.resting) cal."))
            }
            Section {
                Stepper("Body fat: \(store.settings.food.bodyFat.lbs)%", value: store.bind(\.food.bodyFat), in: 8...50, step: 0.5)
                Picker("Activity", selection: store.bind(\.food.activity)) {
                    Text("Mostly sitting, light workouts").tag(1.35)
                    Text("Two workouts, one easy").tag(1.5)
                    Text("Two hard workouts, lots of walking").tag(1.65)
                }
                Picker("Carbs", selection: store.bind(\.food.carbShare)) {
                    Text("Balanced, 45%").tag(0.45); Text("Lower, 35%").tag(0.35); Text("Low, 25%").tag(0.25)
                }
                Picker("Daily cut", selection: store.bind(\.food.deficit)) {
                    Text("None, hold weight").tag(0); Text("300 cal, gentle").tag(300); Text("500 cal, steady").tag(500); Text("650 cal, faster").tag(650); Text("800 cal, fast").tag(800)
                }
            } footer: { Text("After two or three weeks, compare the Weight page in Journey with the expected loss and adjust activity to match.") }
            Section {
                Toggle("Leave out sweets", isOn: store.bind(\.food.skipSweets))
                Toggle("Less oil", isOn: store.bind(\.food.lessOil))
            } footer: {
                Text("Michigan Dining lists total sugar and fat, not added sugar or oil. Sweets are desserts, sweet breakfasts and anything over 12 g of sugar that isn't fruit. Oil is estimated from fried dishes and from fat in vegetables and grains. Ask for sauce on the side or plain steamed vegetables to cut it further.")
            }
            Section { Picker("Main dining hall", selection: store.bind(\.food.hall)) { ForEach(DiningHall.allCases) { Text($0.label).tag($0) } } }
            Section {
                ForEach(store.settings.food.avoid, id: \.self) { Text($0) }
                    .onDelete { set in store.updateSettings { $0.food.avoid.remove(atOffsets: set) } }
                TextField("Add a food or allergen", text: $word).onSubmit {
                    let w = word.trimmingCharacters(in: .whitespaces).lowercased()
                    if !w.isEmpty, !store.settings.food.avoid.contains(w) { store.updateSettings { $0.food.avoid.append(w) } }
                    word = ""
                }
            } header: { Text("Never suggest") } footer: {
                Text("Matches dish names and listed allergens: milk, eggs, peanuts, tree nuts, soy, wheat/barley/rye, fish, shellfish, sesame seed, pork, beef, alcohol. For an allergy, check the label at the hall too.")
            }
        }
        .scrollContentBackground(.hidden).background(Palette.page).navigationTitle("Food plan")
    }
}

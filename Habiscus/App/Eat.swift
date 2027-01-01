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
    @Environment(\.dynamicTypeSize) private var type

    private var menu: [HallMeal] { dining.menus[date]?[hall]?.meals ?? [] }
    private var items: [FoodItem] { menu.first { $0.name == meal }?.items ?? [] }
    private var isToday: Bool { date == store.today }
    private var eaten: [Meal] { store.log(date).meals }
    private var logged: Bool { eaten.contains { $0.slot == meal } }
    private var aim: MealAim { aim(for: menu) }
    private func aim(for menu: [HallMeal]) -> MealAim {
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return MealPlanner.aim(for: meal, served: menu.map(\.name), eaten: eaten, targets: store.targets, minuteNow: isToday ? c.hour! * 60 + c.minute! : nil, plan: store.settings.food)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                HillHeader(title: "Eat", cast: [.init(kind: .diet, awake: store.log(store.today).isDone(.diet), size: 150)]) {
                    HStack(spacing: 8) {
                        Button("Previous day", systemImage: "chevron.left") { step(-1) }.disabled(date <= store.today)
                        Button("Next day", systemImage: "chevron.right") { step(1) }
                    }
                    .labelStyle(.iconOnly).buttonStyle(.glass).buttonBorderShape(.circle)
                }
                VStack(spacing: 14) {
                    today
                    if store.settings.food.menus {
                    where_
                    if dining.loading && menu.isEmpty {
                        ProgressView("Getting the menu").frame(maxWidth: .infinity).padding(40)
                    } else if menu.isEmpty { empty } else {
                        Picker("Meal", selection: $meal) { ForEach(menu, id: \.name) { Text($0.name).tag($0.name) } }.pickerStyle(.segmented)
                        suggestion
                        halls
                        everything
                    }
                    }
                    HealthNote(!store.settings.food.menus ? "Targets are general guidelines, not medical advice." : "Targets are general guidelines, not medical advice. Nutrition is per serving, as published by Michigan Dining. Kitchens vary, so treat it as an estimate.")
                }
                .foregroundStyle(Palette.ink).padding(.horizontal, 16).padding(.bottom, 24)
            }
            #if DEBUG
            .defaultScrollAnchor(Demo.value("-anchor") == "mid" ? .center : Demo.value("-anchor") == "end" ? .bottom : .top)
            #endif
            .ignoresSafeArea(edges: .top).background(Palette.page)
            .navigationTitle("Eat").toolbarVisibility(.hidden, for: .navigationBar)
            .refreshable { guard store.settings.food.menus else { return }; await dining.load([hall], date: date, fresh: true); replan() }
        }
        .onAppear {
            guard date.isEmpty else { return }
            hall = store.settings.food.hall; date = store.today
            #if DEBUG
            if let d = Demo.value("-date") { date = d }
            #endif
        }
        .onChange(of: store.today) { _, d in date = d }
        .task(id: "\(date)|\(hall.rawValue)|\(store.settings.food.menus)") {
            guard !date.isEmpty, store.settings.food.menus else { return }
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
            let next = menu.filter { m in store.settings.food.has(m.name) && !eaten.contains { $0.slot == m.name } }.map(\.name)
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
        let t = store.targets, log = store.log(date), plan = store.settings.food, left = t.calories - log.caloriesTotal
        let tints: [Nutrient: Color] = [.protein: Palette.moss, .carbs: Palette.sun, .fat: Palette.clay, .fiber: Palette.plum, .sugar: Palette.stone, .sodium: Palette.water]
        return Card(title: isToday ? "Today" : date.isEmpty ? "" : date.dayTitle) {
            if plan.track.contains(.calories) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(abs(left))").font(.title.bold()).contentTransition(.numericText(value: Double(left)))
                    Text(left >= 0 ? "cal left of \(t.calories)" : "cal over \(t.calories)").foregroundStyle(Palette.soft)
                }
                Meter(value: Double(log.caloriesTotal) / Double(t.calories), tint: TaskKind.diet.color)
            }
            ForEach(plan.track.filter { $0 != .calories }) { n in
                HStack(alignment: .firstTextBaseline) {
                    Text(n == .carbs && plan.netCarbs ? "Net carbs" : n.label).font(.subheadline.weight(.medium)); Spacer()
                    Text(store.progress(n, log) + (n.isLimit && t.amount(n) != nil ? " max" : "")).font(.subheadline).foregroundStyle(Palette.soft)
                }
                if let goal = t.amount(n) {
                    let now = n == .carbs && plan.netCarbs ? max(0, log.total(.carbs) - log.total(.fiber)) : log.total(n)
                    Meter(value: now / Double(max(goal, 1)), tint: tints[n] ?? Palette.moss)
                }
            }
            if plan.track.isEmpty { Text(log.meals.isEmpty ? "Nothing logged yet" : log.meals.map(\.name).joined(separator: ", ")).foregroundStyle(Palette.soft) }
            (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))) {
                if isToday && (!menu.isEmpty || !plan.menus) { Button(plan.menus ? "Ate something else" : "Add food", systemImage: "plus") { adding = true } }
                NavigationLink { FoodPlanForm() } label: { Label("Food plan", systemImage: "slider.horizontal.3") }
            }
            .buttonStyle(.glass)
        }
    }

    private var where_: some View {
        SideBySide(spacing: 8) {
            Label("Dining hall", systemImage: "building.2.fill").font(.subheadline.weight(.medium)).foregroundStyle(Palette.soft)
            Spacer()
            Picker("Dining hall", selection: $hall) { ForEach(DiningHall.allCases) { Text($0.label).tag($0) } }.pickerStyle(.menu).fixedSize()
        }
        .padding(.horizontal, 4)
    }
    private func step(_ n: Int) { Feedback.play(.tap); date = Day.adding(n, to: date) }

    private var empty: some View {
        Card(title: dining.problem == nil ? "No menu posted" : "Couldn't get the menu") {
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
        return Card(title: logged ? "\(meal), logged" : "Your \(meal.lowercased())", done: logged) {
            let plan = store.settings.food
            let goals = [plan.track.contains(.calories) ? "about \(Int(a.calories)) cal" : nil, plan.track.contains(.protein) ? "\(Int(a.protein)) g protein" : nil, plan.track.contains(.carbs) ? "no more than \(Int(a.carbs)) g \(plan.netCarbs ? "net carbs" : "carbs")" : nil].compactMap { $0 }
            if !goals.isEmpty { Text("Aim for " + goals.formatted(.list(type: .and)) + ".").font(.subheadline).foregroundStyle(Palette.soft) }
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
                let small: [Nutrient] = [.fat, .sugar, .sodium]
                if !plan.track.isEmpty { VStack(alignment: .leading, spacing: 6) {
                    if plan.track.contains(.calories) { Text("\(Int(t.calories.rounded())) cal").font(.title2.bold()).contentTransition(.numericText(value: t.calories)) }
                    Text(plan.text(t, only: [.protein, .carbs, .fiber] + small.filter(plan.track.contains))).font(.subheadline.weight(.medium))
                    Text("\(Int(t.fat)) g fat · \(Int(t.sugar)) g sugar · \(Int(t.satFat)) g saturated fat · \(Int(t.sodium)) mg sodium").font(.footnote).foregroundStyle(Palette.soft)
                } }
                if t.calories < a.calories * 0.7, plan.track.contains(.calories) { Text("This is light for your goal. Add a dish from the full menu.").font(.footnote).foregroundStyle(Palette.soft) }
                if !plan.diets.isEmpty { Text("Chosen from Michigan Dining's labels. Ask the staff about certification or cross-contact.").font(.footnote).foregroundStyle(Palette.soft) }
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
        store.update(date) { $0.meals.append(Meal(name: plate.title, calories: Int(t.calories.rounded()), protein: t.protein, carbs: t.carbs, fat: t.fat, fiber: t.fiber, sugar: t.sugar, sodium: t.sodium, slot: meal)) }
        Feedback.play(.tap)
    }

    private var halls: some View {
        Card(title: "Other halls") {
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
                        Text(store.settings.food.text(r.plate.total, only: [.calories, .protein]).replacingOccurrences(of: " · ", with: "\n")).font(.footnote).multilineTextAlignment(.trailing).foregroundStyle(Palette.soft)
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
        Card(title: "Full menu") {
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
    @Environment(Store.self) private var store
    private var plan: FoodPlanSettings { store.settings.food }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10) {
                Button { withAnimation(.snappy) { open.toggle() } } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(food.name).fontWeight(.medium)
                        Text((food.hasFacts ? [plan.text(food.facts), "per \(food.serving)"].filter { !$0.isEmpty }.joined(separator: "\n") : "No nutrition facts published") + (MealPlanner.allowed(food, plan: plan) ? "" : "\nNot on your plan"))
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
                Text((plan.track.isEmpty ? "" : "\(Int(food.sugar)) g sugar · \(Int(food.fat)) g fat · \(Int(food.satFat)) g saturated\n\(Int(food.sodium)) mg sodium\n") + (food.allergens.isEmpty ? "" : "Contains: " + food.allergens.joined(separator: ", ")))
                    .font(.footnote).foregroundStyle(Palette.soft)
            }
        }
    }
    private func step(_ icon: String, _ label: String, _ n: Double) -> some View {
        Button(label, systemImage: icon) { Feedback.play(.rustle); set(n) }
            .labelStyle(.iconOnly).font(.subheadline.bold()).frame(width: 36, height: 36).background(Palette.well, in: .circle).buttonStyle(.plain)
    }
}

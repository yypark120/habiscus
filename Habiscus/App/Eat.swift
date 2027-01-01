import SwiftUI

/// What to eat at each meal, from today's Michigan Dining menus.
struct EatView: View {
    @State private var peek = Peek()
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
    @State private var eating = false
    @State private var comparing = false
    @State private var dating = false
    @Environment(\.dynamicTypeSize) private var type

    private var menu: [HallMeal] { dining.menus[date]?[hall]?.meals ?? [] }
    private var items: [FoodItem] { menu.first { $0.name == meal }?.items ?? [] }
    private var meals: [String] { MealPlanner.meals(menu.map(\.name), plan: store.settings.food) }
    private var isServed: Bool { menu.contains { $0.name == meal } }
    private var isToday: Bool { date == store.today }
    private var eaten: [Meal] { store.log(date).meals }
    private var logged: Bool { eaten.contains { $0.slot == meal } }
    private var aim: MealAim { aim(for: menu) }
    private var first: String { min(store.settings.start, store.today) }
    private var last: String { Day.adding(21, to: store.today) }
    private func aim(for menu: [HallMeal]) -> MealAim {
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return MealPlanner.aim(for: meal, served: menu.map(\.name), eaten: eaten, targets: store.targets, minuteNow: isToday ? c.hour! * 60 + c.minute! : nil, plan: store.settings.food)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                HillHeader(title: "Eat", cast: [.init(kind: .diet, awake: store.log(store.today).isDone(.diet))], peek: peek, clear: 186) {
                    HStack(spacing: 8) {
                        Button("Previous day", systemImage: "chevron.left") { step(-1) }.accessibilityLabel("Previous day").disabled(date <= first)
                        Button("Choose a day", systemImage: "calendar") { Feedback.play(.tap); dating = true }.accessibilityLabel("Choose a day")
                        Button("Next day", systemImage: "chevron.right") { step(1) }.accessibilityLabel("Next day").disabled(date >= last)
                    }
                    .labelStyle(StepArrow()).buttonStyle(.glass).buttonBorderShape(.circle)
                }
                VStack(spacing: 8) {
                    today
                    if store.settings.food.menus {
                    where_
                    if dining.isLoading(date, hall) && menu.isEmpty {
                        ProgressView("Getting the menu").frame(maxWidth: .infinity).padding(40)
                    } else if menu.isEmpty { empty } else {
                        if meals.count > 1 { Segments("Meal", selection: $meal, meals.map { ($0, $0) }) }
                        if isServed { suggestion } else { unserved }
                        more
                    }
                    }
                    HealthNote(!store.settings.food.menus ? "General guidelines, not medical advice." : "General guidelines, not medical advice. Michigan Dining numbers are per-serving estimates.")
                }
                .foregroundStyle(Palette.ink).padding(.horizontal, 14).padding(.bottom, 10)
            }
            #if DEBUG
            .defaultScrollAnchor(Demo.value("-anchor") == "mid" ? .center : Demo.value("-anchor") == "end" ? .bottom : .top)
            #endif
            .ignoresSafeArea(edges: .top).sharpHill(168, peek: peek).background(Palette.page)
            .navigationTitle("Eat").toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $comparing) {
                subpage("Other halls") { halls }.task { if ranking.isEmpty { await compare() } }
            }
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
            // A saved menu shows at once. It's only planned again if the site has a newer one.
            dining.restore(date)
            let saved = menu
            replan(chooseMeal: true)
            await dining.load([hall], date: date)
            guard !Task.isCancelled else { return }
            if menu != saved { replan(chooseMeal: true) }
            #if DEBUG
            if Demo.value("-compare") != nil { try? await Task.sleep(for: .seconds(1)); await compare() }
            if Demo.value("-dating") != nil { dating = true }
            if let m = Demo.value("-meal") { meal = m }
            #endif
            await dining.warm(hall, from: date)
        }
        .onChange(of: meal) { ranking = []; replan() }
        .onChange(of: store.settings.food) { replan() }
        #if DEBUG
        .sheet(isPresented: .constant(Demo.value("-foodplan") != nil)) { NavigationStack { FoodPlanForm() } }
        #endif
        .sheet(isPresented: $adding, onDismiss: { replan() }) { MealSheet(key: date, slot: meal.isEmpty || meal == "Brunch" ? nil : meal) }
        .sheet(isPresented: $dating) { DayPicker(date: $date, range: first...last, today: store.today) }
        .sheet(isPresented: $eating, onDismiss: { replan() }) { MealsPage(key: date) }
        .sheet(isPresented: $checking, onDismiss: { Task { await dining.load([hall], date: date); replan(chooseMeal: true) } }) {
            NavigationStack {
                DiningSite().navigationTitle("Michigan Dining").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { checking = false } } }
            }
        }
    }

    private func replan(chooseMeal: Bool = false) {
        if chooseMeal || !meals.contains(meal) {
            let hour = Calendar.current.component(.hour, from: Date())
            let next = menu.filter { m in store.settings.food.has(m.name) && !eaten.contains { $0.slot == m.name } }.map(\.name)
            // Another day keeps the meal you were looking at.
            let guess = !isToday ? meals.first { $0 == meal } ?? next.first : hour < 11 ? next.first : hour < 15 ? next.first { $0 != "Breakfast" } : next.last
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
        let others = plan.track.filter { $0 != .calories }
        return VStack(alignment: .leading, spacing: 10) {
            if plan.track.contains(.calories) {
                (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 5))) {
                    Text("\(abs(left))").font(.title2.bold()).contentTransition(.numericText(value: Double(left)))
                    Text(left >= 0 ? "cal left of \(t.calories)" : "cal over \(t.calories)").font(.subheadline).foregroundStyle(Palette.soft)
                    if !type.isAccessibilitySize { Spacer(minLength: 0) }
                    if !isToday, !date.isEmpty { Text(date.dayTitle).font(.subheadline.weight(.semibold)) }
                }
                Meter(value: Double(log.caloriesTotal) / Double(t.calories), tint: TaskKind.diet.color)
            } else if !isToday, !date.isEmpty { Text(date.dayTitle).font(.subheadline.weight(.semibold)) }
            if !others.isEmpty {
                LazyVGrid(columns: Array(repeating: .init(.flexible(), spacing: 12, alignment: .top), count: type.isAccessibilitySize ? 1 : min(3, others.count)), spacing: 8) {
                    ForEach(others) { n in
                        let goal = t.amount(n), now = n == .carbs && plan.netCarbs ? max(0, log.total(.carbs) - log.total(.fiber)) : log.total(n)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(n == .carbs && plan.netCarbs ? "Net carbs" : n.label).font(.footnote.weight(.medium)).foregroundStyle(Palette.soft)
                            Text((log.isPartial(n) && [.sugar, .sodium].contains(n) ? "≥ " : "") + Int(now).formatted() + (goal.map { " of \($0.formatted())" } ?? "") + " \(n.unit)").font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.6)
                            if let goal { Meter(value: now / Double(max(goal, 1)), tint: tints[n] ?? Palette.moss).scaleEffect(y: 0.6) }
                        }
                        .accessibilityElement(children: .ignore).accessibilityLabel((n == .carbs && plan.netCarbs ? "Net carbs, " : "\(n.label), ") + store.progress(n, log) + (n.isLimit && goal != nil ? " at most" : ""))
                    }
                }
            }
            (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))) {
                Button("Add food", systemImage: "plus") { Feedback.play(.tap); adding = true }
                if !log.meals.isEmpty { Button("\(log.meals.count) logged") { Feedback.play(.tap); eating = true } }
                if !type.isAccessibilitySize { Spacer(minLength: 0) }
                NavigationLink { FoodPlanForm() } label: { Label("Food plan", systemImage: "slider.horizontal.3").labelStyle(.iconOnly) }.buttonStyle(QuietButton(round: true))
            }
            .buttonStyle(QuietButton())
        }
        .tile()
    }

    private var where_: some View {
        SideBySide(spacing: 8) {
            Label("Dining hall", systemImage: "building.2.fill").font(.subheadline.weight(.medium)).foregroundStyle(Palette.soft)
            Spacer()
            Picker("Dining hall", selection: $hall) { ForEach(DiningHall.allCases) { Text($0.label).tag($0) } }.pickerStyle(.menu).fixedSize()
        }
        .padding(.horizontal, 8).padding(.vertical, -4)
    }
    private var more: some View {
        SideBySide(spacing: 8) {
            Button { Feedback.play(.tap); comparing = true } label: { Label("Other halls", systemImage: "building.2.fill").frame(maxWidth: .infinity, minHeight: 28) }
            if isServed { NavigationLink { subpage("Full menu") { everything } } label: { Label("Full menu", systemImage: "list.bullet").frame(maxWidth: .infinity, minHeight: 28) } }
        }
        .buttonStyle(QuietButton(fill: Palette.card))
    }
    private func subpage(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        ScrollView { content().padding(14) }.foregroundStyle(Palette.ink).background(Palette.page).navigationTitle(title).navigationBarTitleDisplayMode(.inline).pageSounds()
    }
    private func step(_ n: Int) { Feedback.play(n < 0 ? .back : .tap); date = Day.adding(n, to: date) }

    private var empty: some View {
        let problem = dining.problem(date, hall)
        return Card(title: problem == nil ? "No menu posted" : "Couldn't get the menu") {
            switch problem {
            case nil: Note("\(hall.label) may be closed, or the menu isn't up yet.")
            case .offline: Note("The dining site didn't answer. Check your connection and try again.")
            case .needsCheck: Note("The dining site is checking that you're a person. Open it, wait for the page to appear, then tap Done.")
            case .changed: Note("The dining site answered, but its menu couldn't be read. Its page layout may have changed.")
            }
            HStack {
                if problem == .needsCheck || problem == .changed { Button("Open the site") { checking = true } }
                if problem != nil { Button("Try again") { Task { await dining.load([hall], date: date, fresh: true); replan(chooseMeal: true) } } }
            }
            .buttonStyle(QuietButton())
        }
    }

    private var mealTitle: some View {
        HStack(spacing: 6) {
            Text("Your \(meal.lowercased())").crayon(.headline).lineLimit(1).minimumScaleFactor(0.8)
            if logged { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.moss).accessibilityLabel("Done") }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// A meal you eat that this hall doesn't serve, so it's typed in instead.
    private var unserved: some View {
        VStack(alignment: .leading, spacing: 8) {
            SideBySide(spacing: 8) {
                mealTitle
                Button { Feedback.play(.tap); adding = true } label: { AddPill() }.buttonStyle(.plain).accessibilityLabel("Add \(meal.lowercased())")
            }
            Note("Not being served at \(hall.label.replacing("-", with: "\u{2011}")).\nAdd it manually.").font(.subheadline).foregroundStyle(Palette.soft)
        }
        .tile()
    }

    private var suggestion: some View {
        let a = aim, t = plate.total, plan = store.settings.food
        return VStack(alignment: .leading, spacing: 8) {
            // Add stays at the top, since a full plate pushes the end of the card under the tab bar.
            SideBySide(spacing: 8) {
                mealTitle
                HStack(spacing: 8) {
                if options.count > 1 {
                    Button { Feedback.play(.rustle); pick = (pick + 1) % options.count; withAnimation { plate = options[pick] } } label: { Label("Swap", systemImage: "arrow.triangle.2.circlepath").labelStyle(.iconOnly) }
                        .buttonStyle(QuietButton(round: true))
                }
                if !plate.items.isEmpty { Button { log() } label: { AddPill() }.buttonStyle(.plain).accessibilityLabel(logged ? "Add \(meal.lowercased()) again" : "Add \(meal.lowercased())") }
                }
            }
            Segments("\(meal) size", selection: .init(get: { plan.size(meal) }, set: { v in store.updateSettings { $0.food.sizes[meal] = v } }), MealSize.allCases.map { ($0, $0.label) })
            if plate.items.isEmpty { Note("Nothing here fits the plan. Add dishes from the full menu.").font(.subheadline) }
            ForEach(plate.items) { i in
                FoodRow(food: i.food, servings: i.servings) { n in
                    withAnimation(.snappy) {
                        if n <= 0 { plate.items.removeAll { $0.id == i.id } } else if let k = plate.items.firstIndex(where: { $0.id == i.id }) { plate.items[k].servings = n }
                    }
                }
            }
            if !plate.items.isEmpty {
                if !plan.track.isEmpty {
                    Divider()
                    Text(plan.text(t)).font(.subheadline.weight(.semibold)).accessibilityLabel("Total, " + plan.text(t))
                }
                if t.calories < a.calories * 0.85, plan.track.contains(.calories) { Note("Leaves about \(Int((a.calories - t.calories) / 10) * 10) cal for a snack.").font(.footnote).foregroundStyle(Palette.soft) }
                if !plan.diets.isEmpty { Note("Chosen from Michigan Dining's labels. Ask the staff about certification or cross-contact.").font(.footnote).foregroundStyle(Palette.soft) }
            }
        }
        .tile()
    }

    private func log() {
        store.update(date) { $0.meals.append(Meal(plate, slot: meal, at: isToday ? Date() : Day.date(date))) }
        Feedback.play(.tap)
    }

    private var halls: some View {
        Card(title: meal) {
            if ranking.isEmpty {
                if dining.isLoading(date) { ProgressView("Getting the menus").frame(maxWidth: .infinity) } else { Note("No other hall has a plate for this meal.").font(.subheadline).foregroundStyle(Palette.soft) }
            }
            ForEach(ranking, id: \.hall) { r in
                Button { Feedback.play(.tap); hall = r.hall; comparing = false } label: {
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
        Card(title: "\(hall.label), \(meal.lowercased())") {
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
            HStack(spacing: 10) {
                Button { withAnimation(.snappy) { open.toggle() } } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(food.name).font(.subheadline.weight(.medium)).lineLimit(open ? nil : 2)
                        Text(subtitle)
                            .font(.footnote).foregroundStyle(Palette.soft)
                    }
                    .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityHint("Shows all nutrition facts")
                if food.hasFacts {
                    HStack(spacing: 0) {
                        if servings > 0 {
                            step("minus", "Less \(food.name)", servings - 0.5)
                            Text(servings.formatted()).font(.subheadline.weight(.semibold)).monospacedDigit().frame(minWidth: 26).accessibilityLabel("\(servings.formatted()) servings")
                        }
                        step("plus", "More \(food.name)", servings == 0 ? 1 : servings + 0.5)
                    }
                }
            }
            if open && food.hasFacts {
                Text("Per \(food.serving)\n" + (plan.track.isEmpty ? "" : "\(Int(food.carbs)) g carbs · \(Int(food.fiber)) g fiber · \(Int(food.sugar)) g sugar · \(Int(food.fat)) g fat · \(Int(food.satFat)) g saturated\n\(Int(food.sodium)) mg sodium\n") + (food.allergens.isEmpty ? "" : "Contains: " + food.allergens.joined(separator: ", ")))
                    .font(.footnote).foregroundStyle(Palette.soft)
            }
        }
    }
    /// The amount and its numbers, for as many servings as are on the plate.
    private var subtitle: String {
        let n = servings > 0 ? servings : 1
        return ([MealPlanner.allowed(food, plan: plan) ? "" : "Not on your plan"] + (food.hasFacts ? [food.portion(n), plan.text(food.facts * n, only: [.calories, .protein])] : ["No nutrition facts published"])).filter { !$0.isEmpty }.joined(separator: " · ")
    }
    private func step(_ icon: String, _ label: String, _ n: Double) -> some View {
        Button(label, systemImage: icon) { Feedback.play(.rustle); set(n) }
            .labelStyle(RoundStep()).buttonStyle(.plain).accessibilityLabel(label)
    }
}

/// A chevron big enough to hit without looking.
private struct StepArrow: LabelStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.icon.font(.system(size: 20, weight: .bold)).frame(width: 26, height: 32) }
}

/// Plus and minus. The circle is 40 points and the space that takes the tap is 50.
private struct RoundStep: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.icon.font(.body.bold()).frame(width: 40, height: 40).background(Palette.well, in: .circle).frame(width: 50, height: 50).contentShape(.rect)
    }
}

/// A month to pick a day from. Picking one closes it.
private struct DayPicker: View {
    @Binding var date: String
    var range: ClosedRange<String>, today: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                DatePicker("Day", selection: .init(get: { Day.date(date) }, set: { choose(Day.key(for: $0)) }), in: Day.date(range.lowerBound)...Day.date(range.upperBound), displayedComponents: .date)
                    .datePickerStyle(.graphical).padding(.horizontal, 14)
            }
            .background(Palette.page).navigationTitle("Choose a day").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                if date != today { ToolbarItem(placement: .confirmationAction) { Button("Today") { choose(today) } } }
            }
        }
        .fontDesign(.rounded).tint(Palette.moss).pageSounds().presentationDetents([.height(470), .large])
    }
    private func choose(_ d: String) { Feedback.play(d < date ? .back : .tap); date = d; dismiss() }
}

/// The label of a button that logs a suggested plate.
private struct AddPill: View {
    var body: some View {
        Label("Add", systemImage: "plus").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.card).padding(.horizontal, 14).frame(minHeight: 36)
            .background(Palette.moss, in: .capsule).contentShape(.capsule).fixedSize()
    }
}

/// The next meal's suggested plate on Today's Food card, with a button that logs it.
struct NextMeal: View {
    var key: String, slot: String, plate: Plate
    @Environment(\.dynamicTypeSize) private var type
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    var body: some View {
        let plan = store.settings.food
        SideBySide(spacing: 10) {
            Button { Feedback.play(.tap); router.tab = .eat } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Suggested \(slot.lowercased())").font(.footnote.weight(.semibold)).foregroundStyle(Palette.soft)
                    Text(plate.title).font(.subheadline.weight(.medium)).lineLimit(type.isAccessibilitySize ? nil : 2).multilineTextAlignment(.leading)
                    if !plan.track.isEmpty { Text(plan.text(plate.total, only: [.calories, .protein])).font(.footnote).foregroundStyle(Palette.soft) }
                }
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityHint("Opens Eat")
            Button {
                Feedback.play(.tap)
                withAnimation(.snappy) { store.update(key) { $0.meals.append(Meal(plate, slot: slot, at: Date())) } }
            } label: {
                AddPill()
            }
            .buttonStyle(.plain).accessibilityLabel("Add suggested \(slot.lowercased())")
        }
    }
}

/// The plate suggested for one meal, with a button that logs it. Shown at the top of Add food.
struct SuggestedMeal: View {
    var key: String, slot: String
    var plate: Plate?
    var done: () -> Void
    @Environment(Store.self) private var store
    private var plan: FoodPlanSettings { store.settings.food }

    /// Brunch stands in for breakfast or lunch on weekends.
    private static func served(_ slot: String, _ key: String, _ hall: DiningHall) -> HallMeal? {
        let meals = DiningLoader.shared.menus[key]?[hall]?.meals ?? []
        return meals.first { $0.name == slot } ?? (["Breakfast", "Lunch"].contains(slot) ? meals.first { $0.name == "Brunch" } : nil)
    }
    /// The next meal to come today, from the menus loaded so far.
    static func next(key: String, store: Store) -> String? {
        let plan = store.settings.food, c = Calendar.current.dateComponents([.hour, .minute], from: Date())
        guard plan.menus else { return nil }
        return MealPlanner.next(served: (DiningLoader.shared.menus[key]?[plan.hall]?.meals ?? []).map(\.name), eaten: store.log(key).meals, minuteNow: c.hour! * 60 + c.minute!, plan: plan)
    }
    /// The best plate from the menus loaded so far. The sheet calls this, since a section with nothing in it can't start its own work.
    static func best(_ slot: String, key: String, store: Store) -> Plate? {
        let plan = store.settings.food
        guard plan.menus, let served = served(slot, key, plan.hall) else { return nil }
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let aim = MealPlanner.aim(for: served.name, served: (DiningLoader.shared.menus[key]?[plan.hall]?.meals ?? []).map(\.name), eaten: store.log(key).meals, targets: store.targets,
                                  minuteNow: key == store.today ? c.hour! * 60 + c.minute! : nil, plan: plan)
        return MealPlanner.plates(served.items, aim: aim, plan: plan, limit: 1).first
    }

    var body: some View {
        if let plate {
            let name = Self.served(slot, key, plan.hall)?.name ?? slot
            Section("Suggested \(name.lowercased()) at \(plan.hall.label)") {
                VStack(alignment: .leading, spacing: 2) {
                    Note(plate.title)
                    if !plan.track.isEmpty { Text(plan.text(plate.total, only: [.calories, .protein])).font(.subheadline).foregroundStyle(Palette.soft) }
                }
                Button("Add suggested \(name.lowercased())", systemImage: "plus") {
                    Feedback.play(.tap)
                    store.update(key) { $0.meals.append(Meal(plate, slot: name, at: key == store.today ? Date() : Day.date(key))) }
                    done()
                }
                .fontWeight(.semibold)
            }
        } else if plan.menus, slot != "Snack", DiningLoader.shared.isLoading(key, plan.hall) {
            Section { HStack { Text("Getting the menu").foregroundStyle(Palette.soft); Spacer(); ProgressView() } }
        }
    }
}

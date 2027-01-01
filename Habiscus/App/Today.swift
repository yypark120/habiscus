import SwiftUI

struct TodayView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var arranging = false
    @State private var peek = Peek()

    var body: some View {
        let log = store.log(key), c = store.challenge
        ScrollViewReader { scroll in
            ScrollView {
                VStack(spacing: 0) {
                    HabiscusScene(log: log, peek: peek)
                    .frame(height: 244)
                    .overlay(alignment: .topLeading) { header(c, log: log).padding(.top, 62).padding(.horizontal, 20) }
                    VStack(spacing: 8) {
                        if c.phase == .active, let m = c.lastReset, c.start == store.today { RestartCard(missed: m) }
                        TodayBoard(key: key)
                    }
                    .padding(.horizontal, 14)
                }
                .padding(.bottom, 10)
            }
            .ignoresSafeArea(edges: .top).sharpHill(244)
            .onScrollGeometryChange(for: Double.self) { max(0, -$0.contentOffset.y - $0.contentInsets.top).rounded() } action: { _, d in peek.pulled(d) }
            .onChange(of: router.toHabits, initial: true) { _, n in if n > 0 { withAnimation { scroll.scrollTo("habits", anchor: .center) } } }
            #if DEBUG
            .defaultScrollAnchor(Demo.value("-anchor") == "mid" ? .center : .top)
            #endif
        }
        .background(Palette.page)
        .sheet(isPresented: $arranging) {
            NavigationStack { TodayCardsForm().toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { arranging = false } } } }.fontDesign(.rounded).tint(Palette.moss)
        }
        .overlay { Celebration(trigger: store.blooms).ignoresSafeArea() }
    }

    private func header(_ c: Challenge, log: DayLog) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Group {
                    switch c.phase {
                    case .upcoming(let n): Text(n == 1 ? "Starts tomorrow" : "Starts in \(n) days")
                    case .active: Text("Day \(c.dayNumber)").contentTransition(.numericText())
                    case .finished: Text("75 days, done")
                    }
                }
                .crayon(.largeTitle).lineLimit(1).minimumScaleFactor(0.5).accessibilityAddTraits(.isHeader)
                Note(c.phase == .active ? "\(log.doneCount) of \(log.neededCount) done today" : c.phase == .finished ? "Keep logging as long as you like." : "Anything you log today is practice.")
                    .font(.subheadline.weight(.medium)).lineLimit(2).minimumScaleFactor(0.7).dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
            .foregroundStyle(Palette.sky).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                Button(log.snapshot == nil ? "Save today's snapshot" : "View today's snapshot", systemImage: log.snapshot == nil ? "text.book.closed.fill" : "checkmark") { Feedback.play(.tap); router.sheet = .snapshot(key) }
                Button("Edit Today", systemImage: "slider.horizontal.3") { Feedback.play(.tap); arranging = true }
            }
            .labelStyle(.iconOnly).imageScale(.medium).font(.body).buttonStyle(.glass).buttonBorderShape(.circle).dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
    }
    private var key: String { store.today }
}

/// Shown the day after a miss under the strict rule.
struct RestartCard: View {
    var missed: String
    @State private var fixing = false
    var body: some View {
        Card(title: "Back to day 1") {
            Note("\(missed.dayTitle) wasn't finished. If it was, log what's missing to get your count back.")
                .font(.subheadline).foregroundStyle(Palette.soft)
            Button("Fix \(missed.dayTitle)") { Feedback.play(.tap); fixing = true }.buttonStyle(.glass)
        }
        .sheet(isPresented: $fixing) { NavigationStack { DayDetail(key: missed, editing: true) }.fontDesign(.rounded).tint(Palette.moss) }
    }
}

/// Everything you can log for a day, used when fixing an earlier one.
struct DayCards: View {
    @Environment(\.dynamicTypeSize) private var type
    var key: String
    @Environment(Store.self) private var store
    /// Earlier days present their own sheets.
    var present: (Router.Sheet) -> Void

    private func show(_ s: Router.Sheet) { Feedback.play(.tap); present(s) }

    var body: some View {
        let log = store.log(key)
        ForEach(store.settings.shownCards) { c in
            switch c {
            case .water: water(log)
            case .workouts: workouts(log)
            case .food: food(log)
            case .tools: tools(log)
            case .habits: HabitsCard(key: key)
            case .mood: mood(log)
            }
        }
    }

    private func water(_ log: DayLog) -> some View {
        let unit = store.settings.waterUnit, bottle = store.settings.bottleOz
        return Card(title: "Water", kind: .water, done: log.isDone(.water)) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(unit.number(log.waterTotal, bottle: bottle)).font(.title.bold()).contentTransition(.numericText(value: Double(log.waterTotal)))
                Text("of \(unit.text(log.goals.waterOz, bottle: bottle))").foregroundStyle(Palette.soft)
                Spacer()
                if !log.water.isEmpty {
                    Button {
                        Feedback.play(.back)
                        withAnimation { store.update(key) { _ = $0.water.popLast() } }
                    } label: {
                        Label("Undo", systemImage: "arrow.uturn.backward").labelStyle(.iconOnly).frame(width: 44, height: 44).contentShape(.rect)
                    }
                    .buttonStyle(.plain).foregroundStyle(Palette.soft).padding(.vertical, -8)
                }
            }
            Meter(value: Double(log.waterTotal) / Double(max(log.goals.waterOz, 1)), tint: Palette.water)
            GlassEffectContainer(spacing: 10) {
                // Side by side, or stacked when the text is very large.
                (type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))) {
                    ForEach(store.settings.sips, id: \.self) { oz in
                        Button {
                            Feedback.play(.drop)
                            withAnimation { store.update(key) { $0.water.append(.init(oz: oz)) } }
                        } label: {
                            VStack(spacing: 1) {
                                Text("+" + unit.sip(oz, bottle: bottle)).fontWeight(.semibold)
                                Text(unit == .oz ? WaterUnit.metric.text(oz, bottle: bottle) : "\(oz) oz").font(.caption).foregroundStyle(Palette.soft)
                            }
                            .lineLimit(2).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.vertical, 2)
                        }
                        .buttonStyle(.glass).accessibilityLabel("Add \(oz) ounces")
                    }
                }
            }
        }
    }

    private func workouts(_ log: DayLog) -> some View {
        Card(title: "Workouts", done: log.isDone(.main) && log.isDone(.outdoor)) {
            ForEach([TaskKind.outdoor, .main]) { t in
                let path = Store.path(t)
                Stepper(value: .init(get: { log[keyPath: path].minutes ?? 0 }, set: { v in
                    store.update(key) { $0[keyPath: path].minutes = v == 0 ? nil : v }
                }), in: 0...240, step: 5) {
                    Text("\(t == .main ? "Main" : "Outdoor"): \(log[keyPath: path].minutes ?? 0) min")
                }
            }
        }
    }

    private func food(_ log: DayLog) -> some View {
        Card(title: "Food", kind: .diet, done: log.isDone(.diet)) {
            let plan = store.settings.food
            if !log.meals.isEmpty {
                if !plan.track.isEmpty {
                    Text(plan.track.map { store.progress($0, log) + ($0 == .calories ? "" : " " + ($0 == .carbs && plan.netCarbs ? "net carbs" : $0.rawValue)) }.map { $0.replacing(" ", with: "\u{a0}") }.joined(separator: " · ")).font(.subheadline).foregroundStyle(Palette.soft)
                }
                MealRows(key: key)
            }
            ForEach(plan.rules, id: \.self) { Label($0, systemImage: "leaf").font(.subheadline).foregroundStyle(Palette.soft) }
            SideBySide {
                Button("Add food", systemImage: "plus") { show(.meal(key)) }.buttonStyle(.glass)
                Spacer()
                Toggle("On plan", isOn: .init(get: { log.dietKept == true }, set: { v in
                    store.update(key) { $0.dietKept = v ? true : nil }
                }))
                .toggleStyle(.button).buttonStyle(.glass).tint(Palette.moss)
            }
        }
    }

    /// The two photos share a card, at the place of whichever comes first.
    @ViewBuilder private func tools(_ log: DayLog) -> some View {
        let shown = store.settings.shownTools, slots = shown.filter { $0 == .photo || $0 == .outfit }
        ForEach(shown.filter { !slots.contains($0) || $0 == slots.first }) { t in
            switch t {
            case .photo, .outfit: photos(log, slots)
            case .reading: reading(log)
            case .weight: weight(log)
            }
        }
    }

    private func photos(_ log: DayLog, _ slots: [QuickTool]) -> some View {
        Card(title: "Photos", kind: .photo, done: log.isDone(.photo)) {
            HStack(spacing: 12) {
                ForEach(slots) { $0 == .photo ? photo("Progress", log.progressPhoto, .progress) : photo("Outfit", log.outfitPhoto, .outfit) }
            }
        }
    }

    private func photo(_ label: String, _ name: String?, _ slot: Store.PhotoSlot) -> some View {
        Button { show(.photo(slot, key)) } label: {
            VStack(alignment: .leading, spacing: 6) {
                Group {
                    if name != nil { Color.clear.overlay { StoredPhoto(name: name) } } else {
                        Palette.well.overlay { Image(systemName: slot == .progress ? "figure.stand" : "tshirt.fill").font(.title).foregroundStyle(Palette.soft) }
                    }
                }
                .frame(height: 150).clipShape(.rect(cornerRadius: 18))
                Text(label).font(.subheadline.weight(.medium))
            }
        }
        .buttonStyle(.plain).accessibilityLabel("\(label) photo, \(name == nil ? "not taken" : "taken, tap to replace")")
    }

    private func reading(_ log: DayLog) -> some View {
        Card(title: "Reading", kind: .reading, done: log.isDone(.reading)) {
            SideBySide {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(log.readTotal) of \(log.goals.readGoal) \(log.goals.readUnit)").font(.title3.weight(.semibold))
                    if let b = store.books.first(where: { b in b.id == log.reading.last?.bookID }) ?? store.books.first(where: { $0.finishedOn == nil }) {
                        Text(b.title).font(.subheadline).foregroundStyle(Palette.soft).lineLimit(1)
                    }
                }
                Spacer()
                Button(log.goals.readBy == .pages ? "Log pages" : log.goals.readBy == .chapters ? "Log chapters" : "Log reading") { show(.reading(key)) }.buttonStyle(.glass)
            }
        }
    }

    private func mood(_ log: DayLog) -> some View {
        Card(title: "Mood", done: log.mood != nil) {
            HStack(spacing: 10) {
                ForEach(Mood.allCases) { m in
                    let on = log.mood == m
                    Button {
                        Feedback.play(.tap)
                        withAnimation(.snappy) { store.update(key) { $0.mood = on ? nil : m } }
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: m.symbol).font(.title2).symbolRenderingMode(.hierarchical).frame(height: 28)
                            Text(store.settings.name(m)).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .foregroundStyle(on ? Palette.card : m.color)
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(on ? m.color : Palette.well, in: .rect(cornerRadius: 18))
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }

    private func weight(_ log: DayLog) -> some View {
        Card(title: "Weight", done: log.weight != nil) {
            SideBySide {
                if let w = log.weight { Text(store.settings.bodyUnit.text(w)).font(.title3.weight(.semibold)) }
                Spacer()
                Button(log.weight == nil ? "Weigh in" : "Change") { show(.weight(key)) }.buttonStyle(.glass)
            }
        }
    }
}

/// What was eaten, each one open to editing or deleting.
struct MealRows: View {
    var key: String
    @Environment(Store.self) private var store
    @State private var editing: Meal?
    var body: some View {
        ForEach(store.log(key).meals) { m in
            Button { Feedback.play(.tap); editing = m } label: {
                HStack(spacing: 12) {
                    if m.photo != nil { StoredPhoto(name: m.photo, maxPixels: 200).frame(width: 44, height: 44).clipShape(.rect(cornerRadius: 12)) }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(m.place.map { "\(m.name), \($0)" } ?? m.name).lineLimit(2).multilineTextAlignment(.leading)
                        Text(m.at.formatted(date: .omitted, time: .shortened)).font(.footnote).foregroundStyle(Palette.soft)
                    }
                    Spacer()
                    if let c = m.calories, store.settings.food.track.contains(.calories) { Text((m.rough == true ? "~" : "") + "\(c) cal").font(.subheadline).foregroundStyle(Palette.soft) }
                }
                .foregroundStyle(Palette.ink).frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button("Edit", systemImage: "pencil") { editing = m }
                Button("Delete", systemImage: "trash", role: .destructive) { delete(m) }
            }
            .swipeActions { Button("Delete", systemImage: "trash", role: .destructive) { delete(m) }.tint(Color(0xB3261E, 0xB3261E)) }
        }
        .sheet(item: $editing) { MealSheet(key: key, editing: $0) }
    }
    private func delete(_ m: Meal) {
        store.update(key) { $0.meals.removeAll { $0.id == m.id } }
        if let p = m.photo { store.deletePhoto(p) }
    }
}

/// The day's food as a page of its own.
struct MealsPage: View {
    var key: String
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var adding = false
    var body: some View {
        NavigationStack {
            List {
                Section {
                    if store.log(key).meals.isEmpty { Text("Nothing logged yet").foregroundStyle(Palette.soft) }
                    MealRows(key: key)
                    Button("Add food", systemImage: "plus") { Feedback.play(.tap); adding = true }
                }
            }
            .formPage().navigationTitle(key == store.today ? "Eaten today" : "Eaten \(key.dayTitle)").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(isPresented: $adding) { MealSheet(key: key) }
        }
        .fontDesign(.rounded).tint(Palette.moss)
    }
}

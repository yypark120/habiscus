import SwiftUI

struct TodayView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var arranging = false

    var body: some View {
        let key = store.today, log = store.log(key), c = store.challenge
        ScrollViewReader { scroll in
            ScrollView {
                VStack(spacing: 14) {
                    HabiscusScene(log: log) { t in
                        if t == .water { withAnimation { scroll.scrollTo("water", anchor: .center) } } else { router.open(t, key: key) }
                    }
                    .frame(height: 400)
                    .overlay(alignment: .topLeading) { header(c, log: log).padding(.top, 66).padding(.horizontal, 22) }
                    .padding(.bottom, -14)
                    VStack(spacing: 22) {
                        if c.phase == .active, let m = c.lastReset, c.start == store.today { RestartCard(missed: m) }
                        DayCards(key: key)
                        Button { Feedback.play(.tap); router.sheet = .snapshot(key) } label: {
                            Label(log.snapshot == nil ? "Save today's snapshot" : "View today's snapshot", systemImage: "camera.macro")
                                .frame(maxWidth: .infinity).padding(.vertical, 6)
                        }
                        .buttonStyle(MainButton()).controlSize(.large).padding(.top, 4)
                        Button("Change this page", systemImage: "slider.horizontal.3") { Feedback.play(.tap); arranging = true }.buttonStyle(.glass)
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.bottom, 24)
            }
            .ignoresSafeArea(edges: .top)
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
        VStack(alignment: .leading, spacing: 2) {
            switch c.phase {
            case .upcoming(let n):
                Text(n == 1 ? "Starts tomorrow" : "Starts in \(n) days").font(.largeTitle.bold())
                Text("Anything you log today is practice.").font(.subheadline)
            case .active:
                Text("Day \(c.dayNumber)").font(.largeTitle.bold()).contentTransition(.numericText())
                Text("\(log.doneCount) of \(log.neededCount) done today").font(.subheadline)
            case .finished:
                Text("75 days, done").font(.largeTitle.bold())
                Text("You can keep logging for as long as you like.").font(.subheadline)
            }
        }
        .foregroundStyle(Palette.sky)
        .accessibilityElement(children: .combine)
    }
}

/// Shown the day after a miss under the strict rule.
struct RestartCard: View {
    var missed: String
    @State private var fixing = false
    var body: some View {
        Card(title: "Back to day 1") {
            Text("\(missed.dayTitle) wasn't finished, so the count starts again. Earlier days stay in your timeline. If you did finish and forgot to log something, add it and your count comes back.")
                .font(.subheadline).foregroundStyle(Palette.soft)
            Button("Fix \(missed.dayTitle)") { Feedback.play(.tap); fixing = true }.buttonStyle(.glass)
        }
        .sheet(isPresented: $fixing) { NavigationStack { DayDetail(key: missed, editing: true) }.fontDesign(.rounded).tint(Palette.moss) }
    }
}

/// Everything you can log for a day. Used by Today and when fixing an earlier day.
struct DayCards: View {
    @State private var editing: Meal?
    @Environment(\.dynamicTypeSize) private var type
    var key: String
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    /// Earlier days present their own sheets, so they pass a handler.
    var present: ((Router.Sheet) -> Void)?

    private func show(_ s: Router.Sheet) { Feedback.play(.tap); if let present { present(s) } else { router.sheet = s } }

    var body: some View {
        let log = store.log(key)
        let isToday = key == store.today
        ForEach(store.settings.shownCards) { c in
            switch c {
            case .water: water(log).id("water")
            case .workouts: if isToday { workouts(log) } else { pastWorkouts(log) }
            case .food: food(log)
            case .photos: photos(log)
            case .reading: reading(log)
            case .habits: HabitsCard(key: key) { show(.habits) }.id("habits")
            case .mood: mood(log)
            case .weight: weight(log)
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
                        Feedback.play(.tap)
                        withAnimation { store.update(key) { _ = $0.water.popLast() } }
                    } label: {
                        Label("Undo", systemImage: "arrow.uturn.backward").labelStyle(.iconOnly).frame(width: 44, height: 44).contentShape(.rect)
                    }
                    .buttonStyle(.plain).foregroundStyle(Palette.soft).padding(.vertical, -8)
                }
            }
            Meter(value: Double(log.waterTotal) / Double(max(log.goals.waterOz, 1)), tint: Palette.water)
            Text(unit.others(log.waterTotal, bottle: bottle)).font(.subheadline).foregroundStyle(Palette.soft)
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
                let s = log[keyPath: Store.path(t)]
                Button { Feedback.play(.tap); router.open(t, key: key) } label: {
                    HStack {
                        Critter(kind: t, awake: log.isDone(t), lively: true).frame(width: 84, height: 84).padding(.horizontal, -12).padding(.vertical, -10)
                        VStack(alignment: .leading) {
                            Text((s.plan ?? store.makePlan(t, key: key, variant: s.variant)).title)
                            Text(s.minutes.map { "\($0) min done" } ?? (s.runningSince != nil ? "In progress" : t == .main ? "Main" : "Outdoors"))
                                .font(.subheadline).foregroundStyle(Palette.soft)
                        }
                        Spacer()
                        if log.isDone(t) { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.moss).accessibilityLabel("Done") }
                        Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(Palette.soft)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func pastWorkouts(_ log: DayLog) -> some View {
        Card(title: "Workouts", done: log.isDone(.main) && log.isDone(.outdoor)) {
            ForEach([TaskKind.outdoor, .main]) { t in
                let path = Store.path(t)
                Stepper(value: .init(get: { log[keyPath: path].minutes ?? 0 }, set: { v in
                    store.update(key) { $0[keyPath: path].minutes = v == 0 ? nil : v }
                }), in: 0...240, step: 5) {
                    Text("\(t == .main ? "Main" : "Outdoors"): \(log[keyPath: path].minutes ?? 0) min")
                }
            }
        }
    }

    private func food(_ log: DayLog) -> some View {
        Card(title: "Food", kind: .diet, done: log.isDone(.diet)) {
            let plan = store.settings.food
            if !log.meals.isEmpty {
                if !plan.track.isEmpty {
                    Text(plan.track.map { store.progress($0, log) + ($0 == .calories ? "" : " " + ($0 == .carbs && plan.netCarbs ? "net carbs" : $0.rawValue)) }.joined(separator: " · ")).font(.subheadline).foregroundStyle(Palette.soft)
                }
                ForEach(log.meals) { m in
                    Button { Feedback.play(.tap); editing = m } label: {
                        HStack(spacing: 12) {
                            if m.photo != nil { StoredPhoto(name: m.photo, maxPixels: 200).frame(width: 44, height: 44).clipShape(.rect(cornerRadius: 12)) }
                            VStack(alignment: .leading, spacing: 1) {
                                Text(m.place.map { "\(m.name), \($0)" } ?? m.name).lineLimit(2).multilineTextAlignment(.leading)
                                Text(m.at.formatted(date: .omitted, time: .shortened)).font(.footnote).foregroundStyle(Palette.soft)
                            }
                            Spacer()
                            if let c = m.calories, plan.track.contains(.calories) { Text((m.rough == true ? "~" : "") + "\(c) cal").font(.subheadline).foregroundStyle(Palette.soft) }
                        }
                        .frame(minHeight: 44).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Edit", systemImage: "pencil") { editing = m }
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            store.update(key) { $0.meals.removeAll { $0.id == m.id } }
                            if let p = m.photo { store.deletePhoto(p) }
                        }
                    }
                }
                .sheet(item: $editing) { MealSheet(key: key, editing: $0) }
            }
            ForEach(plan.rules, id: \.self) { Label($0, systemImage: "leaf").font(.subheadline).foregroundStyle(Palette.soft) }
            SideBySide {
                Button("Add food", systemImage: "plus") { show(.meal(key)) }.buttonStyle(.glass)
                Spacer()
                Toggle("Stuck to my plan", isOn: .init(get: { log.dietKept == true }, set: { v in
                    store.update(key) { $0.dietKept = v ? true : nil }
                }))
                .toggleStyle(.button).buttonStyle(.glass).tint(Palette.moss)
            }
        }
    }

    private func photos(_ log: DayLog) -> some View {
        Card(title: "Photos", kind: .photo, done: log.isDone(.photo)) {
            HStack(spacing: 12) {
                photo("Progress", log.progressPhoto, .progress)
                if store.settings.outfitPhotos { photo("Outfit", log.outfitPhoto, .outfit) }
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
                Button(log.goals.readMinutes == nil ? "Log pages" : "Log reading") { show(.reading(key)) }.buttonStyle(.glass)
            }
            if key == store.today && !store.books.contains(where: { $0.finishedOn == nil }) {
                Button("Find a book", systemImage: "books.vertical") { Feedback.play(.tap); router.openBooks() }.buttonStyle(.glass)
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
                Text(log.weight.map(store.settings.bodyUnit.text) ?? "Not logged").font(.title3.weight(.semibold))
                    .foregroundStyle(log.weight == nil ? Palette.soft : Palette.ink)
                Spacer()
                Button(log.weight == nil ? "Weigh in" : "Change") { show(.weight(key)) }.buttonStyle(.glass)
            }
        }
    }
}

import SwiftUI

/// Today's cards, small enough to see and log the whole day on one screen.
struct TodayBoard: View {
    var key: String
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var type
    @State private var meals = false
    @State private var next: (slot: String, plate: Plate)?
    private struct Planned: Equatable { var key: String, food: FoodPlanSettings, eaten: [Meal], menu: [HallMeal]?, hour: Int }

    private var big: Bool { type.isAccessibilitySize }

    var body: some View {
        let log = store.log(key)
        ForEach(store.settings.shownCards) { c in
            switch c {
            case .water: water(log).id("water")
            case .workouts: SideBySide(spacing: 8) { workout(.outdoor, log); workout(.main, log) }.tile()
            case .food: food(log)
            case .habits: habits(log).id("habits")
            case .mood: mood(log)
            case .tools: HStack(spacing: 0) { ForEach(store.settings.shownTools) { tool($0, log) } }.tile()
            }
        }
        .foregroundStyle(Palette.ink)
        .sheet(isPresented: $meals) { MealsPage(key: key) }
    }

    private func heading(_ title: String, done: Bool) -> some View {
        HStack(spacing: 6) {
            Text(title).crayon(.headline).lineLimit(1).fixedSize()
            if done { Image(systemName: "checkmark.circle.fill").font(.subheadline).foregroundStyle(Palette.moss).accessibilityLabel("Done") }
        }
        .accessibilityElement(children: .combine)
    }

    private func water(_ log: DayLog) -> some View {
        let unit = store.settings.waterUnit, bottle = store.settings.bottleOz
        let amount = Text("\(unit.number(log.waterTotal, bottle: bottle)) of \(unit.text(log.goals.waterOz, bottle: bottle))").font(.subheadline).foregroundStyle(Palette.soft).contentTransition(.numericText(value: Double(log.waterTotal)))
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                heading("Water", done: log.isDone(.water))
                Spacer(minLength: 0)
                if !big { amount }
                if !log.water.isEmpty {
                    Button("Undo", systemImage: "arrow.uturn.backward") { Feedback.play(.back); withAnimation { store.update(key) { _ = $0.water.popLast() } } }
                        .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(Palette.soft).frame(width: 44, height: 44).dynamicTypeSize(...DynamicTypeSize.xxLarge).contentShape(.rect).padding(.vertical, -12).padding(.trailing, -12)
                }
            }
            if big { amount }
            Meter(value: Double(log.waterTotal) / Double(max(log.goals.waterOz, 1)), tint: Palette.water)
            SideBySide(spacing: 8) {
                ForEach(store.settings.sips, id: \.self) { oz in
                    Button { Feedback.play(.drop); withAnimation { store.update(key) { $0.water.append(.init(oz: oz)) } } } label: {
                        Text("+" + unit.sip(oz, bottle: bottle)).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(QuietButton(tint: Palette.water, fill: Palette.water.opacity(0.1))).accessibilityLabel("Add \(oz) ounces")
                }
            }
        }
        .tile()
    }

    private func workout(_ t: TaskKind, _ log: DayLog) -> some View {
        let s = log[keyPath: Store.path(t)], plan = s.plan ?? store.makePlan(t, key: key, variant: s.variant)
        return Button { router.open(t, key: key) } label: {
            let done = log.isDone(t)
            HStack(spacing: 10) {
                symbol(t == .main ? "dumbbell.fill" : outdoorIcon, t.color, size: 34).progressRing(done ? 1 : 0, done: done, tint: t.color)
                VStack(alignment: .leading, spacing: 0) {
                    Text(t == .main ? "Main" : "Outdoor").font(.subheadline.weight(.semibold))
                    Text(s.minutes.map { "\($0) min" } ?? (s.runningSince != nil ? "In progress" : plan.title)).font(.subheadline).foregroundStyle(Palette.soft).lineLimit(big ? 2 : 1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
            .accessibilityElement(children: .combine).accessibilityValue(done ? "Done" : "")
        }
        .buttonStyle(.plain).accessibilityHint("Opens Move")
    }

    private func symbol(_ name: String, _ tint: Color, size: Double) -> some View {
        Image(systemName: name).font(.system(size: size * 0.47, weight: .medium)).foregroundStyle(tint).frame(width: size, height: size).background(tint.opacity(0.14), in: .circle)
    }

    private var outdoorIcon: String {
        switch store.settings.outdoorKind { case .walk: "figure.walk"; case .ride: "figure.outdoor.cycle"; default: "figure.run" }
    }

    private func food(_ log: DayLog) -> some View {
        let plan = store.settings.food, menu = plan.menus ? DiningLoader.shared.menus[key]?[plan.hall]?.meals : nil
        return VStack(alignment: .leading, spacing: 4) {
            SideBySide(spacing: 10) {
                Button { Feedback.play(.tap); meals = true } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        heading("Food", done: log.isDone(.diet))
                        Text(plan.track.contains(.calories) && !log.meals.isEmpty ? store.progress(.calories, log) : log.meals.isEmpty ? "Nothing logged yet" : "\(log.meals.count) logged").font(.subheadline).foregroundStyle(Palette.soft).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityHint("Shows what you logged")
                HStack(spacing: 8) {
                    Button("Add food", systemImage: "plus") { Feedback.play(.tap); router.sheet = .meal(key) }.labelStyle(.iconOnly).buttonStyle(QuietButton(round: true))
                    let on = log.dietKept == true
                    Button { Feedback.play(.tap); withAnimation(.snappy) { store.update(key) { $0.dietKept = on ? nil : true } } } label: {
                        HStack(spacing: 4) {
                            if on { Image(systemName: "checkmark").font(.footnote.weight(.bold)) }
                            Text("On plan")
                        }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(on ? Palette.card : Palette.moss).padding(.horizontal, 14).frame(minHeight: 36)
                        .background(on ? Palette.moss : Palette.well, in: .capsule).contentShape(.capsule)
                    }
                    .buttonStyle(.plain).accessibilityLabel("On plan").accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            if !plan.rules.isEmpty { Text(plan.rules.joined(separator: " · ")).font(.footnote).foregroundStyle(Palette.soft).lineLimit(2) }
            if let next {
                Divider().padding(.vertical, 4)
                NextMeal(key: key, slot: next.slot, plate: next.plate)
            } else if let menu, menu.isEmpty, !DiningLoader.shared.isLoading(key, plan.hall) {
                Text("\(plan.hall.label) has no menu posted today").font(.footnote).foregroundStyle(Palette.soft)
            }
        }
        .tile()
        .task(id: Planned(key: key, food: plan, eaten: log.meals, menu: menu, hour: Calendar.current.component(.hour, from: Date()))) {
            DiningLoader.shared.restore(key)
            let slot = SuggestedMeal.next(key: key, store: store)
            let plate = slot.flatMap { SuggestedMeal.best($0, key: key, store: store) }
            withAnimation(.snappy) { next = slot.flatMap { s in plate.map { (s, $0) } } }
        }
    }

    @ViewBuilder private func tool(_ t: QuickTool, _ log: DayLog) -> some View {
        switch t {
        case .photo:
            tile("Photo", "camera.fill", log.progressPhoto == nil ? "Take it" : "Taken", done: log.progressPhoto != nil, photo: log.progressPhoto, tint: TaskKind.photo.color) { router.sheet = .photo(.progress, key) }
        case .outfit:
            tile("Outfit", "tshirt.fill", log.outfitPhoto == nil ? "Take it" : "Taken", done: log.outfitPhoto != nil, photo: log.outfitPhoto, tint: TaskKind.photo.color) { router.sheet = .photo(.outfit, key) }
        case .reading:
            tile("Reading", "book.fill", "\(log.readTotal) of \(log.goals.readGoal) \(log.goals.readBy == .minutes ? "min" : log.goals.readUnit)", done: log.isDone(.reading), share: Double(log.readTotal) / Double(max(log.goals.readGoal, 1)), tint: TaskKind.reading.color) { router.sheet = .reading(key) }
        case .weight:
            tile("Weight", "scalemass.fill", log.weight.map(store.settings.bodyUnit.text) ?? "Weigh in", done: log.weight != nil, tint: Palette.sun) { router.sheet = .weight(key) }
        }
    }

    /// Just the picture. VoiceOver still reads the name and the amount.
    private func tile(_ title: String, _ icon: String, _ value: String, done: Bool, photo: String? = nil, share: Double = 0, tint: Color, action: @escaping () -> Void) -> some View {
        Button { Feedback.play(.tap); action() } label: {
            Group {
                if let photo { StoredPhoto(name: photo, maxPixels: 200).frame(width: 42, height: 42).clipShape(.circle) }
                else { symbol(icon, tint, size: 42) }
            }
            .progressRing(done ? 1 : min(share, 1), done: done, tint: tint)
            .frame(maxWidth: .infinity, minHeight: 46).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel("\(title), \(value)").accessibilityAddTraits(.isButton)
    }

    private func add() { Feedback.play(.tap); router.sheet = .newHabit }

    private func habits(_ log: DayLog) -> some View {
        let due = log.dueHabits
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 2) {
                heading("Habits", done: !due.isEmpty && due.allSatisfy { log.isDone($0) })
                Spacer()
                if log.goals.habits.isEmpty {
                    Button("New habit") { add() }.foregroundStyle(Palette.moss).font(.subheadline.weight(.semibold)).frame(minHeight: 44).padding(.horizontal, 8).contentShape(.rect)
                } else {
                    Menu {
                        Button("New habit", systemImage: "plus") { add() }
                        Button("Edit habits", systemImage: "pencil") { Feedback.play(.tap); router.sheet = .habits }
                    } label: { Image(systemName: "ellipsis").fontWeight(.semibold).foregroundStyle(Palette.soft).frame(width: 44, height: 44).contentShape(.rect) }
                    .accessibilityLabel("Habit options")
                }
            }
            .buttonStyle(.plain).padding(.vertical, -10).padding(.trailing, -10)
            if due.isEmpty, !log.goals.habits.isEmpty { Text("Nothing due today").font(.subheadline).foregroundStyle(Palette.soft) }
            if !due.isEmpty {
                LazyVGrid(columns: Array(repeating: .init(.flexible(), spacing: 12), count: big ? 1 : 2), spacing: 4) { ForEach(due) { HabitChip(habit: $0, key: key) } }
            }
        }
        .tile()
    }

    private func mood(_ log: DayLog) -> some View {
        HStack(spacing: 4) {
            heading("Mood", done: false)
            Spacer(minLength: 0)
            ForEach(Mood.allCases) { m in
                let on = log.mood == m
                Button { Feedback.play(.tap); withAnimation(.snappy) { store.update(key) { $0.mood = on ? nil : m } } } label: {
                    Image(systemName: m.symbol).font(.system(size: 20)).symbolRenderingMode(.hierarchical).foregroundStyle(on ? Palette.card : m.color)
                        .frame(width: 38, height: 38).background(on ? m.color : .clear, in: .circle).frame(width: 46, height: 44).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityLabel(store.settings.name(m)).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.trailing, -6)
        .tile()
    }
}

extension View {
    /// A small card.
    func tile() -> some View {
        padding(.horizontal, 14).padding(.vertical, 10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(Palette.card, in: .rect(cornerRadius: 22)).contentShape(.rect(cornerRadius: 22))
    }
}

import SwiftUI

/// Today's cards, small enough to see and log the whole day on one screen.
struct TodayBoard: View {
    var key: String
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var type
    @State private var meals = false

    private var big: Bool { type.isAccessibilitySize }
    private static func isSmall(_ c: TodayCard) -> Bool { [.photos, .reading, .weight].contains(c) }

    var body: some View {
        let log = store.log(key), cards = store.settings.shownCards, small = cards.filter(Self.isSmall)
        ForEach(cards.filter { !Self.isSmall($0) || $0 == small.first }) { c in
            switch c {
            case .water: water(log).id("water")
            case .workouts: SideBySide(spacing: 8) { workout(.outdoor, log); workout(.main, log) }
            case .food: food(log)
            case .habits: habits(log).id("habits")
            case .mood: mood(log)
            case .photos, .reading, .weight: SideBySide(spacing: 8) { ForEach(small) { tiles($0, log) } }
            }
        }
        .foregroundStyle(Palette.ink)
        .sheet(isPresented: $meals) { MealsPage(key: key) }
    }

    private func heading(_ title: String, done: Bool) -> some View {
        HStack(spacing: 6) {
            Text(title).crayon(.headline)
            if done { Image(systemName: "checkmark.circle.fill").font(.subheadline).foregroundStyle(Palette.moss).accessibilityLabel("Done") }
        }
        .accessibilityElement(children: .combine)
    }

    private func water(_ log: DayLog) -> some View {
        let unit = store.settings.waterUnit, bottle = store.settings.bottleOz
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                heading("Water", done: log.isDone(.water))
                Text("\(unit.number(log.waterTotal, bottle: bottle)) of \(unit.text(log.goals.waterOz, bottle: bottle))").font(.subheadline.weight(.semibold)).contentTransition(.numericText(value: Double(log.waterTotal)))
                Spacer(minLength: 0)
                if !log.water.isEmpty {
                    Button("Undo", systemImage: "arrow.uturn.backward") { Feedback.play(.tap); withAnimation { store.update(key) { _ = $0.water.popLast() } } }
                        .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(Palette.soft).frame(width: 44, height: 32).contentShape(.rect).padding(.vertical, -4)
                }
            }
            Meter(value: Double(log.waterTotal) / Double(max(log.goals.waterOz, 1)), tint: Palette.water)
            SideBySide(spacing: 8) {
                ForEach(store.settings.sips, id: \.self) { oz in
                    Button { Feedback.play(.drop); withAnimation { store.update(key) { $0.water.append(.init(oz: oz)) } } } label: {
                        Text("+" + unit.sip(oz, bottle: bottle)).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 26)
                    }
                    .buttonStyle(.glass).accessibilityLabel("Add \(oz) ounces")
                }
            }
        }
        .tile()
    }

    private func workout(_ t: TaskKind, _ log: DayLog) -> some View {
        let s = log[keyPath: Store.path(t)], plan = s.plan ?? store.makePlan(t, key: key, variant: s.variant)
        return Button { router.open(t, key: key) } label: {
            VStack(alignment: .leading, spacing: 1) {
                heading(t == .main ? "Main" : "Outdoor", done: log.isDone(t))
                Text(s.minutes.map { "\($0) min" } ?? (s.runningSince != nil ? "In progress" : plan.title)).font(.subheadline).foregroundStyle(Palette.soft).lineLimit(big ? 2 : 1).minimumScaleFactor(0.8)
            }
            .tile()
        }
        .buttonStyle(.plain).accessibilityHint("Opens Move")
    }

    private func food(_ log: DayLog) -> some View {
        let plan = store.settings.food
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
                    Button("Add food", systemImage: "plus") { Feedback.play(.tap); router.sheet = .meal(key) }.labelStyle(.iconOnly).buttonStyle(.glass).buttonBorderShape(.circle)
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
        }
        .tile()
    }

    @ViewBuilder private func tiles(_ c: TodayCard, _ log: DayLog) -> some View {
        switch c {
        case .photos:
            tile("Photo", "camera.fill", log.progressPhoto == nil ? "Take it" : "Taken", done: log.progressPhoto != nil, photo: log.progressPhoto, tint: TaskKind.photo.color) { router.sheet = .photo(.progress, key) }
            if store.settings.outfitPhotos { tile("Outfit", "tshirt.fill", log.outfitPhoto == nil ? "Take it" : "Taken", done: log.outfitPhoto != nil, photo: log.outfitPhoto, tint: TaskKind.photo.color) { router.sheet = .photo(.outfit, key) } }
        case .reading:
            tile("Reading", "book.fill", "\(log.readTotal) of \(log.goals.readGoal) \(log.goals.readMinutes == nil ? "pages" : "min")", done: log.isDone(.reading), tint: TaskKind.reading.color) { router.sheet = .reading(key) }
        default:
            tile("Weight", "scalemass.fill", log.weight.map(store.settings.bodyUnit.text) ?? "Weigh in", done: log.weight != nil, tint: Palette.sun) { router.sheet = .weight(key) }
        }
    }

    private func tile(_ title: String, _ icon: String, _ value: String, done: Bool, photo: String? = nil, tint: Color, action: @escaping () -> Void) -> some View {
        Button { Feedback.play(.tap); action() } label: {
            HStack(spacing: 8) {
                if let photo { StoredPhoto(name: photo, maxPixels: 200).frame(width: 34, height: 40).clipShape(.rect(cornerRadius: 9)) }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        if photo == nil { Image(systemName: done ? "checkmark.circle.fill" : icon).font(.subheadline).foregroundStyle(done ? Palette.moss : tint) }
                        Text(title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    Text(value).font(.footnote).foregroundStyle(Palette.soft).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .tile()
        }
        .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel("\(title), \(value)").accessibilityAddTraits(.isButton)
    }

    private func habits(_ log: DayLog) -> some View {
        let due = log.dueHabits
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                heading("Habits", done: !due.isEmpty && due.allSatisfy { log.isDone($0) })
                if due.isEmpty, !log.goals.habits.isEmpty { Text("Nothing due today").font(.subheadline).foregroundStyle(Palette.soft) }
                Spacer()
                Button(log.goals.habits.isEmpty ? "Add a habit" : "Edit habits", systemImage: log.goals.habits.isEmpty ? "plus" : "slider.horizontal.3") { Feedback.play(.tap); router.sheet = .habits }
                    .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(Palette.moss).frame(width: 44, height: 32).contentShape(.rect).padding(.vertical, -4)
            }
            if !due.isEmpty {
                LazyVGrid(columns: Array(repeating: .init(.flexible(), spacing: 4, alignment: .top), count: big ? 2 : 4), spacing: 8) { ForEach(due) { HabitChip(habit: $0, key: key) } }
            }
        }
        .tile()
    }

    private func mood(_ log: DayLog) -> some View {
        SideBySide(spacing: 6) {
            heading("Mood", done: log.mood != nil)
            if !big { Spacer(minLength: 0) }
            ForEach(Mood.allCases) { m in
                let on = log.mood == m
                Button { Feedback.play(.tap); withAnimation(.snappy) { store.update(key) { $0.mood = on ? nil : m } } } label: {
                    HStack(spacing: 5) {
                        Image(systemName: m.symbol).symbolRenderingMode(.hierarchical)
                        Text(store.settings.name(m)).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .foregroundStyle(on ? Palette.card : m.color).padding(.horizontal, 10).frame(minHeight: 36).frame(maxWidth: big ? .infinity : nil)
                    .background(on ? m.color : Palette.well, in: .capsule).contentShape(.capsule)
                }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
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

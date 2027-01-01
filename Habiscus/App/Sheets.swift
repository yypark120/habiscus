import SwiftUI

/// Food from anywhere: a restaurant, home, a snack. Also edits something already logged.
struct MealSheet: View {
    var key: String
    var slot: String?
    var editing: Meal?
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var m = Meal(name: "")
    @State private var place = ""
    @State private var image: UIImage?
    @State private var camera = false
    @State private var loaded = false
    @State private var guessing = false
    @State private var note: String?
    @State private var typed = ""
    /// The name the last guess filled in, so a correction can replace it but never one you wrote.
    @State private var named: String?
    @State private var finding: Find?
    @State private var suggested: Plate?

    /// What the food search is for: a new food, or a replacement for one already listed.
    private struct Find: Identifiable { var id = UUID(); var replacing: Portion? }

    private static let sizes = [("Small", 400), ("Regular", 700), ("Large", 1000), ("Huge", 1400)]

    private var track: [Nutrient] { store.settings.food.track }

    /// Things eaten before, latest first, for one-tap logging.
    private var before: [Meal] {
        var seen = Set<String>()
        return store.days.values.flatMap(\.meals).sorted { $0.at > $1.at }.filter { $0.calories != nil && seen.insert($0.name.lowercased() + ($0.place ?? "")).inserted }.prefix(8).map { $0 }
    }

    var body: some View {
        NavigationStack {
            Form {
                if editing == nil, let slot = m.slot { SuggestedMeal(key: key, slot: slot, plate: suggested) { dismiss() } }
                Section {
                    TextField("What was it?", text: $m.name)
                    TextField("Where from? (optional)", text: $place)
                    Picker("Meal", selection: $m.slot) { ForEach(["Breakfast", "Lunch", "Dinner", "Snack"], id: \.self) { Text($0).tag(Optional($0)) } }
                    Button { Feedback.play(.tap); camera = true } label: {
                        if let image {
                            Color.clear.frame(height: 160).overlay { Image(uiImage: image).resizable().scaledToFill() }.clipShape(.rect(cornerRadius: 14))
                        } else if m.photo != nil {
                            StoredPhoto(name: m.photo, maxPixels: 800).frame(height: 160).clipShape(.rect(cornerRadius: 14))
                        } else { Label("Take a photo", systemImage: "camera.fill") }
                    }
                }
                plate
                if !track.isEmpty { Section {
                    number("Calories", .init(get: { m.calories.map(Double.init) }, set: { m.calories = $0.map { Int($0.rounded()) }; m.rough = nil }), "cal")
                    HStack {
                        ForEach(Self.sizes, id: \.0) { s in
                            let on = m.rough == true && m.calories == s.1
                            Button { Feedback.play(.rustle); m.calories = s.1; m.rough = true } label: { Text(s.0).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity).padding(.vertical, 8) }
                                .buttonStyle(.plain).background(on ? Palette.moss.opacity(0.3) : Palette.well, in: .capsule)
                                .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    number("Protein", $m.protein, "g"); number("Carbs", $m.carbs, "g"); number("Fiber", $m.fiber, "g"); number("Fat", $m.fat, "g")
                    if track.contains(.sugar) { number("Sugar", $m.sugar, "g") }
                    if track.contains(.sodium) { number("Sodium", $m.sodium, "mg") }
                } header: { Text("Nutrition") } footer: { Text("Estimates, not medical advice.") } }
                if editing == nil && !before.isEmpty {
                    Section("Had it before") {
                        ForEach(before) { b in
                            Button {
                                Feedback.play(.tap)
                                m.name = b.name; m.calories = b.calories; m.protein = b.protein; m.carbs = b.carbs; m.fat = b.fat; m.fiber = b.fiber; m.sugar = b.sugar; m.sodium = b.sodium; m.parts = b.parts; m.rough = b.rough; place = b.place ?? ""
                            } label: {
                                HStack { Text([b.name, b.place].compactMap { $0 }.joined(separator: ", ")).lineLimit(1); Spacer(); if track.contains(.calories) { Text("\(b.calories ?? 0) cal").foregroundStyle(Palette.soft) } }
                            }
                            .foregroundStyle(Palette.ink)
                        }
                    }
                }
            }
            .formPage()
            .navigationTitle(editing == nil ? "Add food" : "Edit food").navigationBarTitleDisplayMode(.inline)
            .task(id: m.slot) {
                suggested = nil
                guard editing == nil, key <= store.today, store.settings.food.menus, let slot = m.slot, slot != "Snack" else { return }
                DiningLoader.shared.restore(key); suggested = SuggestedMeal.best(slot, key: key, store: store)
                await DiningLoader.shared.load([store.settings.food.hall], date: key)
                if !Task.isCancelled { suggested = SuggestedMeal.best(slot, key: key, store: store) }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(m.name.trimmingCharacters(in: .whitespaces).isEmpty && image == nil && m.photo == nil && m.calories == nil) }
            }
        }
        .presentationDetents([.large])
        .fullScreenCover(isPresented: $camera) { CaptureView(title: "Food", note: offers ? "Best from straight above" : nil) { image = $0 }.pageSounds() }
        .sheet(item: $finding) { f in
            FoodSearch(start: (f.replacing?.said ?? f.replacing?.name)?.prefix { $0 != "," }.description ?? "") { food in
                var parts = m.parts ?? []
                if let old = f.replacing, let i = parts.firstIndex(where: { $0.id == old.id }) { parts[i] = Portion(food, grams: old.grams) } else { parts.append(Portion(food)) }
                use(parts)
            }
            .fontDesign(.rounded).tint(Palette.moss)
        }
        .onChange(of: image) { note = nil }
        .onAppear {
            #if DEBUG
            if image == nil, let f = Demo.value("-plate"), let i = UIImage(contentsOfFile: f) { image = i; Task { await guess(); if let t = Demo.value("-type") { typed = t; await retype() } } }
            if let q = Demo.value("-find") { finding = Find(replacing: Foods.table.search(q).first.map { Portion($0) }) }
            #endif
            Task.detached(priority: .utility) { _ = Foods.table.foods.count }
            guard !loaded else { return }
            loaded = true
            if let editing { m = editing; place = editing.place ?? "" }
            else {
                // Food added to an earlier day is stamped at noon that day.
                m.at = key == store.today ? Date() : Day.date(key)
                let hour = Day.calendar.component(.hour, from: m.at)
                m.slot = slot ?? (hour < 11 ? "Breakfast" : hour < 15 ? "Lunch" : hour < 17 ? "Snack" : "Dinner")
            }
        }
    }

    private var photo: UIImage? { image ?? m.photo.flatMap { store.image($0, maxPixels: 1024) } }

    private var offers: Bool { store.settings.food.photoGuess && Guesser.possible }

    private var plate: some View {
        Section {
            if photo != nil, offers {
                let blocked = Guesser.blocked
                if let blocked { Text(blocked).font(.subheadline).foregroundStyle(Palette.soft) } else {
                    Button { Task { await guess() } } label: {
                        HStack { Label(guessing ? "Looking at the photo" : m.parts == nil ? "Guess from the photo" : "Guess again", systemImage: "camera.viewfinder"); if guessing { Spacer(); ProgressView() } }
                    }
                    .disabled(guessing)
                }
            }
            HStack {
                TextField(m.parts == nil ? "Type what it is" : "Not right? Type what it is", text: $typed, axis: .vertical).lineLimit(1...4)
                    .onSubmit { Task { await retype() } }.submitLabel(.done).accessibilityLabel("What's on the plate").accessibilityHint("Separate foods with commas. Amounts like 2 eggs or 150 g rice work too.")
                if !typed.trimmingCharacters(in: .whitespaces).isEmpty {
                    Button("Estimate") { Task { await retype() } }.buttonStyle(.glass).disabled(guessing)
                }
            }
            if let note { Note(note).font(.subheadline).foregroundStyle(Palette.soft) }
            ForEach(m.parts ?? []) { p in
                PortionRow(portion: .init(get: { m.parts?.first { $0.id == p.id } ?? p }, set: { new in
                    guard var parts = m.parts, let i = parts.firstIndex(where: { $0.id == p.id }), parts[i] != new else { return }
                    parts[i] = new; use(parts)
                })) { finding = Find(replacing: p) }
            }
            .onDelete { set in var parts = m.parts ?? []; parts.remove(atOffsets: set); use(parts) }
            if m.parts != nil {
                HStack {
                    Text("Whole portion"); Spacer()
                    Button("Smaller") { scale(0.8) }; Button("Bigger") { scale(1.25) }
                }
                .buttonStyle(.glass)
            }
            Button("Add a food from the list", systemImage: "plus") { finding = Find() }
        } header: { Text("What's on the plate") } footer: {
            if m.parts != nil, photo != nil, offers { Note("Weights from a photo are often off by a third or more, and it can't see oil or butter. Tap a food to swap it.") }
        }
    }

    private func guess() async {
        guard let photo, offers, !guessing else { return }
        guessing = true; note = nil
        defer { guessing = false }
        let hint = [m.name, place].map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: ", from ")
        do {
            let parts = try await Guesser.guess(photo, hint: hint)
            if parts.isEmpty { note = "No food found in this photo. Type what it is." } else {
                withAnimation { use(parts) }
                name(parts); Feedback.play(.tap)
            }
        } catch { note = "Couldn't work this photo out. Type what it is, or add foods from the list." }
    }

    /// Starts over from what you typed.
    private func retype() async {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !guessing else { return }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        guessing = true; note = nil
        defer { guessing = false }
        let r = await Guesser.read(text, image: photo, guessing: store.settings.food.photoGuess)
        if !r.missed.isEmpty { note = "Couldn't find \(r.missed.formatted()). Try a plainer name." }
        guard !r.parts.isEmpty else { if r.missed.isEmpty { note = "Type a food, like dumplings or 2 eggs." }; return }
        withAnimation { use(r.parts) }
        name(r.parts); if r.missed.isEmpty { typed = "" }; Feedback.play(.tap)
    }

    private func name(_ parts: [Portion]) {
        guard m.name.isEmpty || m.name == named else { return }
        m.name = parts.prefix(3).map { $0.said ?? String($0.name.prefix { $0 != "," && $0 != "(" }).trimmingCharacters(in: .whitespaces) }.joined(separator: ", "); named = m.name
    }

    private func scale(_ k: Double) {
        Feedback.play(.rustle)
        use((m.parts ?? []).map { var p = $0; p.grams = max(5, (p.grams * k / 5).rounded() * 5); return p })
    }

    /// Takes a new list of foods and fills in the numbers from it.
    private func use(_ parts: [Portion]) {
        guard !parts.isEmpty else { (m.parts, m.calories, m.protein, m.carbs, m.fat, m.fiber, m.sugar, m.sodium, m.rough) = (nil, nil, nil, nil, nil, nil, nil, nil, nil); return }
        let t = parts.reduce(Nutrition()) { $0 + $1.facts }
        m.parts = parts; m.calories = Int(t.calories.rounded()); m.protein = t.protein; m.carbs = t.carbs; m.fat = t.fat; m.fiber = t.fiber; m.sugar = t.sugar; m.sodium = t.sodium; m.rough = true
    }

    private func number(_ label: String, _ value: Binding<Double?>, _ unit: String) -> some View {
        HStack {
            Text(label); Spacer()
            TextField("Not set", value: value, format: .number.precision(.fractionLength(0...1))).keyboardType(.decimalPad).multilineTextAlignment(.trailing).accessibilityLabel(label)
            if value.wrappedValue != nil { Text(unit).foregroundStyle(Palette.soft) }
        }
    }

    private func save() {
        var new = m
        new.name = m.name.trimmingCharacters(in: .whitespaces)
        if new.name.isEmpty { new.name = m.slot ?? "Food" }
        let p = place.trimmingCharacters(in: .whitespaces); new.place = p.isEmpty ? nil : p
        if let image { new.photo = store.storeImage(image, prefix: key) }
        Feedback.play(.tap)
        store.update(key) { d in
            if let i = d.meals.firstIndex(where: { $0.id == new.id }) { d.meals[i] = new } else { d.meals.append(new) }
        }
        if let old = m.photo, old != new.photo { store.deletePhoto(old) }
        dismiss()
    }
}

struct WeightSheet: View {
    var key: String
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var value = 0.0
    @ScaledMetric(relativeTo: .largeTitle) private var big = 52.0
    private var unit: BodyUnit { store.settings.bodyUnit }

    var body: some View {
        NavigationStack {
            VStack(spacing: 26) {
                Text("\(value.lbs) \(unit.rawValue)").font(.system(size: big, weight: .bold, design: .rounded)).contentTransition(.numericText(value: value))
                GlassEffectContainer(spacing: 12) {
                    HStack(spacing: 12) {
                        ForEach([-1, -0.1, 0.1, 1], id: \.self) { step in
                            Button((step > 0 ? "+" : "−") + abs(step).lbs) {
                                Feedback.play(.rustle)
                                withAnimation(.snappy) { value = ((value + step) * 10).rounded() / 10 }
                            }
                            .buttonRepeatBehavior(.enabled).buttonStyle(.glass).font(.title3.weight(.semibold))
                        }
                    }
                }
            }
            .padding(24).frame(maxHeight: .infinity).foregroundStyle(Palette.ink)
            .barTitle("Weight")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Feedback.play(.tap); store.update(key) { $0.weight = unit.stored(value) }; dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
        .onAppear {
            value = (unit.shown(store.log(key).weight
                ?? store.days.values.filter { $0.key < key && $0.weight != nil }.max { $0.key < $1.key }?.weight
                ?? store.settings.startWeight) * 10).rounded() / 10
        }
    }
}

struct ReadingSheet: View {
    var key: String
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var bookID: UUID?
    @State private var pages = 10
    @State private var minutes = 20
    @State private var chapters = 1
    private var unit: ReadingUnit { store.log(key).goals.readBy }
    @State private var adding = false
    @State private var title = ""
    @State private var author = ""
    @State private var total: Int?
    @State private var topics: [Topic]?
    @State private var rating: Book?

    private var open: [Book] { store.books.filter { $0.finishedOn == nil } }
    private var finished: [Book] { store.books.filter { $0.finishedOn != nil } }

    var body: some View {
        NavigationStack {
            Form {
                if !open.isEmpty {
                    Section {
                        ForEach(open) { b in
                            Button { Feedback.play(.rustle); bookID = b.id } label: {
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(b.title).foregroundStyle(Palette.ink)
                                        Text([b.author, store.progress(b)].filter { !$0.isEmpty }.joined(separator: " · ")).font(.subheadline).foregroundStyle(Palette.soft)
                                    }
                                    Spacer()
                                    if bookID == b.id { Image(systemName: "checkmark") }
                                }
                            }
                            .swipeActions { Button("Finished") { finish(b) }.tint(Palette.moss) }
                        }
                    } header: { Text("Reading now") } footer: { Text("Swipe left to finish a book.") }
                    Section {
                        if unit == .minutes { Stepper("\(minutes) minutes", value: $minutes, in: 5...600, step: 5) }
                        if unit == .chapters { Stepper("\(chapters) \(unit.word(chapters))", value: $chapters, in: 1...50) }
                        Stepper(unit != .pages && pages == 0 ? "Pages (optional)" : "\(pages) \(ReadingUnit.pages.word(pages))", value: $pages, in: (unit == .pages ? 1 : 0)...500)
                    }
                }
                Section(open.isEmpty ? "What are you reading?" : "") {
                    if adding || open.isEmpty {
                        TextField("Title", text: $title)
                        TextField("Author", text: $author)
                        TextField("Pages in the book (optional)", value: $total, format: .number).keyboardType(.numberPad)
                        if !title.isEmpty { TopicPicker(topics: $topics, title: title) }
                        Button("Add book", action: add).disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                    } else {
                        Button("Add another book", systemImage: "plus") { adding = true }
                    }
                    if key == store.today { Button("See suggestions", systemImage: "books.vertical") { dismiss(); Router.shared.openBooks() } }
                }
                if !finished.isEmpty {
                    Section("Finished") {
                        ForEach(finished) { b in
                            LabeledContent(b.title, value: b.finishedOn.map { Day.date($0).formatted(.dateTime.month(.abbreviated).day()) } ?? "")
                                .swipeActions { Button("Reading again") { var c = b; c.finishedOn = nil; store.saveBook(c) } }
                        }
                    }
                }
            }
            .formPage()
            .barTitle("Reading")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Log") {
                        guard let bookID else { return }
                        Feedback.play(.tap)
                        store.update(key) { $0.reading.append(.init(bookID: bookID, pages: pages, minutes: unit == .minutes ? minutes : nil, chapters: unit == .chapters ? chapters : nil)) }
                        dismiss()
                    }
                    .disabled(bookID == nil)
                }
            }
        }
        .confirmationDialog("How was \(rating?.title ?? "it")?", isPresented: .init(get: { rating != nil }, set: { if !$0 { rating = nil } }), titleVisibility: .visible) {
            ForEach([1, 0, -1], id: \.self) { r in Button(Ratings.label(r)) { if var b = rating { Feedback.play(.tap); b.rating = r; store.saveBook(b) } } }
        }
        .onAppear {
            bookID = open.first { b in store.log(key).reading.last?.bookID == b.id }?.id ?? open.first?.id
            let log = store.log(key)
            pages = unit == .pages ? max(1, log.goals.pages - log.pagesTotal) : 0
            chapters = max(1, log.goals.readGoal - log.readTotal)
            minutes = max(5, log.goals.readGoal - log.readTotal)
        }
    }

    private func add() {
        let known = BookPicker.find(title)
        let b = Book(title: title.trimmingCharacters(in: .whitespaces), author: author.trimmingCharacters(in: .whitespaces).isEmpty ? known?.author ?? "" : author.trimmingCharacters(in: .whitespaces), totalPages: total ?? known?.pages, topics: known?.topics ?? topics)
        store.saveBook(b)
        (bookID, adding, title, author, total, topics) = (b.id, false, "", "", nil, nil)
    }
    private func finish(_ b: Book) {
        var c = b; c.finishedOn = key
        store.saveBook(c)
        Feedback.play(.wake)
        if bookID == b.id { bookID = open.first?.id }
        rating = c
    }
}

struct SnapshotSheet: View {
    var key: String
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView { SnapshotCard(key: key).padding(16) }
                .background(Palette.page)
                .navigationTitle(key == store.today ? "Today's snapshot" : key.dayTitle).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                    if store.log(key).snapshot == nil {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save") { Feedback.play(.wake); store.saveSnapshot(key); dismiss() }.disabled(!store.log(key).hasContent)
                        }
                    }
                }
        }
    }
}

/// A day at a glance, showing only the fields picked when it was saved.
struct SnapshotCard: View {
    var key: String
    @Environment(Store.self) private var store

    var body: some View {
        let d = store.log(key)
        let f = d.snapshot?.fields ?? store.settings.snapshotFields
        let photos = [f.contains(.progressPhoto) ? d.progressPhoto : nil, f.contains(.outfitPhoto) ? d.outfitPhoto : nil].compactMap { $0 }
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(Challenge.number(for: key, settings: store.settings, days: store.days).map { "Day \($0)" } ?? "Before day 1").crayon(.title3)
                Text(key.dayTitle).font(.subheadline).foregroundStyle(Palette.soft)
                Spacer()
                if f.contains(.mood), let m = d.mood {
                    Image(systemName: m.symbol).symbolRenderingMode(.hierarchical).foregroundStyle(m.color).accessibilityLabel("Mood: \(store.settings.name(m))")
                }
            }
            if !photos.isEmpty {
                HStack(spacing: 8) {
                    ForEach(photos, id: \.self) { p in
                        Color.clear.frame(height: 260).overlay { StoredPhoto(name: p, maxPixels: 900) }.clipShape(.rect(cornerRadius: 18))
                    }
                }
            }
            if f.contains(.tasks) {
                HStack(spacing: 6) {
                    ForEach(d.goals.tasks) { t in Critter(kind: t, awake: d.isDone(t)).frame(width: 34).compositingGroup().opacity(d.isDone(t) ? 1 : 0.5) }
                    Spacer()
                    Text("\(d.doneCount)/\(d.neededCount)").font(.subheadline.weight(.semibold)).foregroundStyle(d.isComplete ? Palette.moss : Palette.soft)
                }
                .accessibilityElement(children: .ignore).accessibilityLabel("\(d.doneCount) of \(d.neededCount) tasks done")
            }
            let rows = lines(d, f)
            if !rows.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(rows, id: \.0) { r in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: r.0).foregroundStyle(Palette.soft).frame(width: 22)
                            Text(r.1).fixedSize(horizontal: false, vertical: true)
                        }
                        .font(.subheadline)
                    }
                }
            }
            if f.contains(.food) {
                let pics = d.meals.compactMap(\.photo)
                if !pics.isEmpty {
                    LazyVGrid(columns: [.init(.adaptive(minimum: 90))]) {
                        ForEach(pics, id: \.self) { p in Color.clear.frame(height: 90).overlay { StoredPhoto(name: p, maxPixels: 400) }.clipShape(.rect(cornerRadius: 14)) }
                    }
                }
            }
        }
        .foregroundStyle(Palette.ink)
        .padding(18).background(Palette.card, in: .rect(cornerRadius: 26))
    }

    private func lines(_ d: DayLog, _ f: [SnapshotField]) -> [(String, String)] {
        var out: [(String, String)] = []
        if f.contains(.weight), let w = d.weight { out.append(("scalemass.fill", store.settings.bodyUnit.text(w))) }
        if f.contains(.water), d.waterTotal > 0 { out.append(("drop.fill", store.settings.water(d.waterTotal))) }
        if f.contains(.workouts) {
            for (s, icon) in [(d.main, "dumbbell.fill"), (d.outdoor, "figure.walk")] {
                if let m = s.minutes { out.append((icon, "\(s.plan?.title ?? "Workout"), \(m) min")) }
            }
        }
        if f.contains(.food), !d.meals.isEmpty { out.append(("fork.knife", (d.caloriesTotal > 0 && store.settings.food.track.contains(.calories) ? "\(d.caloriesTotal) cal: " : "") + d.meals.map(\.name).joined(separator: ", "))) }
        let kept = d.dueHabits.filter { d.isDone($0) }
        if f.contains(.habits), !kept.isEmpty { out.append(("checklist", kept.map(\.title).joined(separator: ", "))) }
        if f.contains(.reading), d.readTotal > 0 {
            let titles = store.books.filter { b in d.reading.contains { $0.bookID == b.id } }.map(\.title).joined(separator: ", ")
            out.append(("book.fill", "\(d.readTotal) \(d.goals.readBy.word(d.readTotal))" + (titles.isEmpty ? "" : " of \(titles)")))
        }
        return out
    }
}

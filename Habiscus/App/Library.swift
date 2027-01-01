import SwiftUI

/// Journey's Books page: what you're reading, what to read next, and what you've finished.
struct BooksPage: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var more = 0
    @State private var different = false
    @State private var editing: Book?
    @State private var looking: BookPick?
    @State private var choosing = false
    @State private var removing: Book?

    var body: some View {
        let s = store.settings, now = store.books.filter { $0.finishedOn == nil }, done = store.books.filter { $0.finishedOn != nil }.sorted { $0.finishedOn! > $1.finishedOn! }
        let blank = s.interests.isEmpty && !store.books.contains { ($0.topics ?? BookPicker.find($0.title)?.topics) != nil }
        if let n = s.bookGoal {
            let got = done.filter { $0.finishedOn! >= s.start && $0.readBefore != true }.count
            Card(title: "\(got) of \(n) \(n == 1 ? "book" : "books")", done: got >= n) { Meter(value: Double(got) / Double(n), tint: TaskKind.reading.color) }
        }
        Card(title: "Reading now") {
            ForEach(now) { b in
                let read = store.pagesRead(b)
                HStack(spacing: 8) {
                    Button { editing = b } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(b.title).font(.headline)
                            Text([b.author, store.progress(b)].filter { !$0.isEmpty }.joined(separator: " · ")).font(.subheadline).foregroundStyle(Palette.soft)
                            if let t = b.totalPages, t > 0 { Meter(value: Double(read) / Double(t), tint: TaskKind.reading.color) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    options(b)
                }
            }
            Button(now.isEmpty ? "Add a book" : "Log reading", systemImage: "plus") { Feedback.play(.tap); router.sheet = .reading(store.today) }.buttonStyle(.glass)
        }
        if blank {
            Card(title: "Your interests") {
                Text("Pick a few to get book suggestions.").font(.subheadline).foregroundStyle(Palette.soft)
                Button("Choose interests") { choosing = true }.buttonStyle(MainButton())
            }
        } else {
            picks(different ? BookPicker.contrasting(interests: s.interests, books: store.books, passed: s.passedBooks, nonfiction: s.nonfictionOnly, today: store.today, page: more, count: 3)
                  : BookPicker.similar(interests: s.interests, books: store.books, passed: s.passedBooks, nonfiction: s.nonfictionOnly, today: store.today, page: more))
        }
        if !done.isEmpty {
            Card(title: "Finished") {
                ForEach(done) { b in
                    HStack {
                        Button { editing = b } label: {
                            VStack(alignment: .leading) {
                                Text(b.title)
                                Text(b.readBefore == true ? "Read before" : Day.date(b.finishedOn!).formatted(.dateTime.month(.abbreviated).day())).font(.subheadline).foregroundStyle(Palette.soft)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        Picker("Rating", selection: .init(get: { b.rating }, set: { var c = b; c.rating = $0; store.saveBook(c) })) { Ratings() }.pickerStyle(.menu).fixedSize()
                        options(b)
                    }
                }
            }
        }
        Color.clear.frame(height: 0)
            .sheet(item: $editing) { BookEditor(book: $0).fontDesign(.rounded).tint(Palette.moss) }
            .removes($removing)
            .sheet(item: $looking) { BookDetails(pick: $0).fontDesign(.rounded).tint(Palette.moss) }
            .sheet(isPresented: $choosing) {
                NavigationStack { InterestsForm().toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { choosing = false } } } }.fontDesign(.rounded).tint(Palette.moss)
            }
    }

    private func options(_ b: Book) -> some View {
        Menu {
            Button("Edit", systemImage: "pencil") { Feedback.play(.tap); editing = b }
            Button("Remove", systemImage: "trash", role: .destructive) { Feedback.play(.tap); removing = b }
        } label: { MoreDots() }
        .buttonStyle(.plain).accessibilityLabel("Options for \(b.title)")
    }

    private func picks(_ list: [BookPick]) -> some View {
        Card(title: "What to read next") {
            Segments("Suggestions", selection: $different, [(false, "More like mine"), (true, "Different")]).onChange(of: different) { more = 0 }
            if list.isEmpty { Note(different ? "You checked every category. Uncheck a few to see something different." : "Nothing left here. Add an interest to see more.").font(.subheadline).foregroundStyle(Palette.soft) }
            ForEach(list) { p in
                HStack(spacing: 8) {
                    Button { Feedback.play(.tap); looking = p } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.book.title).font(.subheadline.weight(.semibold))
                            Text("\(p.book.author) | \(p.book.topics[0].label)").font(.footnote).foregroundStyle(Palette.soft)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(.rect)
                    }
                    .buttonStyle(.plain).accessibilityLabel("\(p.book.title), \(p.book.author), \(p.book.topics[0].label)").accessibilityHint("Shows details and where to read it")
                    Menu {
                        PickActions(pick: p)
                    } label: { MoreDots() }
                    .buttonStyle(.plain).accessibilityLabel("Choose \(p.book.title)")
                }
            }
            HStack(spacing: 8) {
                if !list.isEmpty { Button("Show others", systemImage: "arrow.clockwise") { Feedback.play(.rustle); withAnimation { more += 1 } } }
                Button("Interests", systemImage: "slider.horizontal.3") { choosing = true }
            }
            .font(.subheadline.weight(.medium)).buttonStyle(.glass)
        }
    }

}

private struct MoreDots: View {
    var body: some View { Image(systemName: "ellipsis").frame(width: 36, height: 36).background(Palette.well, in: .circle).frame(width: 44, height: 44).contentShape(.rect) }
}

extension View {
    /// Asks before taking a book off your list, and what to do with the reading you logged in it.
    func removes(_ book: Binding<Book?>, then: @escaping () -> Void = {}) -> some View { modifier(RemoveBook(book: book, then: then)) }
}
private struct RemoveBook: ViewModifier {
    @Binding var book: Book?
    var then: () -> Void
    @Environment(Store.self) private var store
    func body(content: Content) -> some View {
        let logged = book.map(store.hasReading) ?? false
        content.confirmationDialog("Remove \(book?.title ?? "")?", isPresented: .init(get: { book != nil }, set: { if !$0 { book = nil } }), titleVisibility: .visible, presenting: book) { b in
            Button(logged ? "Remove book, keep logged reading" : "Remove", role: .destructive) { store.deleteBook(b.id); then() }
            if logged { Button("Remove book and its logged reading", role: .destructive) { store.deleteBook(b.id, reading: true); then() } }
        } message: { _ in if logged { Text("Without its logged reading, a day may no longer meet your reading goal.") } }
    }
}

/// What you can do with a suggestion.
private struct PickActions: View {
    var pick: BookPick
    var start = true
    var then: () -> Void = {}
    @Environment(Store.self) private var store
    var body: some View {
        if start { Button("Start reading", systemImage: "book") { Feedback.play(.wake); save(pick.asBook) } }
        Menu("I've read it", systemImage: "checkmark") {
            ForEach([1, 0, -1], id: \.self) { r in
                Button(Ratings.label(r)) { var b = pick.asBook; b.finishedOn = store.today; b.rating = r; b.readBefore = true; save(b) }
            }
        }
        Button("Not for me", systemImage: "hand.thumbsdown") { withAnimation { store.updateSettings { $0.passedBooks.append(pick.book.title) } }; then() }
    }
    private func save(_ b: Book) { withAnimation { store.saveBook(b) }; then() }
}

private extension BookPick {
    var asBook: Book { Book(title: book.title, author: book.author, totalPages: book.pages, topics: book.topics) }
}

/// One suggestion: what it's about, why it's here and where to read it.
struct BookDetails: View {
    var pick: BookPick
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let b = pick.book
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(b.title).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                        Text(b.author).foregroundStyle(Palette.soft)
                        Text(b.about).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
                    }
                    .padding(.vertical, 4)
                    LabeledContent("Category", value: b.topics.map(\.label).joined(separator: ", "))
                    LabeledContent("Length", value: "About \(b.pages) pages")
                    if pick.why != b.topics[0].label { LabeledContent("Suggested", value: pick.why) }
                }
                Section {
                    Button("Start reading", systemImage: "book") { Feedback.play(.wake); withAnimation { store.saveBook(pick.asBook) }; dismiss() }.fontWeight(.semibold)
                    PickActions(pick: pick, start: false) { dismiss() }
                }
                WhereToRead(title: b.title, author: b.author)
            }
            .formPage().navigationTitle("About this book").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

/// Library searches for one book. Nothing is looked up until a row is tapped.
struct WhereToRead: View {
    var title: String, author: String
    var body: some View {
        Section {
            ForEach(Shelf.allCases, id: \.self) { s in
                if let url = s.link(title: title, author: author) {
                    Link(destination: url) {
                        HStack(spacing: 12) {
                            Image(systemName: s.icon).frame(width: 26)
                            VStack(alignment: .leading) { Text(s.name); Text(s.offers).font(.subheadline).foregroundStyle(Palette.soft) }
                            Spacer(minLength: 0)
                            Image(systemName: "arrow.up.right").font(.footnote.weight(.semibold)).accessibilityHidden(true)
                        }
                        .contentShape(.rect)
                    }
                    .foregroundStyle(Palette.moss).accessibilityHint("Opens in your browser")
                }
            }
        } header: { Text("Where to read") } footer: { Note("Each one opens in your browser. Check there for available copies.") }
    }
}

struct Ratings: View {
    static func label(_ r: Int) -> String { r > 0 ? "Liked it" : r < 0 ? "Not for me" : "It was fine" }
    var body: some View {
        Text("Rate").tag(Int?.none)
        ForEach([1, 0, -1], id: \.self) { Text(Self.label($0)).tag(Int?.some($0)) }
    }
}

struct InterestsForm: View {
    @Environment(Store.self) private var store
    var body: some View {
        Form {
            Section {
                ChipGrid(items: Topic.allCases.filter { $0 != .fiction || !store.settings.nonfictionOnly }, label: \.label, isOn: store.settings.interests.contains) { t in
                    store.updateSettings { s in if s.interests.contains(t) { s.interests.removeAll { $0 == t } } else { s.interests.append(t) } }
                }
                .listRowInsets(.init(top: 10, leading: 10, bottom: 10, trailing: 10))
            } header: { Note("Select all that you're interested in") } footer: {
                Note("Suggestions come from a list of \(BookPicker.catalog.count) books built into Habiscus. They follow your interests, ratings and recent reading.")
            }
            Section {
                Toggle("Set a book goal", isOn: .init(get: { store.settings.bookGoal != nil }, set: { on in store.updateSettings { $0.bookGoal = on ? 3 : nil } }))
                if let n = store.settings.bookGoal { Stepper(value: .init(get: { n }, set: { v in store.updateSettings { $0.bookGoal = v } }), in: 1...75) { Dial("", "\(n)", "\(n == 1 ? "book" : "books") in 75 days") } }
            }
            Section {
                Toggle("Nonfiction only", isOn: store.bind(\.nonfictionOnly))
                if !store.settings.passedBooks.isEmpty {
                    Button("Bring back \(store.settings.passedBooks.count) I turned down") { store.updateSettings { $0.passedBooks = [] } }
                }
            }
        }
        .formPage().snug().navigationTitle("Book interests").navigationBarTitleDisplayMode(.inline)
    }
}

struct BookEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var book: Book
    @State private var removing: Book?
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $book.title)
                    TextField("Author", text: $book.author)
                    LabeledContent("Pages") { TextField("Optional", value: $book.totalPages, format: .number).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                    TopicPicker(topics: $book.topics, title: book.title)
                }
                Section {
                    Toggle("Finished", isOn: .init(get: { book.finishedOn != nil }, set: { book.finishedOn = $0 ? store.today : nil; book.readBefore = nil }))
                    if book.finishedOn != nil { Picker("How was it?", selection: $book.rating) { Ratings() } }
                }
                if !book.title.trimmingCharacters(in: .whitespaces).isEmpty { WhereToRead(title: book.title, author: book.author) }
                Section { Button("Remove book", role: .destructive) { Feedback.play(.tap); removing = book }.foregroundStyle(Palette.red) }
            }
            .formPage().navigationTitle("Book").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { store.saveBook(book); dismiss() }.disabled(book.title.trimmingCharacters(in: .whitespaces).isEmpty) }
            }
            .removes($removing) { dismiss() }
        }
    }
}

/// Shown for books that aren't on the built-in list, so suggestions can learn from them too.
struct TopicPicker: View {
    @Binding var topics: [Topic]?
    var title: String
    var body: some View {
        if BookPicker.find(title) == nil {
            Picker("Topic", selection: .init(get: { topics?.first }, set: { topics = $0.map { [$0] } })) {
                Text("None").tag(Topic?.none)
                ForEach(Topic.allCases) { Text($0.label).tag(Topic?.some($0)) }
            }
        }
    }
}

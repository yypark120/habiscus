import SwiftUI

/// Journey's Books page: what you're reading, what to read next, and what you've finished.
struct BooksPage: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var more = 0
    @State private var other = 0
    @State private var editing: Book?
    @State private var choosing = false

    var body: some View {
        let s = store.settings, now = store.books.filter { $0.finishedOn == nil }, done = store.books.filter { $0.finishedOn != nil }.sorted { $0.finishedOn! > $1.finishedOn! }
        let blank = s.interests.isEmpty && !store.books.contains { ($0.topics ?? BookPicker.find($0.title)?.topics) != nil }
        if let n = s.bookGoal {
            let got = done.filter { $0.finishedOn! >= s.start && $0.readBefore != true }.count
            Card(title: "\(got) of \(n) \(n == 1 ? "book" : "books")", done: got >= n) { Meter(value: Double(got) / Double(n), tint: TaskKind.reading.color) }
        }
        Card(title: "Reading now") {
            if now.isEmpty { Text("Nothing yet. Pick one below or add your own.").font(.subheadline).foregroundStyle(Palette.soft) }
            ForEach(now) { b in
                let read = store.pagesRead(b)
                Button { editing = b } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(b.title).font(.headline)
                        Text([b.author, b.totalPages.map { "\(read) of \($0) pages" } ?? "\(read) pages read"].filter { !$0.isEmpty }.joined(separator: " · ")).font(.subheadline).foregroundStyle(Palette.soft)
                        if let t = b.totalPages, t > 0 { Meter(value: Double(read) / Double(t), tint: TaskKind.reading.color) }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            Button(now.isEmpty ? "Add a book" : "Log pages or add a book", systemImage: "plus") { Feedback.play(.tap); router.sheet = .reading(store.today) }.buttonStyle(.glass)
        }
        if blank {
            Card(title: "Your interests") {
                Text("Pick a few and suggestions show up here. They change as you read and rate books.").font(.subheadline).foregroundStyle(Palette.soft)
                Button("Choose interests") { choosing = true }.buttonStyle(MainButton())
            }
        } else {
            picks("More like this", Palette.sun, BookPicker.similar(interests: s.interests, books: store.books, passed: s.passedBooks, nonfiction: s.nonfictionOnly, today: store.today, page: more)) { more += 1 }
            picks("Something different", Palette.plum, BookPicker.contrasting(interests: s.interests, books: store.books, passed: s.passedBooks, nonfiction: s.nonfictionOnly, today: store.today, page: other)) { other += 1 }
            Button("Change interests", systemImage: "slider.horizontal.3") { choosing = true }.buttonStyle(.glass)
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
                    }
                }
            }
        }
        Color.clear.frame(height: 0)
            .sheet(item: $editing) { BookEditor(book: $0).fontDesign(.rounded).tint(Palette.moss) }
            .sheet(isPresented: $choosing) {
                NavigationStack { InterestsForm().toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { choosing = false } } } }.fontDesign(.rounded).tint(Palette.moss)
            }
    }

    private func picks(_ title: String, _ tint: Color, _ list: [BookPick], next: @escaping () -> Void) -> some View {
        Card(title: title) {
            if list.isEmpty { Text("Nothing left here. Add an interest to see more.").font(.subheadline).foregroundStyle(Palette.soft) }
            ForEach(list) { p in
                VStack(alignment: .leading, spacing: 4) {
                    Text(p.why).font(.caption.weight(.semibold)).foregroundStyle(tint)
                    Text(p.book.title).font(.headline)
                    Text("\(p.book.author) · about \(p.book.pages) pages").font(.subheadline).foregroundStyle(Palette.soft)
                    Text(p.book.about).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("Start reading") { Feedback.play(.wake); withAnimation { store.saveBook(book(p)) } }.buttonStyle(.glass)
                        Spacer()
                        Menu("More", systemImage: "ellipsis") {
                            Button("Not for me", systemImage: "hand.thumbsdown") { withAnimation { store.updateSettings { $0.passedBooks.append(p.book.title) } } }
                            Menu("I've read it", systemImage: "checkmark") {
                                ForEach([1, 0, -1], id: \.self) { r in
                                    Button(Ratings.label(r)) { var b = book(p); b.finishedOn = store.today; b.rating = r; b.readBefore = true; withAnimation { store.saveBook(b) } }
                                }
                            }
                        }
                        .labelStyle(.iconOnly).buttonStyle(.glass)
                    }
                    .padding(.top, 4)
                }
                if p.id != list.last?.id { Divider() }
            }
            if !list.isEmpty { Button("Show others", systemImage: "arrow.clockwise") { Feedback.play(.rustle); withAnimation { next() } }.buttonStyle(.glass) }
        }
    }

    private func book(_ p: BookPick) -> Book { Book(title: p.book.title, author: p.book.author, totalPages: p.book.pages, topics: p.book.topics) }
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
                ForEach(Topic.allCases.filter { $0 != .fiction || !store.settings.nonfictionOnly }) { t in
                    let on = store.settings.interests.contains(t)
                    Button {
                        Feedback.play(.rustle)
                        store.updateSettings { s in if on { s.interests.removeAll { $0 == t } } else { s.interests.append(t) } }
                    } label: {
                        HStack { Text(t.label).foregroundStyle(Palette.ink); Spacer(); Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Palette.moss : Palette.soft) }
                    }
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            Section {
                Toggle("Set a book goal", isOn: .init(get: { store.settings.bookGoal != nil }, set: { on in store.updateSettings { $0.bookGoal = on ? 3 : nil } }))
                if let n = store.settings.bookGoal { Stepper("\(n) \(n == 1 ? "book" : "books") in 75 days", value: .init(get: { n }, set: { v in store.updateSettings { $0.bookGoal = v } }), in: 1...75) }
            }
            Section {
                Toggle("Nonfiction only", isOn: store.bind(\.nonfictionOnly))
                if !store.settings.passedBooks.isEmpty {
                    Button("Bring back \(store.settings.passedBooks.count) I turned down") { store.updateSettings { $0.passedBooks = [] } }
                }
            }
        }
        .formPage().navigationTitle("Book interests").navigationBarTitleDisplayMode(.inline)
    }
}

struct BookEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var book: Book
    @State private var removing = false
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
                Section { Button("Delete book", role: .destructive) { removing = true } }
            }
            .formPage().navigationTitle("Book").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { store.saveBook(book); dismiss() }.disabled(book.title.trimmingCharacters(in: .whitespaces).isEmpty) }
            }
            .confirmationDialog("Delete \(book.title)?", isPresented: $removing, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { store.deleteBook(book.id); dismiss() }
            } message: { Text("Pages you've logged still count.") }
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

import Foundation

enum Topic: String, Codable, CaseIterable, Identifiable {
    case habits, mind, body, money, business, design, technology, data, science, nature, history, society, philosophy, creativity, memoir, fiction
    var id: String { rawValue }
    var label: String {
        switch self {
        case .habits: "Habits and focus"
        case .mind: "Psychology"
        case .body: "Health and training"
        case .money: "Money"
        case .business: "Business and careers"
        case .design: "Design"
        case .technology: "Technology"
        case .data: "Data and decisions"
        case .science: "Science"
        case .nature: "Nature"
        case .history: "History"
        case .society: "Society"
        case .philosophy: "Philosophy"
        case .creativity: "Creativity and writing"
        case .memoir: "Memoir"
        case .fiction: "Fiction"
        }
    }
}

struct CatalogBook: Identifiable, Equatable {
    var title: String, author: String
    /// Approximate. Editions differ.
    var pages: Int
    /// Main topic first.
    var topics: [Topic]
    var about: String
    /// A book here that argues for something different.
    var counter: String?
    var id: String { title }
}

struct BookPick: Identifiable, Equatable {
    var book: CatalogBook
    var why: String
    var id: String { book.id }
}

/// Suggests books from a built-in list, on the phone. It learns from the topics you choose, what you read,
/// how you rate it and what you pass on. Newer reading counts for more.
enum BookPicker {
    struct Taste { var score: [Topic: Double] = [:]; var because: [Topic: (String, Double)] = [:] }

    static func taste(interests: [Topic], books: [Book], passed: [String], today: String) -> Taste {
        var t = Taste()
        for i in interests { t.score[i, default: 0] += 2 }
        for b in books {
            let topics = b.topics ?? find(b.title)?.topics ?? []
            let base = switch b.rating { case .some(1): 3.0; case .some(-1): -3.0; default: b.finishedOn == nil ? 1.0 : 1.5 }
            // Halves every 90 days, so the suggestions follow you rather than your first answers.
            let age = b.finishedOn.map { Double(max(0, Day.distance(from: $0, to: today))) } ?? 0
            let w = base * pow(0.5, age / 90)
            for (i, topic) in topics.enumerated() {
                let v = i == 0 ? w : w * 0.6
                t.score[topic, default: 0] += v
                if v > (t.because[topic]?.1 ?? 0) { t.because[topic] = (b.title, v) }
            }
        }
        for p in passed { if let b = find(p) { for (i, topic) in b.topics.enumerated() { t.score[topic, default: 0] -= i == 0 ? 0.5 : 0.25 } } }
        return t
    }

    static func find(_ title: String) -> CatalogBook? {
        let k = key(title)
        return k.isEmpty ? nil : catalog.first { key($0.title) == k }
    }
    /// Ignores case, punctuation and subtitles.
    private static func key(_ s: String) -> String { s.prefix { $0 != ":" }.lowercased().filter { $0.isLetter || $0.isNumber } }

    private static func unread(_ books: [Book], _ passed: [String], _ nonfiction: Bool) -> [CatalogBook] {
        let known = Set(books.map { key($0.title) } + passed.map(key))
        return catalog.filter { !known.contains(key($0.title)) && !(nonfiction && $0.topics.contains(.fiction)) }
    }

    /// More of what you like, each led by a different topic where possible. `page` steps to the next set.
    static func similar(interests: [Topic], books: [Book], passed: [String], nonfiction: Bool, today: String, page: Int = 0, count: Int = 3) -> [BookPick] {
        let t = taste(interests: interests, books: books, passed: passed, today: today)
        func value(_ b: CatalogBook) -> Double { b.topics.enumerated().reduce(0) { $0 + (t.score[$1.element] ?? 0) * ($1.offset == 0 ? 1 : 0.6) } }
        let ranked = unread(books, passed, nonfiction).map { ($0, value($0)) }.filter { $0.1 > 0 }.sorted { ($0.1, $1.0.title) > ($1.1, $0.0.title) }.map(\.0)
        return spread(ranked, page: page, count: count).map { b in
            let lead = b.topics.max { (t.score[$0] ?? 0) < (t.score[$1] ?? 0) }!
            return BookPick(book: b, why: t.because[lead].map { "Because you read \($0.0)" } ?? "You chose \(lead.label.lowercased())")
        }
    }

    /// Something different: first the other side of books you've read, then topics you haven't touched.
    /// Topics you've disliked stay out.
    static func contrasting(interests: [Topic], books: [Book], passed: [String], nonfiction: Bool, today: String, page: Int = 0, count: Int = 2) -> [BookPick] {
        let t = taste(interests: interests, books: books, passed: passed, today: today), open = unread(books, passed, nonfiction)
        let recent = books.filter { $0.rating != -1 }.sorted { ($0.finishedOn ?? "9999") > ($1.finishedOn ?? "9999") }
        var out: [BookPick] = []
        for b in recent {
            if let c = find(b.title)?.counter, let other = open.first(where: { $0.title == c }), !out.contains(where: { $0.book == other }) {
                out.append(.init(book: other, why: "A different view from \(b.title)"))
            }
        }
        let fresh = open.filter { b in !out.contains { $0.book == b } && b.topics.allSatisfy { (t.score[$0] ?? 0) >= -0.5 } && (t.score[b.topics[0]] ?? 0) <= 0.5 }
            .map { b in (b, b.topics.reduce(0) { $0 + (t.score[$1] ?? 0) }) }.sorted { ($0.1, $0.0.title) < ($1.1, $1.0.title) }.map(\.0)
        out += spread(fresh, page: 0, count: fresh.count).map { .init(book: $0, why: "New ground: \($0.topics[0].label.lowercased())") }
        return window(out, page: page, count: count)
    }

    /// Takes one book per main topic before coming back around for seconds.
    private static func spread(_ b: [CatalogBook], page: Int, count: Int) -> [CatalogBook] {
        var seen: [Topic: Int] = [:]
        let rounds = b.map { x -> (Int, CatalogBook) in defer { seen[x.topics[0], default: 0] += 1 }; return (seen[x.topics[0]] ?? 0, x) }
        return window(rounds.enumerated().sorted { ($0.element.0, $0.offset) < ($1.element.0, $1.offset) }.map(\.element.1), page: page, count: count)
    }
    private static func window<T>(_ a: [T], page: Int, count: Int) -> [T] {
        guard a.count > count else { return a }
        return (0..<count).map { a[(page * count + $0) % a.count] }
    }

    private static func b(_ t: String, _ a: String, _ p: Int, _ topics: [Topic], _ about: String, vs: String? = nil) -> CatalogBook {
        .init(title: t, author: a, pages: p, topics: topics, about: about, counter: vs)
    }

    static let catalog: [CatalogBook] = [
        b("Atomic Habits", "James Clear", 320, [.habits, .mind], "Small changes, and how to make them stick.", vs: "Four Thousand Weeks"),
        b("Four Thousand Weeks", "Oliver Burkeman", 290, [.philosophy, .habits], "Life is short, so stop trying to get everything done.", vs: "Deep Work"),
        b("Deep Work", "Cal Newport", 300, [.habits, .business], "The case for long stretches without distraction.", vs: "How to Do Nothing"),
        b("The Power of Habit", "Charles Duhigg", 380, [.habits, .mind], "How cues and rewards drive what people and companies do."),
        b("Tiny Habits", "BJ Fogg", 320, [.habits, .mind], "Start so small that motivation doesn't matter."),
        b("How to Do Nothing", "Jenny Odell", 240, [.society, .nature], "Taking attention back from apps and spending it on places.", vs: "Deep Work"),
        b("Stolen Focus", "Johann Hari", 340, [.society, .habits], "Why concentrating got harder, and who benefits."),
        b("Essentialism", "Greg McKeown", 270, [.habits, .business], "Doing fewer things, better.", vs: "Range"),
        b("Can't Hurt Me", "David Goggins", 360, [.memoir, .body], "A hard childhood, the SEALs and ultramarathons. Harsh in tone.", vs: "Rest"),
        b("Rest", "Alex Soojung-Kim Pang", 320, [.habits, .science], "Why time off is part of good work.", vs: "Grit"),
        b("Thinking, Fast and Slow", "Daniel Kahneman", 500, [.mind, .data], "Two ways the mind works and the errors each makes."),
        b("Grit", "Angela Duckworth", 340, [.mind, .habits], "Passion and persistence over talent.", vs: "Range"),
        b("Range", "David Epstein", 350, [.mind, .business], "Why generalists do well in a specialised world.", vs: "Grit"),
        b("Mindset", "Carol S. Dweck", 300, [.mind], "Believing ability can grow changes how you learn."),
        b("Quiet", "Susan Cain", 350, [.mind, .society], "What introverts bring, and what loud workplaces miss."),
        b("Flow", "Mihaly Csikszentmihalyi", 330, [.mind, .creativity], "The state where a task absorbs you completely."),
        b("The Happiness Hypothesis", "Jonathan Haidt", 300, [.mind, .philosophy], "Old wisdom tested against modern psychology."),
        b("Influence", "Robert B. Cialdini", 330, [.mind, .business], "Six ways people get talked into things."),
        b("Why We Sleep", "Matthew Walker", 360, [.body, .science], "What sleep does. Some of its figures have been disputed."),
        b("Breath", "James Nestor", 300, [.body, .science], "A reporter tries out the ways people breathe."),
        b("Born to Run", "Christopher McDougall", 300, [.body, .memoir], "Long-distance runners in Mexico's Copper Canyon.", vs: "Exercised"),
        b("Exercised", "Daniel Lieberman", 440, [.body, .science], "An anthropologist on why we avoid exercise and need it.", vs: "Born to Run"),
        b("Endure", "Alex Hutchinson", 320, [.body, .science], "Where the limits of endurance come from."),
        b("What I Talk About When I Talk About Running", "Haruki Murakami", 190, [.memoir, .body], "A novelist on running, writing and getting older."),
        b("In Defense of Food", "Michael Pollan", 240, [.body, .society], "Eat food, not too much, mostly plants."),
        b("Peak", "Anders Ericsson and Robert Pool", 330, [.mind, .body], "How deliberate practice builds expertise.", vs: "Range"),
        b("The Psychology of Money", "Morgan Housel", 250, [.money, .mind], "Short pieces on how people behave with money."),
        b("I Will Teach You to Be Rich", "Ramit Sethi", 350, [.money], "Accounts, automation and first investments, step by step.", vs: "Your Money or Your Life"),
        b("Your Money or Your Life", "Vicki Robin and Joe Dominguez", 380, [.money, .philosophy], "Counting what you buy in hours of your life.", vs: "I Will Teach You to Be Rich"),
        b("A Random Walk Down Wall Street", "Burton G. Malkiel", 430, [.money, .data], "The long case for index funds.", vs: "The Big Short"),
        b("The Big Short", "Michael Lewis", 290, [.money, .history], "The few who bet against housing in 2008."),
        b("Poor Economics", "Abhijit V. Banerjee and Esther Duflo", 320, [.society, .data], "What experiments show about living on very little."),
        b("Good Strategy Bad Strategy", "Richard Rumelt", 320, [.business], "Telling a real plan from a list of goals."),
        b("The Lean Startup", "Eric Ries", 330, [.business, .technology], "Test ideas early and cheaply.", vs: "Zero to One"),
        b("Zero to One", "Peter Thiel", 210, [.business, .technology], "An argument for building what nobody else has.", vs: "The Lean Startup"),
        b("Shoe Dog", "Phil Knight", 390, [.memoir, .business], "The shaky early years of Nike."),
        b("Creativity, Inc.", "Ed Catmull", 370, [.business, .creativity], "Running Pixar without crushing the ideas."),
        b("Bad Blood", "John Carreyrou", 340, [.business, .technology], "How Theranos fooled nearly everyone."),
        b("The Making of a Manager", "Julie Zhuo", 290, [.business], "What changes when the job is other people's work."),
        b("Inspired", "Marty Cagan", 370, [.business, .design], "How strong product teams decide what to build."),
        b("Never Split the Difference", "Chris Voss", 290, [.business, .mind], "Negotiation from a former FBI negotiator.", vs: "Getting to Yes"),
        b("Getting to Yes", "Roger Fisher and William Ury", 240, [.business], "Negotiating over interests instead of positions.", vs: "Never Split the Difference"),
        b("The Design of Everyday Things", "Don Norman", 370, [.design, .mind], "Why doors, stoves and apps confuse people."),
        b("Don't Make Me Think", "Steve Krug", 210, [.design, .technology], "Short, practical advice on usable sites."),
        b("Laws of Simplicity", "John Maeda", 120, [.design, .technology], "Ten principles for making things simpler."),
        b("Mismatch", "Kat Holmes", 180, [.design, .society], "How design leaves people out, and how to fix it."),
        b("Ruined by Design", "Mike Monteiro", 220, [.design, .society], "Designers are responsible for what they ship."),
        b("Made to Stick", "Chip Heath and Dan Heath", 320, [.creativity, .business], "Why some ideas are remembered."),
        b("The Code Book", "Simon Singh", 410, [.technology, .history], "Secret writing from Mary, Queen of Scots to quantum."),
        b("Chip War", "Chris Miller", 460, [.technology, .history], "How semiconductors became a matter for governments."),
        b("The Alignment Problem", "Brian Christian", 480, [.technology, .society], "What goes wrong when machines learn from us."),
        b("Code", "Charles Petzold", 480, [.technology, .science], "A computer built up from flashlights and switches."),
        b("The Innovators", "Walter Isaacson", 560, [.technology, .history], "The groups of people who made the computer age."),
        b("Algorithms to Live By", "Brian Christian and Tom Griffiths", 370, [.data, .technology], "Computer science applied to everyday choices."),
        b("Weapons of Math Destruction", "Cathy O'Neil", 270, [.data, .society], "Models that are secret, wide and unfair.", vs: "Factfulness"),
        b("Factfulness", "Hans Rosling", 340, [.data, .society], "The world is doing better than most people guess.", vs: "Weapons of Math Destruction"),
        b("The Signal and the Noise", "Nate Silver", 530, [.data, .science], "Why most forecasts fail and some don't."),
        b("How to Lie with Statistics", "Darrell Huff", 140, [.data], "A short classic on misleading numbers."),
        b("Storytelling with Data", "Cole Nussbaumer Knaflic", 290, [.data, .design], "Charts that make one point clearly."),
        b("Invisible Women", "Caroline Criado Perez", 410, [.data, .society], "What happens when data leaves women out."),
        b("Thinking in Bets", "Annie Duke", 280, [.data, .mind], "A poker player on decisions and luck."),
        b("A Short History of Nearly Everything", "Bill Bryson", 540, [.science, .history], "The whole of science, told with jokes."),
        b("Cosmos", "Carl Sagan", 400, [.science, .philosophy], "The universe and our place in it."),
        b("The Immortal Life of Henrietta Lacks", "Rebecca Skloot", 380, [.science, .society], "The woman behind the cells used in every lab."),
        b("The Gene", "Siddhartha Mukherjee", 590, [.science, .history], "How heredity was worked out, with a family story."),
        b("Seven Brief Lessons on Physics", "Carlo Rovelli", 90, [.science, .philosophy], "Modern physics in under a hundred pages."),
        b("Being Mortal", "Atul Gawande", 280, [.science, .society], "A surgeon on ageing and what matters at the end."),
        b("Entangled Life", "Merlin Sheldrake", 350, [.nature, .science], "Fungi, and how they connect nearly everything."),
        b("Braiding Sweetgrass", "Robin Wall Kimmerer", 390, [.nature, .philosophy], "A Potawatomi botanist on plants and gratitude."),
        b("The Hidden Life of Trees", "Peter Wohlleben", 270, [.nature, .science], "A forester on how trees share and compete."),
        b("An Immense World", "Ed Yong", 450, [.nature, .science], "How other animals sense what we can't."),
        b("The Sixth Extinction", "Elizabeth Kolbert", 320, [.nature, .science], "Species disappearing now, and why."),
        b("A Walk in the Woods", "Bill Bryson", 280, [.nature, .memoir], "Two unfit friends try the Appalachian Trail."),
        b("Walden", "Henry David Thoreau", 320, [.nature, .philosophy], "Two years in a cabin by a pond."),
        b("Sapiens", "Yuval Noah Harari", 440, [.history, .society], "A fast, broad history of humans.", vs: "The Dawn of Everything"),
        b("The Dawn of Everything", "David Graeber and David Wengrow", 690, [.history, .society], "Early societies were more varied than we were told.", vs: "Sapiens"),
        b("Guns, Germs, and Steel", "Jared Diamond", 480, [.history, .science], "Geography as the reason some societies dominated."),
        b("The Warmth of Other Suns", "Isabel Wilkerson", 620, [.history, .society], "Three lives in the Great Migration."),
        b("The Boys in the Boat", "Daniel James Brown", 400, [.history, .body], "A rowing crew and the 1936 Olympics."),
        b("Team of Rivals", "Doris Kearns Goodwin", 750, [.history], "Lincoln and the opponents he put in his cabinet."),
        b("The Devil in the White City", "Erik Larson", 450, [.history], "The 1893 Chicago fair and a killer nearby."),
        b("Evicted", "Matthew Desmond", 420, [.society], "Eight Milwaukee families and their landlords."),
        b("The Death and Life of Great American Cities", "Jane Jacobs", 460, [.society, .design], "What makes a street feel alive."),
        b("Talking to Strangers", "Malcolm Gladwell", 390, [.society, .mind], "Why we misread people we don't know."),
        b("Meditations", "Marcus Aurelius", 250, [.philosophy], "Private notes from a Roman emperor.", vs: "At the Existentialist Cafe"),
        b("Man's Search for Meaning", "Viktor E. Frankl", 170, [.philosophy, .memoir], "A psychiatrist on surviving the camps. Heavy, and short."),
        b("At the Existentialist Cafe", "Sarah Bakewell", 440, [.philosophy, .history], "Sartre, de Beauvoir and friends, over drinks."),
        b("How to Live", "Sarah Bakewell", 400, [.philosophy, .history], "Montaigne's life in twenty answers."),
        b("Tao Te Ching", "Laozi", 120, [.philosophy], "Eighty-one short verses on not forcing things.", vs: "Can't Hurt Me"),
        b("The Practicing Stoic", "Ward Farnsworth", 290, [.philosophy, .habits], "Stoic ideas, organised by problem."),
        b("Bird by Bird", "Anne Lamott", 240, [.creativity, .memoir], "Writing, one small piece at a time."),
        b("On Writing", "Stephen King", 290, [.creativity, .memoir], "Half memoir, half blunt advice."),
        b("Steal Like an Artist", "Austin Kleon", 160, [.creativity], "A quick, illustrated push to make things."),
        b("The War of Art", "Steven Pressfield", 170, [.creativity, .habits], "On showing up when you don't want to.", vs: "Big Magic"),
        b("Big Magic", "Elizabeth Gilbert", 280, [.creativity], "A lighter approach to creative fear.", vs: "The War of Art"),
        b("On Photography", "Susan Sontag", 210, [.creativity, .society], "What taking pictures does to us."),
        b("Draft No. 4", "John McPhee", 190, [.creativity], "A master of nonfiction on structure."),
        b("Educated", "Tara Westover", 340, [.memoir], "From no schooling to Cambridge."),
        b("Born a Crime", "Trevor Noah", 290, [.memoir, .society], "Growing up mixed-race under apartheid. Funny."),
        b("Crying in H Mart", "Michelle Zauner", 240, [.memoir], "Food, family and grief."),
        b("Becoming", "Michelle Obama", 450, [.memoir, .society], "Chicago, Princeton and the White House."),
        b("Surely You're Joking, Mr. Feynman!", "Richard P. Feynman", 350, [.memoir, .science], "Stories from a curious physicist."),
        b("Open", "Andre Agassi", 390, [.memoir, .body], "A champion who hated tennis."),
        b("Project Hail Mary", "Andy Weir", 480, [.fiction, .science], "A lone astronaut works the problem."),
        b("The Left Hand of Darkness", "Ursula K. Le Guin", 300, [.fiction, .society], "An envoy on a world without fixed gender."),
        b("Klara and the Sun", "Kazuo Ishiguro", 300, [.fiction, .technology], "An artificial friend watches a family."),
        b("Tomorrow, and Tomorrow, and Tomorrow", "Gabrielle Zevin", 400, [.fiction, .creativity], "Two friends make video games for decades."),
        b("Pachinko", "Min Jin Lee", 490, [.fiction, .history], "Four generations of a Korean family in Japan."),
        b("The Overstory", "Richard Powers", 500, [.fiction, .nature], "Strangers brought together by trees."),
        b("Beloved", "Toni Morrison", 320, [.fiction, .history], "A mother haunted by slavery. Heavy."),
        b("The Alchemist", "Paulo Coelho", 200, [.fiction, .philosophy], "A shepherd goes looking for treasure."),
    ]
}

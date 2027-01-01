import Foundation

enum Topic: String, Codable, CaseIterable, Identifiable {
    case habits, mind, body, money, business, design, technology, data, science, nature, history, society, philosophy, creativity, memoir, fiction
    var id: String { rawValue }
    var label: String {
        switch self {
        case .habits: "Habits"
        case .mind: "Psychology"
        case .body: "Health"
        case .money: "Money"
        case .business: "Business"
        case .design: "Design"
        case .technology: "Technology"
        case .data: "Data"
        case .science: "Science"
        case .nature: "Nature"
        case .history: "History"
        case .society: "Society"
        case .philosophy: "Philosophy"
        case .creativity: "Creativity"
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

    /// The topics that go with each one, closest first.
    private static let kin: [Topic: [Topic]] = [
        .habits: [.mind, .body, .philosophy, .business], .mind: [.habits, .society, .science, .philosophy], .body: [.science, .habits, .mind, .nature],
        .money: [.business, .data, .society, .habits], .business: [.money, .technology, .mind, .design], .design: [.creativity, .technology, .mind, .data],
        .technology: [.data, .design, .science, .business], .data: [.technology, .science, .society, .design], .science: [.nature, .body, .technology, .data],
        .nature: [.science, .philosophy, .memoir, .history], .history: [.society, .memoir, .philosophy, .science], .society: [.history, .mind, .data, .philosophy],
        .philosophy: [.mind, .society, .habits, .history], .creativity: [.design, .memoir, .fiction, .philosophy], .memoir: [.history, .society, .creativity, .fiction],
        .fiction: [.creativity, .memoir, .history, .society],
    ]
    /// How well `b` goes with `a`, from 0 to 1.
    private static func bond(_ a: Topic, _ b: Topic) -> Double { kin[a]!.firstIndex(of: b).map { 1 - 0.2 * Double($0) } ?? 0 }

    /// The topics suggestions may use: the ones you checked, or all of them until you check some.
    private static func open(_ interests: [Topic], _ nonfiction: Bool) -> [Topic] {
        let all = Topic.allCases.filter { $0 != .fiction || !nonfiction }, mine = all.filter(interests.contains)
        return mine.isEmpty ? all : mine
    }
    /// Unread books from those topics alone. With only a few checked that can leave next to nothing,
    /// and then a book's main topic is the one that counts.
    private static func shelf(_ ok: [Topic], _ books: [CatalogBook]) -> [CatalogBook] {
        let main = books.filter { ok.contains($0.topics[0]) }, whole = main.filter { $0.topics.allSatisfy(ok.contains) }
        return whole.count >= 12 ? whole : main
    }

    /// The topics suggestions come from, three at most: the one you like most, and the two that go with it best.
    /// When several are tied for first, each `page` starts from the next one. Never one you left unchecked.
    static func closest(_ t: Taste, interests: [Topic], nonfiction: Bool, page: Int = 0) -> [Topic] {
        let ok = open(interests, nonfiction), liked = ok.filter { (t.score[$0] ?? 0) > 0 }
        guard let top = liked.map({ t.score[$0]! }).max() else { return [] }
        let tied = liked.filter { t.score[$0]! > top - 0.01 }, lead = tied[page % tied.count]
        func pull(_ x: Topic) -> Double { max(t.score[x] ?? 0, 0.1) * (0.2 + bond(lead, x)) }
        func best(_ from: [Topic]) -> [Topic] { from.filter { $0 != lead }.sorted { pull($0) > pull($1) } }
        let mine = Array(best(liked).prefix(2)), room = 2 - mine.count
        guard room > 0 else { return [lead] + mine }
        // Before you've checked any, neighbors fill in, a different pair on each page. Never ones you've disliked.
        let others = best(ok.filter { !liked.contains($0) && (t.score[$0] ?? 0) >= 0 && bond(lead, $0) > 0 })
        return [lead] + mine + (0..<min(room, others.count)).map { others[(page * room + $0) % others.count] }
    }

    /// More of what you like. Every book comes from three related topics at most, and the ones that match best come first.
    /// `page` steps to the next set.
    static func similar(interests: [Topic], books: [Book], passed: [String], nonfiction: Bool, today: String, page: Int = 0, count: Int = 3) -> [BookPick] {
        let t = taste(interests: interests, books: books, passed: passed, today: today), ok = open(interests, nonfiction), pool = shelf(ok, unread(books, passed, nonfiction))
        func liked(_ x: Topic) -> Double { t.score[x] ?? 0 }
        var shown: Set<String> = [], picks: [CatalogBook] = []
        // Goes through the earlier pages too, so nothing comes up twice before everything that fits has.
        for p in 0...page {
            let near = closest(t, interests: interests, nonfiction: nonfiction, page: p)
            guard let lead = near.first else { return [] }
            let fits = pool.filter { b in near.contains(b.topics[0]) && b.topics.allSatisfy { near.contains($0) || !ok.contains($0) } && b.topics.contains { liked($0) > 0 } && b.topics.allSatisfy { liked($0) >= -0.5 } }
            var left = fits.filter { !shown.contains($0.id) }
            if left.count < min(count, fits.count) { shown.subtract(fits.map(\.id)); left = fits }
            picks = []
            while picks.count < count, !left.isEmpty {
                // A little variety: each book already picked from a topic makes the next one from it count for less.
                func value(_ b: CatalogBook) -> Double {
                    var v = liked(b.topics[0]) * (b.topics[0] == lead ? 1.5 : 1)
                    if b.topics.count > 1 { v += 0.6 * liked(b.topics[1]) }
                    return v * pow(0.8, Double(picks.filter { $0.topics[0] == b.topics[0] }.count))
                }
                // Equal matches keep the order of the list, which starts with the best known.
                var best = 0, top = -Double.infinity
                for (n, b) in left.enumerated() { let v = value(b); if v > top { (best, top) = (n, v) } }
                picks.append(left.remove(at: best))
            }
            shown.formUnion(picks.map(\.id))
        }
        return picks.map { b in
            let best = b.topics.filter(ok.contains).max { liked($0) < liked($1) } ?? b.topics[0], chosen = b.topics.filter(interests.contains).map { $0.label.lowercased() }
            return BookPick(book: b, why: t.because[best].map { "Because you read \($0.0)" } ?? "You chose \(chosen.isEmpty ? best.label.lowercased() : chosen.joined(separator: " and "))")
        }
    }

    /// Something different, still from topics you checked: the ones furthest from what "More like mine" is showing.
    /// The other side of books you've read comes first. Topics you've disliked stay out.
    static func contrasting(interests: [Topic], books: [Book], passed: [String], nonfiction: Bool, today: String, page: Int = 0, count: Int = 2) -> [BookPick] {
        let t = taste(interests: interests, books: books, passed: passed, today: today), near = closest(t, interests: interests, nonfiction: nonfiction)
        let pool = shelf(open(interests, nonfiction), unread(books, passed, nonfiction)).filter { $0.topics.allSatisfy { (t.score[$0] ?? 0) >= -0.5 } }
        let recent = books.filter { $0.rating != -1 }.sorted { ($0.finishedOn ?? "9999") > ($1.finishedOn ?? "9999") }
        var out: [BookPick] = []
        for b in recent {
            if let c = find(b.title)?.counter, let other = pool.first(where: { $0.title == c }), !out.contains(where: { $0.book == other }) {
                out.append(.init(book: other, why: "A different view from \(b.title)"))
            }
        }
        let rest = pool.filter { b in !out.contains { $0.book == b } }
        var away = rest.filter { Set($0.topics).isDisjoint(with: near) }
        // With three topics or fewer there's nothing further away, so it's whatever the other list doesn't start with.
        if away.isEmpty {
            let same = Set(similar(interests: interests, books: books, passed: passed, nonfiction: nonfiction, today: today).map(\.id)), others = rest.filter { !same.contains($0.id) }
            away = others.filter { $0.topics[0] != near.first }
            if away.count < count { away = others }
        }
        let far = Dictionary(uniqueKeysWithValues: Topic.allCases.map { x in (x, near.reduce(0) { $0 + bond($1, x) }) })
        let fresh = away.enumerated().sorted { a, b in
            let x = far[a.element.topics[0]]!, y = far[b.element.topics[0]]!
            return x == y ? a.offset < b.offset : x < y
        }.map(\.element)
        out += spread(fresh, page: 0, count: fresh.count).map { .init(book: $0, why: $0.topics[0].label) }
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
        b("Atomic Habits", "James Clear", 320, [.habits, .mind], "Small changes, and how to make them stick. Clear's four rules are to make a habit obvious, attractive, easy and satisfying.", vs: "Four Thousand Weeks"),
        b("Four Thousand Weeks", "Oliver Burkeman", 290, [.philosophy, .habits], "Life is short, so stop trying to get everything done. The title is roughly how long an eighty-year life lasts, and the advice starts from that limit.", vs: "Deep Work"),
        b("Deep Work", "Cal Newport", 300, [.habits, .business], "The case for long stretches without distraction. Newport explains why focus is valuable and gives rules for protecting it from email and social media.", vs: "How to Do Nothing"),
        b("The Power of Habit", "Charles Duhigg", 380, [.habits, .mind], "How cues and rewards drive what people and companies do. Duhigg breaks habits into a loop you can study and change, with stories from sports, business and the civil rights movement."),
        b("Tiny Habits", "BJ Fogg", 320, [.habits, .mind], "Start so small that motivation doesn't matter. Fogg, a Stanford behavior scientist, shows how to attach a small action to something you already do and celebrate it."),
        b("How to Do Nothing", "Jenny Odell", 240, [.society, .nature], "Taking attention back from apps and spending it on places. Odell, an artist, draws on birdwatching, local history and art to argue for paying attention to where you are.", vs: "Deep Work"),
        b("Essentialism", "Greg McKeown", 270, [.habits, .business], "Doing fewer things, better. McKeown shows how to find the few things that matter and say no to the rest without guilt.", vs: "Range"),
        b("Can't Hurt Me", "David Goggins", 360, [.memoir, .body], "A hard childhood, the SEALs and ultramarathons. Each chapter ends with a challenge for the reader, built around pushing past the point where you'd normally quit. Harsh in tone.", vs: "Rest"),
        b("Rest", "Alex Soojung-Kim Pang", 320, [.habits, .science], "Why time off is part of good work. Pang looks at the naps, walks and short working days of well-known scientists and writers, alongside research on recovery.", vs: "Grit"),
        b("Thinking, Fast and Slow", "Daniel Kahneman", 500, [.mind, .data], "Two ways the mind works and the errors each makes. Kahneman, who won a Nobel Prize in economics, walks through decades of experiments on judgment and choice."),
        b("Grit", "Angela Duckworth", 340, [.mind, .habits], "Passion and persistence over talent. Duckworth studied cadets, spelling bee finalists and teachers to see who keeps going and why.", vs: "Range"),
        b("Range", "David Epstein", 350, [.mind, .business], "Why generalists do well in a specialised world. Epstein uses athletes, musicians and inventors to show that trying many things first can pay off later.", vs: "Grit"),
        b("Mindset", "Carol S. Dweck", 300, [.mind], "Believing ability can grow changes how you learn. Dweck applies the idea to school, sports, work and relationships, drawing on her own research."),
        b("Quiet", "Susan Cain", 350, [.mind, .society], "What introverts bring, and what loud workplaces miss. Cain mixes research with profiles and gives practical advice for introverts at school, at work and in relationships."),
        b("Flow", "Mihaly Csikszentmihalyi", 330, [.mind, .creativity], "The state where a task absorbs you completely. Csikszentmihalyi interviewed artists, athletes and workers about when they felt best, and explains what those moments shared."),
        b("The Happiness Hypothesis", "Jonathan Haidt", 300, [.mind, .philosophy], "Old wisdom tested against modern psychology. Haidt takes ten ideas from ancient thinkers and checks which ones hold up in research."),
        b("Influence", "Robert B. Cialdini", 330, [.mind, .business], "Six ways people get talked into things. Cialdini spent time training with salespeople and fundraisers to see how techniques like scarcity and social proof work."),
        b("Breath", "James Nestor", 300, [.body, .science], "A reporter tries out the ways people breathe. Nestor joins lab studies, visits ancient sites and learns breathing methods, with exercises at the end."),
        b("Born to Run", "Christopher McDougall", 300, [.body, .memoir], "Long-distance runners in Mexico's Copper Canyon. McDougall goes looking for the Tarahumara, asks why his own feet hurt and ends up in a fifty-mile race.", vs: "Exercised"),
        b("Exercised", "Daniel Lieberman", 440, [.body, .science], "An anthropologist on why we avoid exercise and need it. Lieberman uses fossils, hunter-gatherers and lab work to sort out myths about sitting, sleep, strength and running.", vs: "Born to Run"),
        b("Endure", "Alex Hutchinson", 320, [.body, .science], "Where the limits of endurance come from. Hutchinson, a former national-level runner, covers pain, heat, thirst and oxygen and how much the brain decides."),
        b("What I Talk About When I Talk About Running", "Haruki Murakami", 190, [.memoir, .body], "A novelist on running, writing and getting older. It follows his training for the New York City Marathon and how running supports his writing."),
        b("In Defense of Food", "Michael Pollan", 240, [.body, .society], "Eat food, not too much, mostly plants. Pollan argues that focusing on nutrients has made us worse eaters, and offers simple rules instead."),
        b("Peak", "Anders Ericsson and Robert Pool", 330, [.mind, .body], "How deliberate practice builds expertise. Ericsson, who spent his career studying experts, explains what makes practice work and why hours alone don't.", vs: "Range"),
        b("The Psychology of Money", "Morgan Housel", 250, [.money, .mind], "Short pieces on how people behave with money. Housel argues that patience, luck and knowing what is enough matter more than being clever."),
        b("I Will Teach You to Be Rich", "Ramit Sethi", 350, [.money], "Accounts, automation and first investments, step by step. It's a six-week program covering credit cards, saving and investing, written for people in their twenties and thirties.", vs: "Your Money or Your Life"),
        b("Your Money or Your Life", "Vicki Robin and Joe Dominguez", 380, [.money, .philosophy], "Counting what you buy in hours of your life. The authors lay out nine steps for tracking spending, cutting what doesn't matter and reaching financial independence.", vs: "I Will Teach You to Be Rich"),
        b("A Random Walk Down Wall Street", "Burton G. Malkiel", 430, [.money, .data], "The long case for index funds. Malkiel covers bubbles, stock-picking methods and why few professionals beat the market for long.", vs: "The Big Short"),
        b("The Big Short", "Michael Lewis", 290, [.money, .history], "The few who bet against housing in 2008. Lewis explains the mortgage bonds behind the crash through the odd characters who saw it coming."),
        b("Poor Economics", "Abhijit V. Banerjee and Esther Duflo", 320, [.society, .data], "What experiments show about living on very little. The authors, who later won a Nobel Prize, look at food, health, school and saving from the point of view of poor families."),
        b("Good Strategy Bad Strategy", "Richard Rumelt", 320, [.business], "Telling a real plan from a list of goals. Rumelt says good strategy has a diagnosis, a guiding policy and coordinated actions, and shows it with real cases."),
        b("The Lean Startup", "Eric Ries", 330, [.business, .technology], "Test ideas early and cheaply. Ries describes building a small version, measuring what people do and deciding whether to change course.", vs: "Zero to One"),
        b("Zero to One", "Peter Thiel", 210, [.business, .technology], "An argument for building what nobody else has. It grew out of a class Thiel taught at Stanford, and covers monopoly, secrets and founding teams.", vs: "The Lean Startup"),
        b("Shoe Dog", "Phil Knight", 390, [.memoir, .business], "The shaky early years of Nike. Knight starts by selling Japanese running shoes from his car and spends years one bad month away from bankruptcy."),
        b("Creativity, Inc.", "Ed Catmull", 370, [.business, .creativity], "Running Pixar without crushing the ideas. Catmull describes honest feedback meetings, learning from failure and what went wrong along the way at the studio."),
        b("Bad Blood", "John Carreyrou", 340, [.business, .technology], "How Theranos fooled nearly everyone. Carreyrou, the reporter who broke the story, follows the blood-testing startup from its first promises to its collapse."),
        b("The Making of a Manager", "Julie Zhuo", 290, [.business], "What changes when the job is other people's work. Zhuo became a manager at Facebook at 25, and covers feedback, meetings, hiring and self-doubt."),
        b("Inspired", "Marty Cagan", 370, [.business, .design], "How strong product teams decide what to build. Cagan covers the roles on a product team, how to test ideas before building and why many companies get this wrong."),
        b("Never Split the Difference", "Chris Voss", 290, [.business, .mind], "Negotiation from a former FBI negotiator. Voss teaches techniques such as mirroring, labeling emotions and asking calibrated questions, each tied to a real case.", vs: "Getting to Yes"),
        b("Getting to Yes", "Roger Fisher and William Ury", 240, [.business], "Negotiating over interests instead of positions. It comes from the Harvard Negotiation Project and covers separating people from the problem and knowing your alternatives.", vs: "Never Split the Difference"),
        b("The Design of Everyday Things", "Don Norman", 370, [.design, .mind], "Why doors, stoves and apps confuse people. Norman explains ideas such as affordances, feedback and mapping that designers still use every day."),
        b("Don't Make Me Think", "Steve Krug", 210, [.design, .technology], "Short, practical advice on usable sites. Krug covers navigation, scanning and cheap usability tests, with plenty of pictures and jokes."),
        b("Laws of Simplicity", "John Maeda", 120, [.design, .technology], "Ten principles for making things simpler. Maeda, a designer and computer scientist, keeps the book itself to about a hundred pages."),
        b("Mismatch", "Kat Holmes", 180, [.design, .society], "How design leaves people out, and how to fix it. Holmes draws on her work at Microsoft to show how solving for one excluded person can help many others."),
        b("Ruined by Design", "Mike Monteiro", 220, [.design, .society], "Designers are responsible for what they ship. Monteiro uses examples from the tech industry and calls for a code of ethics like those in medicine and law."),
        b("Made to Stick", "Chip Heath and Dan Heath", 320, [.creativity, .business], "Why some ideas are remembered. The brothers look at urban legends, ads and lessons to find six traits that memorable ideas share."),
        b("The Code Book", "Simon Singh", 410, [.technology, .history], "Secret writing from Mary, Queen of Scots to quantum. Singh explains how each cipher works, how it was broken and who did it, including the Enigma machine."),
        b("Chip War", "Chris Miller", 460, [.technology, .history], "How semiconductors became a matter for governments. Miller follows the industry from Silicon Valley to Taiwan and shows how much depends on a few companies."),
        b("The Alignment Problem", "Brian Christian", 480, [.technology, .society], "What goes wrong when machines learn from us. Christian interviews researchers about bias, rewards and the difficulty of telling a system what we want."),
        b("Code", "Charles Petzold", 480, [.technology, .science], "A computer built up from flashlights and switches. Petzold adds one idea at a time, from Morse code to logic gates, until you understand a working processor."),
        b("The Innovators", "Walter Isaacson", 560, [.technology, .history], "The groups of people who made the computer age. Isaacson runs from Ada Lovelace to the web and stresses collaboration over lone genius."),
        b("Algorithms to Live By", "Brian Christian and Tom Griffiths", 370, [.data, .technology], "Computer science applied to everyday choices. Topics include when to stop looking for an apartment, how to sort your things and when to try something new."),
        b("Weapons of Math Destruction", "Cathy O'Neil", 270, [.data, .society], "Models that are secret, wide and unfair. O'Neil, a former Wall Street analyst, looks at scoring systems in lending, policing, hiring and schools.", vs: "Factfulness"),
        b("Factfulness", "Hans Rosling", 340, [.data, .society], "The world is doing better than most people guess. Rosling explains ten instincts that distort how we see the world and uses data to correct them.", vs: "Weapons of Math Destruction"),
        b("The Signal and the Noise", "Nate Silver", 530, [.data, .science], "Why most forecasts fail and some don't. Silver looks at weather, poker, baseball, elections and earthquakes to show how good forecasters think."),
        b("How to Lie with Statistics", "Darrell Huff", 140, [.data], "A short classic on misleading numbers. Huff covers biased samples, skewed averages and stretched graphs with short examples and cartoons."),
        b("Storytelling with Data", "Cole Nussbaumer Knaflic", 290, [.data, .design], "Charts that make one point clearly. Knaflic shows how to choose a chart, cut clutter and direct attention, with before-and-after examples."),
        b("Invisible Women", "Caroline Criado Perez", 410, [.data, .society], "What happens when data leaves women out. Criado Perez covers medicine, transport, offices and disaster relief, and what the missing numbers cost."),
        b("A Short History of Nearly Everything", "Bill Bryson", 540, [.science, .history], "The whole of science, told with jokes. Bryson goes from the big bang to early humans and includes the feuds and accidents behind the discoveries."),
        b("Cosmos", "Carl Sagan", 400, [.science, .philosophy], "The universe and our place in it. Sagan moves between astronomy, history and biology in the companion to his television series."),
        b("The Immortal Life of Henrietta Lacks", "Rebecca Skloot", 380, [.science, .society], "The woman behind the cells used in every lab. Skloot spent years with the Lacks family, who were never asked about the cells or paid for them."),
        b("The Gene", "Siddhartha Mukherjee", 590, [.science, .history], "How heredity was worked out, with a family story. Mukherjee covers Mendel, eugenics, the double helix and gene editing, and the illness in his own family."),
        b("Seven Brief Lessons on Physics", "Carlo Rovelli", 90, [.science, .philosophy], "Modern physics in under a hundred pages. The lessons cover relativity, quantum mechanics, particles, black holes and where we fit in."),
        b("Being Mortal", "Atul Gawande", 280, [.science, .society], "A surgeon on ageing and what matters at the end. Gawande visits nursing homes and hospice patients and writes about his own father's illness."),
        b("Entangled Life", "Merlin Sheldrake", 350, [.nature, .science], "Fungi, and how they connect nearly everything. Sheldrake covers truffles, yeast, psychedelics and the underground networks that link plants."),
        b("Braiding Sweetgrass", "Robin Wall Kimmerer", 390, [.nature, .philosophy], "A Potawatomi botanist on plants and gratitude. Kimmerer's essays move between science, Indigenous teaching and her life as a mother and teacher."),
        b("The Hidden Life of Trees", "Peter Wohlleben", 270, [.nature, .science], "A forester on how trees share and compete. Wohlleben draws on decades in a German forest, though some scientists find his language too human."),
        b("An Immense World", "Ed Yong", 450, [.nature, .science], "How other animals sense what we can't. Yong covers smell, echoes, heat, magnetic fields and electric signals, one sense at a time."),
        b("The Sixth Extinction", "Elizabeth Kolbert", 320, [.nature, .science], "Species disappearing now, and why. Kolbert travels to rainforests, reefs and caves with scientists, and won a Pulitzer Prize for it."),
        b("A Walk in the Woods", "Bill Bryson", 280, [.nature, .memoir], "Two unfit friends try the Appalachian Trail. Bryson mixes their mishaps with the history of the trail and the forests around it."),
        b("Walden", "Henry David Thoreau", 320, [.nature, .philosophy], "Two years in a cabin by a pond. Thoreau writes about work, reading, solitude and the seasons, and how little he found he needed."),
        b("Sapiens", "Yuval Noah Harari", 440, [.history, .society], "A fast, broad history of humans. Harari argues that shared stories, such as money, nations and religion, let strangers work together at scale.", vs: "The Dawn of Everything"),
        b("The Dawn of Everything", "David Graeber and David Wengrow", 690, [.history, .society], "Early societies were more varied than we were told. An anthropologist and an archaeologist use recent finds to question the usual story of farming, cities and rulers.", vs: "Sapiens"),
        b("Guns, Germs, and Steel", "Jared Diamond", 480, [.history, .science], "Geography as the reason some societies dominated. Diamond looks at crops, animals and disease, and his conclusions are still argued over."),
        b("The Warmth of Other Suns", "Isabel Wilkerson", 620, [.history, .society], "Three lives in the Great Migration. Wilkerson interviewed more than a thousand people who left the South for the North and West."),
        b("The Boys in the Boat", "Daniel James Brown", 400, [.history, .body], "A rowing crew and the 1936 Olympics. It centers on Joe Rantz, who was left to fend for himself as a boy, and his University of Washington crew."),
        b("Team of Rivals", "Doris Kearns Goodwin", 750, [.history], "Lincoln and the opponents he put in his cabinet. Goodwin shows how he managed their egos and talents through the Civil War."),
        b("The Devil in the White City", "Erik Larson", 450, [.history], "The 1893 Chicago fair and a killer nearby. Larson alternates between the architect who built the fair and H. H. Holmes, who preyed on its visitors."),
        b("Evicted", "Matthew Desmond", 420, [.society], "Eight Milwaukee families and their landlords. Desmond lived among the people he wrote about and won a Pulitzer Prize for the book."),
        b("The Death and Life of Great American Cities", "Jane Jacobs", 460, [.society, .design], "What makes a street feel alive. Jacobs defends short blocks, mixed uses and old buildings against the planners of her day."),
        b("Talking to Strangers", "Malcolm Gladwell", 390, [.society, .mind], "Why we misread people we don't know. Gladwell looks at spies, fraud and a fatal traffic stop to ask why our instincts mislead us."),
        b("Meditations", "Marcus Aurelius", 250, [.philosophy], "Private notes from a Roman emperor. He wrote them to himself on duty, anger, death and keeping perspective, and probably never meant to publish them.", vs: "At the Existentialist Cafe"),
        b("Man's Search for Meaning", "Viktor E. Frankl", 170, [.philosophy, .memoir], "A psychiatrist on surviving the camps. The second half introduces logotherapy, his idea that people are driven by a search for purpose. Heavy, and short."),
        b("At the Existentialist Cafe", "Sarah Bakewell", 440, [.philosophy, .history], "Sartre, de Beauvoir and friends, over drinks. Bakewell follows their ideas and friendships through war, politics and falling out."),
        b("How to Live", "Sarah Bakewell", 400, [.philosophy, .history], "Montaigne's life in twenty answers. Each chapter takes one of his answers, such as paying attention or questioning everything, and tells part of his story."),
        b("Tao Te Ching", "Laozi", 120, [.philosophy], "Eighty-one short verses on not forcing things. It's the founding text of Taoism, and translations differ a lot, so it's worth comparing a few.", vs: "Can't Hurt Me"),
        b("The Practicing Stoic", "Ward Farnsworth", 290, [.philosophy, .habits], "Stoic ideas, organised by problem. He quotes Seneca, Epictetus and others on topics such as desire, fear and judgment, and explains them in plain language."),
        b("Bird by Bird", "Anne Lamott", 240, [.creativity, .memoir], "Writing, one small piece at a time. Lamott covers bad first drafts, perfectionism and jealousy, along with her own life as a writer."),
        b("On Writing", "Stephen King", 290, [.creativity, .memoir], "Half memoir, half blunt advice. King covers his early rejections, the accident that nearly killed him and the tools he thinks writers need."),
        b("Steal Like an Artist", "Austin Kleon", 160, [.creativity], "A quick, illustrated push to make things. Kleon's ten ideas include collecting influences, making things by hand and keeping a day job."),
        b("The War of Art", "Steven Pressfield", 170, [.creativity, .habits], "On showing up when you don't want to. Pressfield calls the force that stops you Resistance, and argues for treating creative work like a job.", vs: "Big Magic"),
        b("Big Magic", "Elizabeth Gilbert", 280, [.creativity], "A lighter approach to creative fear. Gilbert encourages curiosity over passion and suggests not asking your art to pay the bills.", vs: "The War of Art"),
        b("On Photography", "Susan Sontag", 210, [.creativity, .society], "What taking pictures does to us. These six essays from the 1970s ask how cameras changed the way we see beauty, suffering and travel."),
        b("Draft No. 4", "John McPhee", 190, [.creativity], "A master of nonfiction on structure. McPhee explains how he organizes, drafts and revises, with stories from his years at The New Yorker."),
        b("Educated", "Tara Westover", 340, [.memoir], "From no schooling to Cambridge. Westover grew up with survivalist parents in Idaho and first entered a classroom at seventeen."),
        b("Born a Crime", "Trevor Noah", 290, [.memoir, .society], "Growing up mixed-race under apartheid. Noah's birth was illegal under South African law, and his mother is at the heart of the book. Funny."),
        b("Crying in H Mart", "Michelle Zauner", 240, [.memoir], "Food, family and grief. Zauner, who leads the band Japanese Breakfast, writes about losing her mother and holding on to Korean cooking."),
        b("Becoming", "Michelle Obama", 450, [.memoir, .society], "Chicago, Princeton and the White House. Obama writes about her family, her career as a lawyer and the strains of public life."),
        b("Surely You're Joking, Mr. Feynman!", "Richard P. Feynman", 350, [.memoir, .science], "Stories from a curious physicist. He cracks safes at Los Alamos, plays drums in Brazil and wins a Nobel Prize along the way."),
        b("Project Hail Mary", "Andy Weir", 480, [.fiction, .science], "A lone astronaut works the problem. He wakes up with no memory and has to work out why he's there and how to save the Earth."),
        b("The Left Hand of Darkness", "Ursula K. Le Guin", 300, [.fiction, .society], "An envoy on a world without fixed gender. He must win trust in a frozen country full of politics, and depends on one exiled minister."),
        b("Klara and the Sun", "Kazuo Ishiguro", 300, [.fiction, .technology], "An artificial friend watches a family. Klara narrates, and her simple view of the world slowly reveals what the family is afraid of."),
        b("Tomorrow, and Tomorrow, and Tomorrow", "Gabrielle Zevin", 400, [.fiction, .creativity], "Two friends make video games for decades. They meet as children in a hospital, and the story covers success, resentment, disability and love."),
        b("Pachinko", "Min Jin Lee", 490, [.fiction, .history], "Four generations of a Korean family in Japan. It starts with an unplanned pregnancy in a fishing village and follows the family through discrimination and war."),
        b("The Overstory", "Richard Powers", 500, [.fiction, .nature], "Strangers brought together by trees. Nine people with separate lives are drawn into the fight to save old forests, and it won a Pulitzer Prize."),
        b("Beloved", "Toni Morrison", 320, [.fiction, .history], "A mother haunted by slavery. Sethe escaped to Ohio, but the past returns to her house in the form of a young woman. Heavy."),
        b("The Alchemist", "Paulo Coelho", 200, [.fiction, .philosophy], "A shepherd goes looking for treasure. Santiago travels from Spain to Egypt and learns from the people he meets on the way."),
        b("The 7 Habits of Highly Effective People", "Stephen R. Covey", 380, [.habits, .business], "Working from principles, and putting first things first. Covey moves from managing yourself to working with others, with exercises for each habit."),
        b("Digital Minimalism", "Cal Newport", 300, [.habits, .technology], "Keep the few apps that help and drop the rest. Newport suggests a thirty-day break from optional apps, then adding back only what earns its place."),
        b("Make Time", "Jake Knapp and John Zeratsky", 300, [.habits, .design], "Pick one highlight a day and protect it. Two former Google designers offer dozens of small tactics for focus and energy to try and keep or drop."),
        b("Getting Things Done", "David Allen", 350, [.habits, .business], "A full system for getting tasks out of your head. Allen's method has you collect everything in one place, decide the next action and review it weekly."),
        b("The Checklist Manifesto", "Atul Gawande", 220, [.habits, .science], "How simple lists prevent expert mistakes. Gawande learns from pilots and builders, then helps test a surgical checklist that saved lives."),
        b("Good Habits, Bad Habits", "Wendy Wood", 320, [.habits, .mind], "A researcher on why willpower is overrated. Wood shows how context and repetition drive nearly half of what we do each day."),
        b("Slow Productivity", "Cal Newport", 250, [.habits, .business], "Do fewer things, at a natural pace. Newport looks at how writers and scientists of the past worked, and applies it to office jobs."),
        b("Better Than Before", "Gretchen Rubin", 320, [.habits, .mind], "Habits that suit your temperament. Rubin sorts people into four tendencies based on how they respond to expectations."),
        b("How to Change", "Katy Milkman", 270, [.habits, .mind], "Matching the fix to what's holding you back. Milkman, a behavioral scientist, covers procrastination, forgetting, laziness and lack of confidence one at a time."),
        b("How to Break Up with Your Phone", "Catherine Price", 180, [.habits, .technology], "A thirty-day plan for using it less. The first half explains how apps hold your attention, and the second gives a task for each day."),
        b("Stumbling on Happiness", "Daniel Gilbert", 310, [.mind, .science], "Why we guess wrong about what will make us happy. Gilbert, a Harvard psychologist, uses experiments and jokes to show how imagination misleads us."),
        b("Man and His Symbols", "Carl G. Jung", 410, [.mind, .philosophy], "Jung's introduction to dreams, for general readers. Four of his colleagues wrote the other sections, and it's full of art and photographs."),
        b("The Man Who Mistook His Wife for a Hat", "Oliver Sacks", 250, [.mind, .science], "A neurologist's most unusual patients. Sacks treats each case as a story about a person, covering lost memory, phantom limbs and unusual gifts."),
        b("Emotional Intelligence", "Daniel Goleman", 350, [.mind, .business], "The case for skills beyond IQ. Goleman looks at self-awareness, self-control and empathy at school, at work and at home."),
        b("Attached", "Amir Levine and Rachel Heller", 290, [.mind], "Attachment styles in adult relationships. The authors describe anxious, avoidant and secure patterns, with quizzes and advice for each."),
        b("Maybe You Should Talk to Someone", "Lori Gottlieb", 420, [.mind, .memoir], "A therapist, her patients and her own therapist. Gottlieb starts seeing a therapist after a breakup while treating four people with very different troubles."),
        b("Moonwalking with Einstein", "Joshua Foer", 310, [.mind, .memoir], "A reporter trains for the US memory championship. Foer learns the ancient memory palace technique and explores what memory means when phones remember for us."),
        b("Think Again", "Adam Grant", 310, [.mind, .business], "The value of changing your mind. Grant suggests thinking like a scientist, and shows how to argue well and help others reconsider."),
        b("Noise", "Daniel Kahneman, Olivier Sibony and Cass R. Sunstein", 460, [.mind, .data], "Why judgments vary when they shouldn't. The authors look at judges, doctors and insurers, and suggest ways to make decisions more consistent."),
        b("Behave", "Robert M. Sapolsky", 790, [.mind, .science], "The biology behind our best and worst acts. Sapolsky works backward from a single act, from the second before it to millions of years of evolution."),
        b("The Paradox of Choice", "Barry Schwartz", 280, [.mind, .society], "Why more options can leave us less happy. Schwartz separates people who want the best from those who settle for good enough, and suggests limits."),
        b("Spark", "John J. Ratey", 290, [.body, .mind], "What exercise does for the brain. Ratey, a psychiatrist, covers learning, stress, anxiety, attention and aging, starting with a school in Illinois."),
        b("Outlive", "Peter Attia", 490, [.body, .science], "A doctor's long plan for healthier later years. Attia covers heart disease, cancer, exercise, sleep and emotional health, with exercise at the center."),
        b("The Omnivore's Dilemma", "Michael Pollan", 450, [.body, .nature], "Four meals, traced back to where they began. Pollan follows corn, organic farming, a small pasture farm and a dinner he hunted and gathered himself."),
        b("Salt, Fat, Acid, Heat", "Samin Nosrat", 470, [.body, .creativity], "Four things that make home cooking good. Nosrat teaches how each one works first, then gives recipes that let you practice without measuring."),
        b("Gut", "Giulia Enders", 270, [.body, .science], "A cheerful tour of digestion. Enders, a German doctor, covers digestion, gut bacteria and even how to sit, with drawings by her sister."),
        b("The Body", "Bill Bryson", 450, [.body, .science], "A head-to-toe guide, full of odd facts. Bryson covers skin, brain, heart, sleep and disease, and the people who worked out how each one functions."),
        b("Burn", "Herman Pontzer", 370, [.body, .science], "How the body spends calories, from field research. Pontzer's work with the Hadza of Tanzania suggests that exercise changes daily energy use less than we think."),
        b("Good to Go", "Christie Aschwanden", 300, [.body, .science], "Which recovery methods have evidence behind them. Aschwanden, a science journalist and former racer, tests ice baths, massage, sports drinks and sleep."),
        b("Built to Move", "Kelly Starrett and Juliet Starrett", 330, [.body, .habits], "Ten everyday checks for moving well. The tests cover balance, getting off the floor, walking and sleep, with simple ways to improve each."),
        b("How Bad Do You Want It?", "Matt Fitzgerald", 290, [.body, .mind], "Racing stories about the mental side of endurance. Each chapter tells one race, then uses research to explain how the athlete coped."),
        b("The Sports Gene", "David Epstein", 350, [.body, .science], "How much of athletic ability is inherited. Epstein looks at sprinters, high jumpers and sled dogs to sort out talent from training."),
        b("Ultra-Processed People", "Chris van Tulleken", 370, [.body, .society], "What industrial food is, and a month of eating it. Van Tulleken, a doctor, covers the chemistry, the companies and what the food did to his own body."),
        b("The Simple Path to Wealth", "JL Collins", 290, [.money], "Index funds, explained in letters to a daughter. Collins argues for spending less than you earn, avoiding debt and holding one broad fund for decades."),
        b("The Little Book of Common Sense Investing", "John C. Bogle", 300, [.money, .data], "The founder of Vanguard on low-cost index funds. Bogle uses decades of returns to show how fees and trading eat into what investors keep."),
        b("The Millionaire Next Door", "Thomas J. Stanley and William D. Danko", 270, [.money, .society], "Who has money, and how little it shows. The authors surveyed wealthy Americans and found that many lived modestly and budgeted carefully."),
        b("The Intelligent Investor", "Benjamin Graham", 620, [.money, .business], "The classic on value investing. Graham, who taught Warren Buffett, explains margin of safety and how to handle a moody market. Dense."),
        b("Die with Zero", "Bill Perkins", 240, [.money, .philosophy], "Spend on experiences while you can enjoy them. Perkins argues for planning experiences by age, since health and time run out before money does for many."),
        b("Broke Millennial", "Erin Lowry", 280, [.money], "First steps with debt, credit and talking about money. Lowry covers budgeting, student loans, credit scores and splitting costs in a conversational tone."),
        b("The Richest Man in Babylon", "George S. Clason", 160, [.money], "Saving advice told as old parables. Its best-known rule is to pay yourself first by keeping a tenth of what you earn."),
        b("Liar's Poker", "Michael Lewis", 310, [.money, .memoir], "A young trader at Salomon Brothers in the 1980s. Lewis was fresh out of school when he saw the greed and pranks of the bond-trading floor."),
        b("Flash Boys", "Michael Lewis", 290, [.money, .technology], "High-speed trading, and the people who fought it. Lewis follows a group of Wall Street outsiders who built their own exchange to make trading fairer."),
        b("When Genius Failed", "Roger Lowenstein", 290, [.money, .history], "The hedge fund that nearly took down Wall Street. Long-Term Capital Management had Nobel Prize winners and huge debts, and came apart in 1998."),
        b("Debt: The First 5,000 Years", "David Graeber", 540, [.money, .history], "An anthropologist on what owing has meant. Graeber questions the story that money began with barter, and links debt to morality and violence."),
        b("Misbehaving", "Richard H. Thaler", 430, [.money, .mind], "How behavioral economics won its argument. Thaler tells it as a personal story, with odd examples from game shows, football drafts and taxi drivers."),
        b("Freakonomics", "Steven D. Levitt and Stephen J. Dubner", 320, [.money, .data], "An economist asks strange questions. Topics include cheating teachers, real estate agents, baby names and how drug gangs are organized. Some answers are disputed."),
        b("Nudge", "Richard H. Thaler and Cass R. Sunstein", 310, [.money, .society], "How the way choices are set up steers us. The authors look at retirement savings, organ donation and cafeteria layouts to show how small changes help."),
        b("Good to Great", "Jim Collins", 300, [.business], "What separated strong companies. Collins and his team compared eleven companies with similar rivals and looked for what set them apart. Some later stumbled."),
        b("The Innovator's Dilemma", "Clayton M. Christensen", 290, [.business, .technology], "Why well-run companies lose to cheap newcomers. Christensen uses disk drives, steel and excavators to show how listening to customers can lead firms astray."),
        b("The Hard Thing About Hard Things", "Ben Horowitz", 300, [.business, .technology], "Running a company when nothing is going well. Horowitz writes about layoffs, firing friends and nearly running out of money at his own startups."),
        b("High Output Management", "Andrew S. Grove", 270, [.business], "Intel's former chief on running teams. Grove covers one-on-ones, meetings, decisions and motivation with the eye of an engineer."),
        b("Thinking in Systems", "Donella H. Meadows", 240, [.business, .science], "Stocks, flows and why fixes backfire. Meadows explains feedback loops with bathtubs, fisheries and cities, and lists places to step in."),
        b("Radical Candor", "Kim Scott", 270, [.business], "Being kind and clear at the same time. Scott worked at Google and Apple, and gives advice on feedback, hiring and getting to know your team."),
        b("Start with Why", "Simon Sinek", 250, [.business], "Lead with purpose, then product. Sinek uses Apple, the Wright brothers and Martin Luther King Jr. to explain how leaders inspire people."),
        b("So Good They Can't Ignore You", "Cal Newport", 300, [.business, .habits], "Build rare skills before looking for passion. Newport visits farmers, programmers and writers to see how people end up loving their work."),
        b("The Mom Test", "Rob Fitzpatrick", 130, [.business, .design], "Asking customers questions they can't politely dodge. It's short and practical, with sample conversations showing good and bad ways to learn if an idea is worth building."),
        b("Crucial Conversations", "Kerry Patterson and others", 290, [.business, .mind], "Talking when the stakes and feelings are high. The authors teach how to stay calm, make it safe to speak and move from talking to action."),
        b("The Everything Store", "Brad Stone", 380, [.business, .technology], "How Amazon grew, and what it was like inside. Stone interviewed employees and family members, and follows Jeff Bezos from hedge fund to online giant."),
        b("The Pyramid Principle", "Barbara Minto", 270, [.business, .creativity], "Structuring an argument the way consultants do. Minto, who worked at McKinsey, teaches starting with the answer and grouping the support beneath it."),
        b("Case in Point", "Marc P. Cosentino", 290, [.business], "Practice for consulting case interviews. It explains common case types, frameworks and math, with sample cases to work through with a partner."),
        b("Hooked", "Nir Eyal", 260, [.design, .mind], "How products become habits. Eyal breaks it into trigger, action, reward and investment, and asks when using this is fair."),
        b("Change by Design", "Tim Brown", 270, [.design, .business], "Design thinking, from the head of IDEO. Brown covers observing people, prototyping and storytelling, with projects from health care to banking."),
        b("Sprint", "Jake Knapp, John Zeratsky and Braden Kowitz", 290, [.design, .business], "Testing an idea in five days. The authors ran this process at Google Ventures and give hour-by-hour instructions for each day."),
        b("About Face", "Alan Cooper and others", 720, [.design, .technology], "A thorough reference on interaction design. It covers research, personas, patterns and the details of menus, dialogs and touch screens."),
        b("Ways of Seeing", "John Berger", 180, [.design, .creativity], "How images shape what we think we see. Based on a BBC series, it looks at oil painting, advertising and how women are pictured."),
        b("The Non-Designer's Design Book", "Robin Williams", 240, [.design], "Four principles that fix most layouts. Williams teaches contrast, repetition, alignment and proximity with before-and-after examples."),
        b("Universal Principles of Design", "William Lidwell, Kritina Holden and Jill Butler", 270, [.design], "Design rules, one spread each. Each entry pairs an explanation with pictures, from the 80/20 rule to visibility."),
        b("Interaction of Color", "Josef Albers", 210, [.design, .creativity], "Exercises showing how colors change each other. Albers taught at Yale, and the book asks you to experiment with cut paper before reading theory."),
        b("Just My Type", "Simon Garfield", 360, [.design, .history], "Stories behind fonts you see every day. Garfield covers Comic Sans, Helvetica, road signs and the people who draw letters for a living."),
        b("Design for the Real World", "Victor Papanek", 410, [.design, .society], "An early call for responsible design. Papanek argues that designers should work on safety, disability and poverty instead of gadgets."),
        b("100 Things Every Designer Needs to Know About People", "Susan Weinschenk", 260, [.design, .mind], "Short lessons from psychology for designers. Topics include how people read, remember, decide and make mistakes, with a design tip for each."),
        b("Refactoring UI", "Adam Wathan and Steve Schoger", 250, [.design, .technology], "Practical fixes for better-looking interfaces. The authors cover spacing, color, type and depth, aimed at developers who have to design."),
        b("Design Justice", "Sasha Costanza-Chock", 360, [.design, .society], "Who design serves, and who gets to do it. Costanza-Chock writes about design led by the communities it affects, including disabled and trans people."),
        b("Steve Jobs", "Walter Isaacson", 650, [.technology, .memoir], "The life of Apple's co-founder, flaws included. Isaacson interviewed him more than forty times, along with friends, rivals and family."),
        b("The Soul of a New Machine", "Tracy Kidder", 300, [.technology, .history], "Engineers racing to build a computer. Kidder spent months with a team at Data General around 1980, and the book won a Pulitzer Prize."),
        b("Hackers", "Steven Levy", 520, [.technology, .history], "The early programmers and what they believed. Levy goes from MIT in the 1950s to home computers and early games, and lays out the hacker ethic."),
        b("The Idea Factory", "Jon Gertner", 430, [.technology, .history], "Bell Labs in its best years. Its scientists produced the transistor, satellites and information theory, and Gertner asks how."),
        b("Where Wizards Stay Up Late", "Katie Hafner and Matthew Lyon", 300, [.technology, .history], "The people who built the early internet. It covers the engineers behind ARPANET in the 1960s, including the first message and the first email."),
        b("The Pragmatic Programmer", "David Thomas and Andrew Hunt", 350, [.technology, .habits], "Good working habits for people who code. Short sections cover testing, tools, avoiding repetition and taking responsibility for your work."),
        b("The Mythical Man-Month", "Frederick P. Brooks Jr.", 320, [.technology, .business], "Why adding people makes late software later. Brooks managed a huge IBM project in the 1960s, and his essays on teams and planning are still quoted."),
        b("The Phoenix Project", "Gene Kim, Kevin Behr and George Spafford", 380, [.technology, .fiction], "A novel about rescuing an IT department. Bill is given ninety days to fix a failing project, and learns ideas that became known as DevOps."),
        b("Life 3.0", "Max Tegmark", 360, [.technology, .philosophy], "Possible futures with advanced AI. Tegmark, a physicist, covers jobs, weapons, consciousness and what goals we'd want such systems to have."),
        b("Human Compatible", "Stuart Russell", 350, [.technology, .philosophy], "An AI researcher on keeping machines under control. Russell wrote the standard AI textbook, and proposes machines that stay unsure about what we want."),
        b("Artificial Intelligence: A Guide for Thinking Humans", "Melanie Mitchell", 330, [.technology, .science], "What AI can and can't do, explained calmly. Mitchell covers image recognition, games and language, and why common sense is so hard for machines."),
        b("Co-Intelligence", "Ethan Mollick", 250, [.technology, .business], "Working alongside AI tools. Mollick, a Wharton professor, covers AI as a coworker, tutor and creative partner, with its limits."),
        b("Hidden Figures", "Margot Lee Shetterly", 370, [.technology, .history], "The Black women who did NASA's math. Shetterly follows four mathematicians at Langley from the Second World War to the space race."),
        b("Ghost in the Wires", "Kevin Mitnick", 410, [.technology, .memoir], "A famous hacker on the run. Mitnick tells how he talked his way into phone companies and computer networks while the FBI looked for him."),
        b("Naked Statistics", "Charles Wheelan", 300, [.data], "Statistics explained with jokes and few formulas. Wheelan covers averages, probability, polling and regression, and why each one matters in real life."),
        b("The Art of Statistics", "David Spiegelhalter", 440, [.data, .science], "Learning from data, through real questions. Spiegelhalter starts from questions such as how many trees there are and whether a doctor was a murderer."),
        b("How to Measure Anything", "Douglas W. Hubbard", 430, [.data, .business], "Putting numbers on things that seem unmeasurable. Hubbard shows how estimates, small samples and ranges can reduce uncertainty enough to decide."),
        b("Superforecasting", "Philip E. Tetlock and Dan Gardner", 350, [.data, .mind], "What the best forecasters do differently. It draws on a large forecasting tournament where careful amateurs did better than many experts."),
        b("Moneyball", "Michael Lewis", 320, [.data, .business], "A poor baseball team that trusted its numbers. Lewis follows Billy Beane and the Oakland A's as they find players other teams overlooked."),
        b("The Book of Why", "Judea Pearl and Dana Mackenzie", 430, [.data, .science], "Cause and effect, beyond correlation. Pearl, a pioneer of causal diagrams, explains how to ask what would happen if something were changed."),
        b("The Visual Display of Quantitative Information", "Edward R. Tufte", 200, [.data, .design], "The classic on honest, clear charts. Tufte covers data-ink, chartjunk and small multiples, with examples going back centuries."),
        b("How Charts Lie", "Alberto Cairo", 260, [.data, .design], "Reading charts without being fooled. Cairo uses real maps and graphs from news and politics to show how design can mislead."),
        b("The Data Detective", "Tim Harford", 340, [.data, .mind], "Ten rules for thinking about numbers. Harford tells stories about art forgery, economists and nurses to teach curiosity about claims."),
        b("Innumeracy", "John Allen Paulos", 180, [.data], "What goes wrong when people fear numbers. Paulos covers coincidence, risk and pseudoscience with quick, funny examples."),
        b("The Drunkard's Walk", "Leonard Mlodinow", 250, [.data, .science], "How much of life is chance. Mlodinow tells the history of probability and applies it to courts, wine ratings and success."),
        b("Fooled by Randomness", "Nassim Nicholas Taleb", 370, [.data, .money], "Mistaking luck for skill. Taleb, a former trader, argues that we see skill and causes where there was only chance. Combative in tone."),
        b("Data Feminism", "Catherine D'Ignazio and Lauren F. Klein", 330, [.data, .society], "Who is counted, and who does the counting. The authors use real projects to show how power shapes what gets measured and how to do better."),
        b("A Brief History of Time", "Stephen Hawking", 210, [.science], "The big bang, black holes and time. Hawking uses a single equation and plain language to explain where the universe came from."),
        b("The Selfish Gene", "Richard Dawkins", 360, [.science, .nature], "Evolution from the gene's point of view. Dawkins explains cooperation and conflict among animals, and coined the word meme along the way."),
        b("On the Origin of Species", "Charles Darwin", 480, [.science, .nature], "The original argument, still readable. Darwin builds the case from pigeons, fossils and islands, and answers objections as he goes."),
        b("The Emperor of All Maladies", "Siddhartha Mukherjee", 570, [.science, .history], "A history of cancer and its treatment. Mukherjee, a cancer doctor, goes from ancient Egypt to modern drugs and won a Pulitzer Prize."),
        b("Astrophysics for People in a Hurry", "Neil deGrasse Tyson", 220, [.science], "The universe in short chapters. Tyson covers the big bang, dark matter, dark energy and the elements in about two hundred small pages."),
        b("The Demon-Haunted World", "Carl Sagan", 460, [.science, .philosophy], "Skepticism as a tool for everyone. Sagan takes on alien abductions, witch trials and faith healing, and offers a kit for spotting bad claims."),
        b("Stiff", "Mary Roach", 300, [.science], "What happens to donated bodies. Roach visits crash tests, anatomy labs and a body farm to see how the dead help the living. Funny and frank."),
        b("Packing for Mars", "Mary Roach", 330, [.science, .technology], "The awkward human side of space travel. Roach asks astronauts and engineers about food, sleep, toilets and being stuck with other people."),
        b("I Contain Multitudes", "Ed Yong", 360, [.science, .nature], "The microbes that live with us. Yong covers squid, coral, insects and our own guts to show how animals depend on bacteria."),
        b("Chaos", "James Gleick", 350, [.science, .data], "How a new science of disorder began. Gleick profiles the mathematicians and physicists who found patterns in weather, coastlines and dripping taps."),
        b("The Code Breaker", "Walter Isaacson", 540, [.science, .technology], "Jennifer Doudna and gene editing. Isaacson covers the race to develop CRISPR, the patent fights and the ethics of changing human genes."),
        b("The Structure of Scientific Revolutions", "Thomas S. Kuhn", 210, [.science, .philosophy], "How science changes its mind. Kuhn introduced the idea of the paradigm shift, where one way of seeing the world replaces another. Dense."),
        b("Lab Girl", "Hope Jahren", 290, [.science, .memoir], "A botanist on plants, work and friendship. Jahren writes about building labs on little money with Bill, her odd and loyal lab partner."),
        b("What If?", "Randall Munroe", 300, [.science, .creativity], "Serious answers to absurd questions. Munroe, who draws xkcd, works out what happens if you throw a baseball at nearly the speed of light."),
        b("Longitude", "Dava Sobel", 180, [.science, .history], "The clockmaker who solved navigation at sea. John Harrison spent decades building a clock that kept time at sea, and fought for the prize he was owed."),
        b("Silent Spring", "Rachel Carson", 380, [.nature, .science], "The book that made pesticides a public issue. Carson, a marine biologist, showed how DDT moved through birds, water and people."),
        b("A Sand County Almanac", "Aldo Leopold", 240, [.nature, .philosophy], "A year on a Wisconsin farm, and a land ethic. Leopold follows the farm month by month, then argues that soil, water, plants and animals belong to our community too."),
        b("The Soul of an Octopus", "Sy Montgomery", 260, [.nature, .science], "Getting to know a very different mind. Montgomery befriends several octopuses at the New England Aquarium and asks what they might feel."),
        b("H Is for Hawk", "Helen Macdonald", 300, [.nature, .memoir], "Training a goshawk while grieving. After her father dies, Macdonald takes on a hawk named Mabel and rereads T. H. White's own failed attempt."),
        b("Underland", "Robert Macfarlane", 490, [.nature, .history], "Caves, catacombs and what lies beneath. Macfarlane goes into burial sites, glaciers and a nuclear waste store, and thinks about deep time."),
        b("Pilgrim at Tinker Creek", "Annie Dillard", 290, [.nature, .philosophy], "A year of looking closely at one creek. Dillard watches insects, muskrats and floods in Virginia, and won a Pulitzer Prize at 29."),
        b("Desert Solitaire", "Edward Abbey", 270, [.nature, .memoir], "A season as a ranger in Utah. Abbey writes about heat, rivers and solitude at Arches, and rails against roads and mass tourism. Opinionated."),
        b("The Botany of Desire", "Michael Pollan", 300, [.nature, .history], "Apples, tulips, cannabis and potatoes. Pollan asks how each plant got people to spread it by offering sweetness, beauty, intoxication or control."),
        b("Wilding", "Isabella Tree", 370, [.nature, .science], "An English farm handed back to nature. Tree and her husband let cattle, pigs and ponies roam, and rare birds and butterflies came back."),
        b("The Nature Fix", "Florence Williams", 290, [.nature, .mind], "What time outdoors does for us. Williams visits Japan, Finland and Korea to see what researchers have learned about trees and stress."),
        b("The Death and Life of the Great Lakes", "Dan Egan", 390, [.nature, .history], "Invasive species and trouble in the lakes. Egan, a Milwaukee reporter, covers lampreys, mussels, algae and the canals that let them in."),
        b("Finding the Mother Tree", "Suzanne Simard", 350, [.nature, .memoir], "A forest scientist's life. Simard grew up in a logging family and studied how trees trade resources through fungi. Some claims are debated."),
        b("Into the Wild", "Jon Krakauer", 210, [.nature, .memoir], "A young man walks into Alaska and doesn't return. Krakauer retraces Christopher McCandless's travels and asks what he was looking for."),
        b("Under a White Sky", "Elizabeth Kolbert", 240, [.nature, .technology], "Fixing problems made by earlier fixes. Kolbert meets people electrifying rivers, breeding tougher coral and planning to dim the sun."),
        b("The Silk Roads", "Peter Frankopan", 650, [.history, .society], "World history with its center moved east. Frankopan follows trade, religion, disease and oil through Persia and Central Asia."),
        b("SPQR", "Mary Beard", 610, [.history, .society], "Ancient Rome without the marble polish. Beard covers the first thousand years and asks how ordinary Romans, women and enslaved people lived."),
        b("1491", "Charles C. Mann", 540, [.history, .science], "The Americas before Columbus. Mann gathers evidence of large cities, managed forests and populations far bigger than once thought."),
        b("The Guns of August", "Barbara W. Tuchman", 510, [.history], "The first month of the First World War. Tuchman shows how plans, pride and misreadings drew Europe in, and won a Pulitzer Prize."),
        b("Say Nothing", "Patrick Radden Keefe", 440, [.history, .society], "A disappearance during Northern Ireland's Troubles. Keefe uses the 1972 abduction of Jean McConville to tell the story of the IRA and its aftermath."),
        b("Killers of the Flower Moon", "David Grann", 340, [.history, .society], "The Osage murders and the early FBI. In the 1920s, oil-rich members of the Osage Nation were killed one by one, and Grann finds more than the FBI did."),
        b("The Wager", "David Grann", 330, [.history, .nature], "A shipwreck, a mutiny and two stories about it. Survivors of the 1740s wreck reached home with rival accounts, and faced a court-martial over the truth."),
        b("An Indigenous Peoples' History of the United States", "Roxanne Dunbar-Ortiz", 300, [.history, .society], "The country's past from the other side. Dunbar-Ortiz puts land, treaties and resistance at the center of four centuries."),
        b("A People's History of the United States", "Howard Zinn", 730, [.history, .society], "American history from below. Zinn tells it through workers, enslaved people, women and protesters, from Columbus onward. Openly one-sided."),
        b("Hiroshima", "John Hersey", 160, [.history], "Six survivors of the atomic bomb. Hersey reported it in 1946, and a later chapter returns to the six people forty years on. Heavy, and short."),
        b("King Leopold's Ghost", "Adam Hochschild", 380, [.history, .society], "Greed and resistance in the Congo. Hochschild tells how the Belgian king ran the colony for profit, and how a few activists exposed him."),
        b("Salt", "Mark Kurlansky", 480, [.history, .science], "World history through one mineral. Kurlansky covers preserving food, taxes, wars and Gandhi's march, with old recipes along the way."),
        b("Endurance", "Alfred Lansing", 360, [.history, .nature], "Shackleton's crew, stranded in Antarctic ice. Lansing used diaries and interviews to tell how the men lived on the ice for months after the ship sank."),
        b("The Splendid and the Vile", "Erik Larson", 590, [.history], "Churchill's first year, during the Blitz. Larson uses diaries to show the family and staff around him as the bombs fell on London."),
        b("Bowling Alone", "Robert D. Putnam", 540, [.society, .data], "Why Americans stopped joining things. Putnam uses decades of surveys on clubs, churches and friendships, and asks how to rebuild them."),
        b("Caste", "Isabel Wilkerson", 480, [.society, .history], "Race in America compared with other hierarchies. Wilkerson sets the United States beside India and Nazi Germany, and includes her own experiences."),
        b("Between the World and Me", "Ta-Nehisi Coates", 160, [.society, .memoir], "A letter to a son about being Black in America. Coates writes about his youth in Baltimore, Howard University and a friend killed by police."),
        b("The New Jim Crow", "Michelle Alexander", 330, [.society, .history], "Mass incarceration as a racial system. Alexander, a civil rights lawyer, looks at the war on drugs and what follows a conviction."),
        b("Just Mercy", "Bryan Stevenson", 350, [.society, .memoir], "A lawyer for people on death row. Stevenson tells of his fight to free Walter McMillian, sentenced to die for a murder he didn't commit."),
        b("Dopesick", "Beth Macy", 380, [.society, .body], "How the opioid crisis took hold. Macy reports from small towns in Virginia on the companies, doctors, dealers and parents involved."),
        b("Minor Feelings", "Cathy Park Hong", 210, [.society, .memoir], "Essays on being Asian American. Hong mixes memoir, history and art criticism to look at shame, friendship and belonging."),
        b("The Righteous Mind", "Jonathan Haidt", 420, [.society, .mind], "Why good people disagree about politics. Haidt argues that moral judgment starts with intuition, and that people weigh six moral concerns differently."),
        b("Amusing Ourselves to Death", "Neil Postman", 200, [.society, .technology], "What television did to public talk. Postman wrote in 1985 that news, politics and school were turning into entertainment."),
        b("Palaces for the People", "Eric Klinenberg", 280, [.society, .design], "Libraries, parks and how places build community. Klinenberg found that places to gather helped people survive a deadly Chicago heat wave."),
        b("The Anthropocene Reviewed", "John Green", 300, [.society, .memoir], "Essays rating human things out of five stars. Green covers sunsets, Diet Dr Pepper and scratch-and-sniff stickers, and his own anxiety and hope."),
        b("Empire of Pain", "Patrick Radden Keefe", 540, [.society, .business], "The family behind OxyContin. Keefe follows three generations of the Sacklers, from early drug advertising to the lawsuits."),
        b("Bullshit Jobs", "David Graeber", 370, [.society, .business], "Why so much work feels pointless. Graeber collected accounts from workers who felt their jobs did nothing, and asks who gains from them."),
        b("Strangers to Ourselves", "Rachel Aviv", 290, [.society, .mind], "How diagnoses shape the people who get them. Aviv profiles several people, and writes about being hospitalized herself at age six. Heavy."),
        b("Letters from a Stoic", "Seneca", 250, [.philosophy, .habits], "Advice to a friend, two thousand years old. Seneca writes to Lucilius about time, friendship, wealth, fear and preparing for death."),
        b("Nicomachean Ethics", "Aristotle", 330, [.philosophy], "What a good life is made of. Aristotle covers courage, friendship and pleasure, and sees virtue as a mean between extremes. Slow going."),
        b("The Republic", "Plato", 420, [.philosophy, .society], "Justice, and who should rule. Socrates and his friends imagine an ideal city, and the famous allegory of the cave comes up along the way."),
        b("Sophie's World", "Jostein Gaarder", 510, [.philosophy, .fiction], "A history of philosophy inside a novel. Fourteen-year-old Sophie finds strange questions in her mailbox, and the lessons turn into a mystery."),
        b("Justice", "Michael J. Sandel", 310, [.philosophy, .society], "Hard moral questions from a popular course. Sandel covers Aristotle, Kant and the utilitarians through cases such as price gouging and military drafts."),
        b("How to Be Perfect", "Michael Schur", 290, [.philosophy], "Ethics with jokes, from the maker of The Good Place. Schur goes from punching a friend for no reason to lying about a shirt and returning shopping carts."),
        b("The Consolations of Philosophy", "Alain de Botton", 270, [.philosophy], "Six thinkers for six everyday troubles. Unpopularity, lack of money, frustration, inadequacy, a broken heart and difficulty each get a philosopher."),
        b("Zen and the Art of Motorcycle Maintenance", "Robert M. Pirsig", 430, [.philosophy, .memoir], "A road trip and a long thought about quality. A father and son ride from Minnesota to California while he looks back on his earlier breakdown."),
        b("The Art of Happiness", "Dalai Lama and Howard C. Cutler", 320, [.philosophy, .mind], "Conversations between a monk and a psychiatrist. They talk about suffering, compassion, anger and relationships, and compare Buddhist and Western views."),
        b("The Miracle of Mindfulness", "Thich Nhat Hanh", 140, [.philosophy, .habits], "Paying attention, even while washing dishes. It began as a letter to a fellow teacher in Vietnam, and includes simple breathing exercises."),
        b("When Breath Becomes Air", "Paul Kalanithi", 230, [.philosophy, .memoir], "A surgeon facing his own death. Kalanithi was finishing his neurosurgery training when he was diagnosed with lung cancer at 36. Heavy."),
        b("Zen Mind, Beginner's Mind", "Shunryu Suzuki", 180, [.philosophy], "Short talks on sitting still. Suzuki founded a Zen center in San Francisco, and covers posture, breathing and letting go of gain."),
        b("The Creative Act", "Rick Rubin", 430, [.creativity, .philosophy], "A record producer on paying attention. Rubin offers 78 short reflections on noticing, starting, finishing and not judging too early."),
        b("The Artist's Way", "Julia Cameron", 270, [.creativity, .habits], "A twelve-week course for getting unstuck. Its two main tools are three handwritten pages each morning and a weekly outing on your own."),
        b("Show Your Work!", "Austin Kleon", 220, [.creativity, .business], "Sharing what you make as you make it. Kleon gives ten short rules on sharing your process, teaching what you know and taking criticism."),
        b("On Writing Well", "William Zinsser", 320, [.creativity], "Clear nonfiction, cut to what matters. Zinsser covers clutter, leads and endings, then travel, science, sports and memoir."),
        b("The Elements of Style", "William Strunk Jr. and E. B. White", 110, [.creativity], "The short rulebook on plain prose. It lists rules of usage, common mistakes and advice such as omitting needless words."),
        b("Several Short Sentences About Writing", "Verlyn Klinkenborg", 210, [.creativity], "Learning to notice your own sentences. Klinkenborg sets it out line by line, almost like verse, and questions what school taught you."),
        b("Understanding Comics", "Scott McCloud", 220, [.creativity, .design], "How comics work, told as a comic. McCloud explains panels, time, line and color, and why simple faces draw us in."),
        b("The Creative Habit", "Twyla Tharp", 240, [.creativity, .habits], "A choreographer's daily routines. Tharp starts each day with a 5:30 gym trip, and offers exercises on memory, ideas and failure."),
        b("Art & Fear", "David Bayles and Ted Orland", 120, [.creativity], "Why people stop making art, and how not to. The authors, both photographers, write about doubt, comparison and continuing after school ends."),
        b("Drawing on the Right Side of the Brain", "Betty Edwards", 290, [.creativity, .mind], "Learning to draw what you see. Edwards's exercises include copying a picture upside down and drawing the space around things."),
        b("Writing Down the Bones", "Natalie Goldberg", 220, [.creativity], "Short chapters on writing as practice. Goldberg links writing to Zen and encourages timed writing with the pen always moving."),
        b("A Swim in a Pond in the Rain", "George Saunders", 420, [.creativity], "Seven Russian stories, taken apart by a writer. Saunders prints stories by Chekhov, Tolstoy, Turgenev and Gogol, then shows how each one works."),
        b("This Is Your Brain on Music", "Daniel J. Levitin", 320, [.creativity, .science], "What music does in the brain. Levitin, a record producer turned neuroscientist, covers rhythm, memory, taste and expertise."),
        b("Where Good Ideas Come From", "Steven Johnson", 330, [.creativity, .history], "The settings that produce inventions. Johnson goes from coral reefs to coffeehouses and the web, and prefers slow hunches to sudden flashes."),
        b("Wild", "Cheryl Strayed", 320, [.memoir, .nature], "Alone on the Pacific Crest Trail after a loss. Strayed was 26, newly divorced and inexperienced when she set out to walk over a thousand miles."),
        b("The Glass Castle", "Jeannette Walls", 290, [.memoir], "A chaotic childhood, told without bitterness. Walls and her siblings learn to look after themselves while their brilliant parents drift into poverty."),
        b("Just Kids", "Patti Smith", 300, [.memoir, .creativity], "Two young artists in 1970s New York. Smith and the photographer Robert Mapplethorpe share rooms, hunger and ambition before either is known."),
        b("Kitchen Confidential", "Anthony Bourdain", 310, [.memoir, .body], "Restaurant kitchens as they were. Bourdain tells of his start as a dishwasher, his addictions and why not to order fish on Monday. Crude and funny."),
        b("Long Walk to Freedom", "Nelson Mandela", 630, [.memoir, .history], "From village boy to president, through prison. He wrote much of it in secret on Robben Island, where he spent most of his 27 years in prison."),
        b("I Know Why the Caged Bird Sings", "Maya Angelou", 290, [.memoir, .society], "Growing up Black in the 1930s South. Angelou writes about racism, abuse and how books and her grandmother helped her find her voice. Heavy in places."),
        b("Night", "Elie Wiesel", 120, [.memoir, .history], "A teenager in Auschwitz. Wiesel was deported from his town in Romania with his family, and writes about his father and his faith. Heavy, and short."),
        b("The Diary of a Young Girl", "Anne Frank", 280, [.memoir, .history], "Two years in hiding in Amsterdam. Anne writes about her family, her first love and her hope of becoming a writer."),
        b("Persepolis", "Marjane Satrapi", 340, [.memoir, .history], "A girlhood in Iran, drawn in black and white. Satrapi was ten when the Islamic Revolution came, and shows war and politics through a stubborn child's eyes."),
        b("Maus", "Art Spiegelman", 300, [.memoir, .history], "A father's survival, told as a comic. Jews are drawn as mice and Nazis as cats, and the son's strained visits with his father are part of the story."),
        b("Into Thin Air", "Jon Krakauer", 330, [.memoir, .nature], "The 1996 disaster on Everest, by a climber there. Krakauer was on assignment for a magazine when a storm hit and eight people died in two days."),
        b("Know My Name", "Chanel Miller", 370, [.memoir, .society], "A survivor takes back her story. Miller was known as Emily Doe in the Stanford assault case, and writes about the trial and recovery. Heavy."),
        b("Bossypants", "Tina Fey", 280, [.memoir, .creativity], "Comedy, work and being in charge. Fey covers Chicago improv, Saturday Night Live, 30 Rock and motherhood in short, funny essays."),
        b("Year of Yes", "Shonda Rhimes", 340, [.memoir, .habits], "A shy TV writer says yes for a year. Rhimes agreed to speeches, interviews, play and hard conversations after her sister said she never said yes."),
        b("Stay True", "Hua Hsu", 210, [.memoir], "A college friendship cut short. Hsu remembers Ken, his unlikely friend at Berkeley in the 1990s, and won a Pulitzer Prize."),
        b("The Year of Magical Thinking", "Joan Didion", 230, [.memoir], "The year after a husband's death. Didion's daughter was gravely ill at the same time, and she records how grief bends reason. Heavy."),
        b("Dune", "Frank Herbert", 660, [.fiction, .nature], "Politics, prophecy and sand. Paul Atreides moves to the desert planet Arrakis, the only source of the universe's most valuable spice."),
        b("The Martian", "Andy Weir", 370, [.fiction, .science], "Stranded on Mars, with potatoes. Mark Watney is presumed dead and left behind, and has to grow food and contact Earth."),
        b("1984", "George Orwell", 330, [.fiction, .society], "A state that watches everything. Winston Smith rewrites old news for the Party and begins a secret rebellion and a love affair."),
        b("Brave New World", "Aldous Huxley", 270, [.fiction, .society], "A world kept calm by pleasure. People are bred for their jobs and kept happy with a drug, until an outsider arrives."),
        b("Fahrenheit 451", "Ray Bradbury", 190, [.fiction, .society], "A fireman whose job is burning books. Guy Montag starts to wonder what's in them after he meets a curious neighbor."),
        b("The Handmaid's Tale", "Margaret Atwood", 310, [.fiction, .society], "A woman's life under a religious regime. Offred is kept to bear children for a powerful couple, and remembers the family she lost. Heavy."),
        b("Never Let Me Go", "Kazuo Ishiguro", 290, [.fiction, .philosophy], "School friends slowly learn what they are for. Kathy looks back on Hailsham, a sheltered English boarding school, and her friends Ruth and Tommy."),
        b("Station Eleven", "Emily St. John Mandel", 340, [.fiction, .creativity], "Actors travel a world emptied by flu. The story moves between the night the pandemic starts and twenty years later around the Great Lakes."),
        b("Exhalation", "Ted Chiang", 350, [.fiction, .technology], "Thoughtful short stories about science and choice. The nine pieces include a gate through time in Baghdad and digital pets that need raising."),
        b("Kindred", "Octavia E. Butler", 290, [.fiction, .history], "A modern woman pulled back into slavery. Dana is pulled from 1976 California to a Maryland plantation each time an ancestor is in danger. Heavy."),
        b("The Hobbit", "J. R. R. Tolkien", 300, [.fiction], "A homebody goes on an adventure. Bilbo Baggins joins thirteen dwarves and a wizard to take back a treasure from a dragon."),
        b("Circe", "Madeline Miller", 390, [.fiction, .history], "A minor goddess tells her own story. Exiled to an island for witchcraft, she meets Odysseus, the Minotaur and others from Greek myth."),
        b("The Song of Achilles", "Madeline Miller", 370, [.fiction, .history], "The Trojan War as a love story. Patroclus, an exiled prince, tells how he grew up beside Achilles and followed him to war."),
        b("Pride and Prejudice", "Jane Austen", 350, [.fiction, .society], "First impressions, revised. Elizabeth Bennet misjudges the proud Mr. Darcy while her mother tries to marry off five daughters. Still funny."),
        b("To Kill a Mockingbird", "Harper Lee", 320, [.fiction, .society], "A trial in Alabama, seen by a child. Scout's father, Atticus, defends a Black man falsely accused of a crime in the 1930s."),
        b("The Great Gatsby", "F. Scott Fitzgerald", 180, [.fiction, .money], "Parties, money and an old love. Nick Carraway watches his rich neighbor try to win back Daisy on Long Island in 1922."),
        b("East of Eden", "John Steinbeck", 600, [.fiction, .philosophy], "Two families in California across generations. The Trasks and the Hamiltons replay the story of Cain and Abel in the Salinas Valley."),
        b("Crime and Punishment", "Fyodor Dostoevsky", 550, [.fiction, .philosophy], "A student, a murder and his conscience. Raskolnikov thinks he's above ordinary morality, and a patient detective slowly closes in."),
        b("One Hundred Years of Solitude", "Gabriel Garcia Marquez", 420, [.fiction, .history], "Seven generations in a town where anything happens. The Buendia family founds Macondo and lives through war, love, rain that lasts years and ghosts."),
        b("Things Fall Apart", "Chinua Achebe", 210, [.fiction, .history], "An Igbo leader as his world changes. Okonkwo fears weakness above all, and then missionaries and colonial officials arrive in his village."),
        b("Homegoing", "Yaa Gyasi", 310, [.fiction, .history], "Two sisters' descendants in Ghana and America. One sister marries a British officer and the other is sold into slavery, and each chapter follows a new generation."),
        b("The Kite Runner", "Khaled Hosseini", 370, [.fiction, .history], "Friendship and guilt in Kabul. Amir betrays his friend Hassan as a boy, and is given a chance years later to make up for it. Heavy."),
        b("A Man Called Ove", "Fredrik Backman", 340, [.fiction], "A grumpy widower gets new neighbors. He has strict rules and a private sorrow, and the family next door won't leave him alone."),
        b("Piranesi", "Susanna Clarke", 250, [.fiction, .philosophy], "A man alone in an endless house of statues. He keeps careful journals of its halls and tides, until hints appear that his world isn't what he thinks."),
        b("The Hitchhiker's Guide to the Galaxy", "Douglas Adams", 220, [.fiction], "The end of the Earth, played for laughs. Arthur Dent escapes in his dressing gown with an alien friend, a guidebook and a towel."),
        b("The House in the Cerulean Sea", "TJ Klune", 400, [.fiction], "A caseworker visits a very unusual orphanage. Linus has to decide whether six magical children are dangerous, and grows fond of them and their guardian."),
        b("Switch", "Chip Heath and Dan Heath", 300, [.habits, .mind], "Changing behavior when part of you resists. The brothers picture a rider, an elephant and a path, and give advice for reasoning, emotion and surroundings."),
        b("The Power of Full Engagement", "Jim Loehr and Tony Schwartz", 250, [.habits, .body], "Managing energy instead of time. The authors trained tennis players first, and apply the same cycles of effort and recovery to office work."),
        b("Peak Performance", "Brad Stulberg and Steve Magness", 240, [.habits, .body], "Stress plus rest, in sport and in work. A science writer and a running coach also cover warm-up routines, minimalist living and having a purpose."),
        b("168 Hours", "Laura Vanderkam", 270, [.habits], "A close look at where a week goes. Vanderkam uses time diaries to show that most people have more free hours than they believe."),
        b("Tranquility by Tuesday", "Laura Vanderkam", 260, [.habits], "Nine small rules for calmer weeks, tested on real people. The rules include a set bedtime, planning on Fridays and moving by 3 p.m."),
        b("The ONE Thing", "Gary Keller and Jay Papasan", 240, [.habits, .business], "Finding the task that makes the others easier. The authors argue against multitasking and suggest blocking hours each day for your most important work."),
        b("Hyperfocus", "Chris Bailey", 240, [.habits, .mind], "When to concentrate and when to let your mind wander. Bailey ran experiments on himself, and explains how to manage attention and when daydreaming helps."),
        b("The Willpower Instinct", "Kelly McGonigal", 280, [.habits, .mind], "A Stanford course on self-control, in ten weeks. McGonigal covers stress, temptation and guilt, with a small experiment to try for each idea."),
        b("Meditations for Mortals", "Oliver Burkeman", 210, [.habits, .philosophy], "Four weeks of short chapters on accepting limits. Burkeman covers decisions, unfinished tasks and other people, one short reading a day."),
        b("Effortless", "Greg McKeown", 270, [.habits, .business], "Making the important things easier to do. McKeown suggests asking how a task could be simpler, and building systems that keep working for you."),
        b("Feel-Good Productivity", "Ali Abdaal", 300, [.habits], "Enjoying the work as a way to do more of it. Abdaal, a former doctor, covers play, confidence, procrastination and avoiding burnout, with experiments to try."),
        b("Wherever You Go, There You Are", "Jon Kabat-Zinn", 300, [.habits, .philosophy], "Mindfulness in ordinary life, in short pieces. Kabat-Zinn, who brought mindfulness into medicine, covers sitting, walking and everyday chores."),
        b("Mini Habits", "Stephen Guise", 130, [.habits], "Goals too small to fail, such as one push-up. Guise built his own exercise routine this way, and explains why tiny goals survive bad days."),
        b("Essential Zen Habits", "Leo Babauta", 200, [.habits, .philosophy], "A six-week method for changing one habit. Babauta, who writes the Zen Habits blog, covers starting small, facing resistance and getting back on track."),
        b("How to Live on 24 Hours a Day", "Arnold Bennett", 90, [.habits, .philosophy], "Advice from 1908 on using your evenings. Bennett speaks to office workers of his day, with tips on reading, reflection and not trying too much."),
        b("Drive", "Daniel H. Pink", 260, [.mind, .business], "What motivates people once they're paid enough. Pink argues that autonomy, mastery and purpose work better than bonuses for creative jobs."),
        b("The Happiness Advantage", "Shawn Achor", 250, [.mind, .business], "Why feeling good tends to come before doing well. Achor taught at Harvard, and offers seven principles with habits such as writing down good things."),
        b("Flourish", "Martin E. P. Seligman", 350, [.mind], "What well-being is made of, from a founder of the field. Seligman describes positive emotion, engagement, relationships, meaning and accomplishment, with exercises."),
        b("Subliminal", "Leonard Mlodinow", 260, [.mind, .science], "What the mind does without telling you. Mlodinow covers how hidden processes shape memory, first impressions and how we see ourselves."),
        b("Mistakes Were Made (But Not by Me)", "Carol Tavris and Elliot Aronson", 300, [.mind, .society], "How we justify what we've already done. The authors use cognitive dissonance to explain wrongful convictions, bad marriages and political lies."),
        b("The Invisible Gorilla", "Christopher Chabris and Daniel Simons", 310, [.mind, .science], "Everyday illusions about attention and memory. It's named after their study in which many viewers missed a person in a gorilla suit walking past."),
        b("Thinking 101", "Woo-kyoung Ahn", 280, [.mind, .data], "A Yale course on reasoning errors, in book form. Ahn covers confirmation bias, overconfidence and bad explanations, and what you can do about each."),
        b("Chatter", "Ethan Kross", 270, [.mind, .habits], "Quieting the voice in your head. Kross, a University of Michigan psychologist, offers tools such as talking to yourself by name."),
        b("Self-Compassion", "Kristin Neff", 310, [.mind, .habits], "Treating yourself as you would a friend. Neff, a leading researcher on the topic, mixes studies, exercises and her own life."),
        b("Nonviolent Communication", "Marshall B. Rosenberg", 220, [.mind, .society], "Saying what you need without blame. Rosenberg's four steps are observing, naming feelings, naming needs and making a request."),
        b("Make It Stick", "Peter C. Brown, Henry L. Roediger III and Mark A. McDaniel", 310, [.mind, .habits], "Study methods that work, and popular ones that don't. The authors favor self-testing, spacing and mixing topics over rereading and highlighting."),
        b("How We Learn", "Benedict Carey", 250, [.mind, .science], "What research says about forgetting, sleep and practice. Carey, a science reporter, explains why changing where you study and taking breaks can help."),
        b("Descartes' Error", "Antonio Damasio", 310, [.mind, .science], "Why reasoning needs emotion. Damasio, a neurologist, describes patients who lost emotion and could no longer make good decisions."),
        b("The Joy of Movement", "Kelly McGonigal", 260, [.body, .mind], "Why moving makes people feel good. McGonigal covers runners, dancers and group classes, and how movement builds hope and belonging."),
        b("Becoming a Supple Leopard", "Kelly Starrett with Glen Cordoza", 480, [.body], "A large manual on moving and lifting well. Photos show common faults and fixes for lifts, along with ways to work on stiff joints."),
        b("Starting Strength", "Mark Rippetoe", 350, [.body], "The basic barbell lifts, in great detail. Rippetoe covers the squat, press, deadlift, bench press and power clean, with a beginner's program."),
        b("Eat and Run", "Scott Jurek with Steve Friedman", 260, [.body, .memoir], "An ultramarathoner's life, with recipes. Jurek writes about his Minnesota childhood, his move to a vegan diet and winning hundred-mile races."),
        b("Food Rules", "Michael Pollan", 140, [.body, .habits], "Sixty-four short rules for eating well. They include avoiding products with more than five ingredients and eating only until you're no longer hungry."),
        b("Fast Food Nation", "Eric Schlosser", 380, [.body, .society], "What's behind the counter, from farm to fryer. Schlosser visits feedlots, slaughterhouses and flavor labs, and covers the workers as well as the food."),
        b("Salt Sugar Fat", "Michael Moss", 450, [.body, .business], "How food companies engineer what we crave. Moss, a Pulitzer-winning reporter, uses internal documents and interviews with the people who made the products."),
        b("How to Cook Everything", "Mark Bittman", 1050, [.body, .creativity], "A basic cookbook that covers nearly everything. Bittman gives simple base recipes with many variations, and explains techniques for beginners."),
        b("The Food Lab", "J. Kenji Lopez-Alt", 960, [.body, .science], "Home cooking tested like an experiment. Lopez-Alt explains why each method works, from boiling eggs to searing steak, with step-by-step photos."),
        b("On Food and Cooking", "Harold McGee", 880, [.body, .science], "Why cooking works. McGee covers milk, eggs, meat, vegetables, bread and more, mixing chemistry with food history. A reference to dip into."),
        b("Younger Next Year", "Chris Crowley and Henry S. Lodge", 340, [.body, .habits], "The case for exercising most days as you age. A retired lawyer and his doctor take turns, one with stories and the other with the biology."),
        b("80/20 Running", "Matt Fitzgerald", 270, [.body], "Run slower most of the time to get faster. Fitzgerald explains how elite runners split easy and hard training, with plans from 5K to marathon."),
        b("Daniels' Running Formula", "Jack Daniels", 320, [.body, .data], "Training paces and plans from a well-known coach. It explains his VDOT tables, which turn a recent race time into training speeds."),
        b("Once a Runner", "John L. Parker Jr.", 290, [.fiction, .body], "A college miler trains for one race. Quenton Cassidy leaves school and moves to a cabin to chase the mile of his life."),
        b("Immune", "Philipp Dettmer", 360, [.body, .science], "The immune system, illustrated, from the Kurzgesagt team. Dettmer treats an infection as a battle story, and covers allergies, vaccines and autoimmune disease."),
        b("The Bogleheads' Guide to Investing", "Taylor Larimore, Mel Lindauer and Michael LeBoeuf", 340, [.money], "Plain advice on index investing, from longtime investors. The authors follow John Bogle's ideas on saving, funds, taxes and staying the course."),
        b("The Four Pillars of Investing", "William J. Bernstein", 330, [.money, .data], "Theory, history, psychology and the business of investing. Bernstein, a neurologist turned adviser, explains risk and return and how to build a portfolio."),
        b("One Up on Wall Street", "Peter Lynch", 300, [.money, .business], "A fund manager on finding companies you understand. Lynch ran the Magellan Fund, and says you can spot good companies in everyday life if you do the homework."),
        b("The Behavior Gap", "Carl Richards", 180, [.money, .mind], "Simple sketches about costly money habits. Richards, a financial planner, drew many of these on napkins to explain buying high and selling low."),
        b("Just Keep Buying", "Nick Maggiulli", 300, [.money, .data], "Saving and investing questions, answered with data. Maggiulli covers how much to save, when to buy a home and whether to wait for a dip."),
        b("Same as Ever", "Morgan Housel", 240, [.money, .mind], "What doesn't change about people and risk. Its 23 short stories cover greed, fear, luck and why the biggest risks are the ones nobody sees."),
        b("Quit Like a Millionaire", "Kristy Shen and Bryce Leung", 320, [.money, .memoir], "From poverty to retiring early, with the math. Shen grew up poor in China, and explains how she and Leung saved and invested to stop working in their thirties."),
        b("Too Big to Fail", "Andrew Ross Sorkin", 620, [.money, .history], "The 2008 crash from inside the meetings. Sorkin interviewed hundreds of people to reconstruct the calls between bankers and officials as Lehman fell."),
        b("The Ascent of Money", "Niall Ferguson", 440, [.money, .history], "A history of banks, bonds and bubbles. Ferguson starts in ancient Mesopotamia and goes through the Medici to the housing crisis."),
        b("Against the Gods", "Peter L. Bernstein", 380, [.money, .history], "How people learned to measure risk. Bernstein goes from ancient gamblers to modern finance and the thinkers who made probability useful."),
        b("Naked Economics", "Charles Wheelan", 350, [.money, .society], "Economics without the graphs. Wheelan covers incentives, markets, trade and central banks with everyday examples."),
        b("The Undercover Economist", "Tim Harford", 280, [.money, .society], "The economics of coffee, traffic and supermarkets. Harford explains who gets rich from your cappuccino and why used cars are hard to trust."),
        b("How to Win Friends and Influence People", "Dale Carnegie", 290, [.business, .mind], "Old, simple advice on getting along with people. First published in 1936, it covers listening, names, praise and changing minds without an argument."),
        b("Principles", "Ray Dalio", 590, [.business, .habits], "An investor's written rules for decisions. Dalio founded Bridgewater, and shares how he handles mistakes, disagreement and teams."),
        b("The Goal", "Eliyahu M. Goldratt and Jeff Cox", 380, [.business], "A factory story that teaches bottlenecks. Alex has three months to save his plant, and a former teacher guides him with questions."),
        b("The Five Dysfunctions of a Team", "Patrick Lencioni", 230, [.business], "A short fable about why teams fail. A new chief executive works through lack of trust, fear of conflict and the problems that follow."),
        b("Playing to Win", "A. G. Lafley and Roger L. Martin", 270, [.business], "Five strategy questions, with examples from P&G. Lafley ran Procter & Gamble, and the questions start with what winning means and where to play."),
        b("Multipliers", "Liz Wiseman", 290, [.business, .mind], "Leaders who make the people around them smarter. Wiseman studied more than 150 leaders and contrasts them with those who drain their teams."),
        b("The Culture Code", "Daniel Coyle", 300, [.business, .mind], "What close-knit groups do differently. Coyle visits Navy SEALs, Pixar and the San Antonio Spurs to study safety, openness and purpose."),
        b("Turn the Ship Around!", "L. David Marquet", 240, [.business, .memoir], "A submarine captain stops giving orders. Marquet took over one of the worst-rated submarines in the fleet and gave its crew more control."),
        b("Empowered", "Marty Cagan with Chris Jones", 430, [.business, .design], "Building product teams that are trusted. It covers coaching, hiring, product vision and how leaders can give teams problems instead of feature lists."),
        b("Obviously Awesome", "April Dunford", 200, [.business], "A clear method for positioning a product. Dunford's ten steps start with what customers would use instead and what only you can offer."),
        b("Traction", "Gabriel Weinberg and Justin Mares", 240, [.business], "Nineteen ways to find customers. They range from search ads to trade shows, with a method for testing and choosing a few."),
        b("Emotional Design", "Don Norman", 270, [.design, .mind], "Why attractive things seem to work better. Norman looks at teapots, cars and robots, and separates looks, use and meaning."),
        b("Living with Complexity", "Don Norman", 310, [.design, .technology], "Simple isn't always what people need. Norman argues that good design makes complicated things understandable instead of stripping them down."),
        b("The Elements of User Experience", "Jesse James Garrett", 190, [.design, .technology], "The layers of a website, from strategy to surface. Garrett describes five planes: strategy, scope, structure, skeleton and surface."),
        b("Rocket Surgery Made Easy", "Steve Krug", 170, [.design], "Running your own usability tests. Krug shows how to test with three people one morning a month and fix the worst problems first."),
        b("Just Enough Research", "Erika Hall", 160, [.design, .business], "Useful research on a small budget. Hall covers interviews, competitors, surveys and why you should be wary of focus groups."),
        b("Interviewing Users", "Steve Portigal", 180, [.design, .mind], "Asking good questions and staying quiet. Portigal covers planning, building rapport, handling surprises and making sense of what you hear."),
        b("Seductive Interaction Design", "Stephen P. Anderson", 240, [.design, .mind], "Making products people enjoy using. Anderson applies psychology, play and surprise to everyday screens, with many examples."),
        b("Articulating Design Decisions", "Tom Greever", 280, [.design, .business], "Explaining your work to people who aren't designers. Greever covers preparing for meetings, listening, responding to objections and getting approval."),
        b("Designing Interfaces", "Jenifer Tidwell, Charles Brewer and Aynne Valencia", 600, [.design, .technology], "A large catalog of interface patterns. Each pattern says what it is, when to use it and why it works, with screenshots from real products."),
        b("The Elements of Typographic Style", "Robert Bringhurst", 380, [.design, .creativity], "The standard work on type, beautifully written. Bringhurst, a poet, covers proportion, spacing, choosing typefaces and the shape of a page."),
        b("Grid Systems in Graphic Design", "Josef Muller-Brockmann", 180, [.design], "A Swiss master on ordering a page. Muller-Brockmann explains columns, margins and type sizes with exact examples in German and English."),
        b("The Vignelli Canon", "Massimo Vignelli", 110, [.design], "A famous designer's rules, kept short. Vignelli, who designed the 1972 New York subway map, covers grids, type, color and discipline."),
        b("A Pattern Language", "Christopher Alexander and others", 1170, [.design, .society], "253 patterns for towns, homes and rooms. Each one states a problem and a solution, such as light on two sides of every room."),
        b("Inclusive Design Patterns", "Heydon Pickering", 310, [.design, .technology], "Building accessible web pages, piece by piece. Pickering works through menus, buttons, forms and lists so everyone can use them."),
        b("Clean Code", "Robert C. Martin", 460, [.technology], "Writing code other people can read. Martin covers names, functions, comments and tests, then cleans up real Java examples. Opinionated."),
        b("Designing Data-Intensive Applications", "Martin Kleppmann", 610, [.technology, .data], "How databases and large systems work. Kleppmann covers storage, replication, transactions and streams, and the trade-offs in each."),
        b("A Philosophy of Software Design", "John Ousterhout", 190, [.technology, .design], "Keeping code simple as it grows. Ousterhout taught at Stanford, and argues for deep modules with simple interfaces."),
        b("Structure and Interpretation of Computer Programs", "Harold Abelson and Gerald Jay Sussman", 660, [.technology, .science], "A demanding, famous introduction to programming. It was MIT's first programming course for years, uses Scheme and is free online."),
        b("Turing's Cathedral", "George Dyson", 430, [.technology, .history], "The Princeton team behind an early computer. Dyson grew up around the institute and tells how John von Neumann's machine was built for bombs and weather."),
        b("The Information", "James Gleick", 530, [.technology, .science], "From talking drums to bits. Gleick covers the telegraph, Claude Shannon, genes and the flood of data we live in now."),
        b("The Cuckoo's Egg", "Cliff Stoll", 400, [.technology, .memoir], "An astronomer tracks a hacker over a 75-cent error. Stoll follows the intruder for months in the 1980s and ends up dealing with the FBI, CIA and a spy ring."),
        b("Countdown to Zero Day", "Kim Zetter", 430, [.technology, .history], "The first digital weapon, and who found it. Zetter tells how researchers took apart Stuxnet, which was built to damage Iran's nuclear program."),
        b("Masters of Doom", "David Kushner", 340, [.technology, .business], "Two Johns make the games that shaped gaming. John Carmack and John Romero build Doom and Quake, then fall out."),
        b("Dealers of Lightning", "Michael A. Hiltzik", 450, [.technology, .history], "Xerox PARC and the computer it didn't sell. Its researchers made the laser printer, Ethernet and the windowed screen in the 1970s."),
        b("The Master Switch", "Tim Wu", 370, [.technology, .history], "How open inventions become closed empires. Wu follows telephone, radio, film and television, and asks if the internet will go the same way."),
        b("The Age of Surveillance Capitalism", "Shoshana Zuboff", 690, [.technology, .society], "How personal data became a business. Zuboff argues that companies turn behavior into predictions to sell, and asks what it does to freedom. Long."),
        b("Broken Code", "Jeff Horwitz", 330, [.technology, .society], "What Facebook's own researchers found. Horwitz led the Wall Street Journal's reporting on the leaked documents known as the Facebook Files."),
        b("An Introduction to Statistical Learning", "Gareth James and others", 430, [.data, .technology], "A friendly textbook on modeling. It covers regression, classification, trees and more, with labs you can run yourself. Free online."),
        b("Python for Data Analysis", "Wes McKinney", 550, [.data, .technology], "Working with data in pandas, by its creator. McKinney covers loading, cleaning, grouping and time series, with examples on real datasets."),
        b("R for Data Science", "Hadley Wickham and Garrett Grolemund", 520, [.data, .technology], "Cleaning, plotting and modeling in R. The authors teach the tidyverse, starting with making a plot in the first pages. Free online."),
        b("Trustworthy Online Controlled Experiments", "Ron Kohavi, Diane Tang and Ya Xu", 290, [.data, .technology], "Running A/B tests properly. The authors ran them at Microsoft, Google and LinkedIn, and cover metrics, pitfalls and culture."),
        b("Envisioning Information", "Edward R. Tufte", 130, [.data, .design], "Showing complicated things on flat paper. Tufte covers layering, color and small multiples with maps, timetables and dance notation."),
        b("Calling Bullshit", "Carl T. Bergstrom and Jevin D. West", 340, [.data, .society], "Spotting nonsense dressed up in numbers. The authors teach a popular course at the University of Washington, and cover charts, big data and bad science."),
        b("How Not to Be Wrong", "Jordan Ellenberg", 470, [.data, .science], "Mathematical thinking for everyday questions. Ellenberg covers lotteries, elections and medical studies, and why not every trend is a straight line."),
        b("The Theory That Would Not Die", "Sharon Bertsch McGrayne", 340, [.data, .history], "How Bayes' rule survived two centuries of scorn. McGrayne shows it cracking Enigma, finding lost submarines and settling old arguments."),
        b("The Lady Tasting Tea", "David Salsburg", 340, [.data, .history], "The people who invented modern statistics. The title comes from a tea party where Ronald Fisher designed a test of one woman's claim."),
        b("The Functional Art", "Alberto Cairo", 380, [.data, .design], "An introduction to information graphics. Cairo, a journalist, covers how the eye and brain read graphics, and interviews working designers."),
        b("Good Charts", "Scott Berinato", 260, [.data, .business], "Making charts that persuade at work. Berinato, an editor at Harvard Business Review, teaches sketching and talking an idea through before drawing it."),
        b("The Order of Time", "Carlo Rovelli", 240, [.science, .philosophy], "A physicist takes time apart. Rovelli explains why time runs at different speeds and why physics struggles to find the present."),
        b("The Elegant Universe", "Brian Greene", 450, [.science], "String theory, explained with patience. Greene begins with relativity and quantum mechanics and why they don't fit together."),
        b("Six Easy Pieces", "Richard P. Feynman", 150, [.science], "The basics of physics from a great teacher. The chapters come from his Caltech lectures and cover atoms, energy, gravity and quantum behavior."),
        b("The Double Helix", "James D. Watson", 230, [.science, .memoir], "Finding DNA's shape, told by a partial witness. Watson describes the race and rivalries of the 1950s, and his treatment of Rosalind Franklin is often criticized."),
        b("Genome", "Matt Ridley", 340, [.science, .history], "One story for each pair of chromosomes. Ridley picks one gene from each to talk about disease, memory, sex and free will."),
        b("Your Inner Fish", "Neil Shubin", 230, [.science, .nature], "The ancient animals still visible in us. Shubin helped find Tiktaalik, a fish with wrists, and traces our hands, teeth and ears back to such creatures."),
        b("The Disappearing Spoon", "Sam Kean", 390, [.science, .history], "Strange stories from the periodic table. Kean covers poison, war, money and prizes, and a metal that melts in your tea."),
        b("The Making of the Atomic Bomb", "Richard Rhodes", 840, [.science, .history], "The physics and the people. Rhodes goes from early nuclear physics to Hiroshima and won a Pulitzer Prize. Long and gripping."),
        b("Fermat's Last Theorem", "Simon Singh", 340, [.science, .history], "A puzzle that took 350 years to solve. Singh follows Andrew Wiles, who worked on it in secret for years, and those who tried before him."),
        b("Godel, Escher, Bach", "Douglas R. Hofstadter", 780, [.science, .philosophy], "Loops, minds and music. Hofstadter uses dialogues and puzzles to ask how a self can come from things that have none. A challenge."),
        b("The Song of the Cell", "Siddhartha Mukherjee", 470, [.science, .history], "How cells were found, and what they can now do. Mukherjee covers early microscopes, transplants, blood, immunity and patients he has treated."),
        b("Why Fish Don't Exist", "Lulu Miller", 230, [.science, .memoir], "A scientist who wouldn't give up, and his dark side. Miller looks into David Starr Jordan, a fish collector and eugenicist, while sorting out her own life."),
        b("The Invention of Nature", "Andrea Wulf", 470, [.nature, .history], "Alexander von Humboldt and how we see nature. He climbed volcanoes, influenced Darwin and Thoreau, and warned about human effects on climate."),
        b("World of Wonders", "Aimee Nezhukumatathil", 180, [.nature, .memoir], "Short, illustrated essays on plants and animals. Nezhukumatathil, a poet, links axolotls, fireflies and peacocks to growing up brown in mostly white towns."),
        b("The Genius of Birds", "Jennifer Ackerman", 340, [.nature, .science], "How clever birds turn out to be. Ackerman covers crows that make tools, birds that remember thousands of hiding places and songs learned like speech."),
        b("Gathering Moss", "Robin Wall Kimmerer", 180, [.nature, .science], "Small plants, looked at closely. Kimmerer mixes botany with stories from her family, her fieldwork and Indigenous ways of knowing."),
        b("The Living Mountain", "Nan Shepherd", 130, [.nature, .philosophy], "Knowing one Scottish range by walking into it. Shepherd wrote about the Cairngorms in the 1940s and kept it in a drawer for about thirty years."),
        b("Arctic Dreams", "Barry Lopez", 460, [.nature, .history], "Ice, light and animals in the far north. Lopez writes about musk oxen, polar bears, explorers and the people who live there, and won a National Book Award."),
        b("My Family and Other Animals", "Gerald Durrell", 290, [.nature, .memoir], "A boy naturalist on Corfu. Durrell brings home scorpions, owls and a tortoise while his eccentric family tries to cope. Very funny."),
        b("The Sea Around Us", "Rachel Carson", 280, [.nature, .science], "A biography of the ocean. Carson covers how the ocean formed, its tides, currents, islands and creatures, and won a National Book Award."),
        b("Eager", "Ben Goldfarb", 300, [.nature, .science], "Why beavers matter more than you'd think. Goldfarb meets ranchers, scientists and trappers, and shows how beaver dams store water and shelter wildlife."),
        b("Owls of the Eastern Ice", "Jonathan C. Slaght", 350, [.nature, .memoir], "Tracking giant owls in the Russian far east. Slaght works through snow, floods and vodka to study Blakiston's fish owl, the largest in the world."),
        b("The Wild Trees", "Richard Preston", 300, [.nature, .science], "Climbers in the tops of the redwoods. Preston learned to climb, and describes whole gardens growing hundreds of feet up."),
        b("The Right Stuff", "Tom Wolfe", 370, [.history, .technology], "Test pilots and the first astronauts. Wolfe covers Chuck Yeager, the Mercury Seven and the wives who waited at home."),
        b("The Power Broker", "Robert A. Caro", 1250, [.history, .society], "How one man reshaped New York. Robert Moses built highways, parks and bridges for decades without being elected, and pushed many people from their homes. Very long."),
        b("Battle Cry of Freedom", "James M. McPherson", 900, [.history], "The Civil War in one volume. McPherson covers the politics that led to it as well as the battles, and won a Pulitzer Prize."),
        b("Postwar", "Tony Judt", 930, [.history, .society], "Europe since 1945. Judt covers rebuilding, the Cold War, the end of communism and how the continent remembers."),
        b("A Distant Mirror", "Barbara W. Tuchman", 700, [.history], "The plague, wars and knights of the 14th century. Tuchman follows one French nobleman, Enguerrand de Coucy, through a disastrous century."),
        b("Band of Brothers", "Stephen E. Ambrose", 330, [.history], "One American company from training to war's end. Ambrose interviewed the men of Easy Company, who parachuted into Normandy and fought into Germany."),
        b("Genghis Khan and the Making of the Modern World", "Jack Weatherford", 310, [.history], "A kinder case for the Mongol empire. Weatherford credits it with trade, religious tolerance and the spread of ideas across Asia and Europe."),
        b("Bury My Heart at Wounded Knee", "Dee Brown", 480, [.history, .society], "The American West as Native nations lived it. Brown uses council records and firsthand accounts to cover 1860 to 1890. Heavy."),
        b("Alexander Hamilton", "Ron Chernow", 820, [.history, .memoir], "The biography behind the musical. Chernow follows him from a Caribbean orphan to Treasury secretary and the duel with Aaron Burr."),
        b("The Radium Girls", "Kate Moore", 480, [.history, .science], "Factory workers who fought for safety. They painted glowing watch dials in the 1920s, were told it was harmless and took their employers to court. Heavy."),
        b("Unbroken", "Laura Hillenbrand", 470, [.history, .memoir], "An Olympic runner survives the Pacific war. Louis Zamperini's plane went down in 1943, and he faced weeks on a raft and then prison camps. Heavy."),
        b("The Color of Law", "Richard Rothstein", 350, [.society, .history], "How government rules segregated American cities. Rothstein covers public housing, mortgages and zoning, and argues that it wasn't just private prejudice."),
        b("Random Family", "Adrian Nicole LeBlanc", 410, [.society], "Ten years with two young women in the Bronx. LeBlanc follows Coco and Jessica through love, children, drugs and prison."),
        b("Behind the Beautiful Forevers", "Katherine Boo", 260, [.society], "Life in a settlement beside Mumbai's airport. Boo follows families who sort garbage for a living, and a false accusation that upends one of them."),
        b("Hillbilly Elegy", "J. D. Vance", 270, [.memoir, .society], "A family in Ohio and Kentucky. Vance writes about his grandparents, his mother's addiction and his path to the Marines and Yale. Politically debated."),
        b("The Spirit Catches You and You Fall Down", "Anne Fadiman", 340, [.society, .science], "A Hmong child, her doctors and a gap between them. Lia Lee had epilepsy, and her parents and her California doctors understood it in very different ways."),
        b("Automating Inequality", "Virginia Eubanks", 270, [.society, .technology], "What happens when software decides who gets help. Eubanks reports on welfare in Indiana, housing in Los Angeles and child services in Pittsburgh."),
        b("Mountains Beyond Mountains", "Tracy Kidder", 320, [.society, .science], "A doctor who tried to treat everyone. Kidder follows Paul Farmer from Haiti to Peru and Russia as he fights tuberculosis and HIV."),
        b("Sister Outsider", "Audre Lorde", 190, [.society, .philosophy], "Essays and speeches on difference and anger. Lorde, a poet, writes about race, gender, sexuality and why silence doesn't protect you."),
        b("The Fire Next Time", "James Baldwin", 110, [.society, .memoir], "Two letters on race and faith in America. One is to his nephew, and the other covers his teenage years as a preacher and the Nation of Islam."),
        b("Bad Feminist", "Roxane Gay", 320, [.society, .memoir], "Essays on culture, with contradictions left in. Gay covers movies, books, race, Scrabble tournaments and the things she loves but shouldn't."),
        b("Poverty, by America", "Matthew Desmond", 290, [.society, .money], "Why poverty lasts, and who gains from it. Desmond looks at low wages, high rents and tax breaks that mostly help people who are better off."),
        b("Nothing to Envy", "Barbara Demick", 320, [.society, .history], "Six ordinary lives in North Korea. Demick interviewed people who escaped from one city and describes love, hunger and doubt under the regime."),
        b("The Obstacle Is the Way", "Ryan Holiday", 220, [.philosophy, .habits], "Stoic ideas through stories of setbacks. Holiday uses Rockefeller, Amelia Earhart and others to cover perception, action and will."),
        b("A Guide to the Good Life", "William B. Irvine", 320, [.philosophy, .habits], "Stoicism as something to practice daily. Irvine explains exercises such as imagining loss and letting go of what you can't control."),
        b("Discourses", "Epictetus", 300, [.philosophy, .habits], "A former slave on what is and isn't up to you. A student wrote down his lessons, and they're direct, funny and often stern."),
        b("The Courage to Be Disliked", "Ichiro Kishimi and Fumitake Koga", 290, [.philosophy, .mind], "Adler's ideas as a conversation. A young man argues with a philosopher over five nights about the past, approval and freedom."),
        b("The Problems of Philosophy", "Bertrand Russell", 170, [.philosophy], "What we can know, in a short introduction. Russell starts with whether the table in front of him is real, and ends on why philosophy is worth doing."),
        b("What Does It All Mean?", "Thomas Nagel", 110, [.philosophy], "Nine big questions in a hundred pages. They include other minds, free will, right and wrong, death and the meaning of life."),
        b("Think", "Simon Blackburn", 320, [.philosophy], "A proper introduction to the main problems. Blackburn covers knowledge, mind, free will, God and reasoning with help from Descartes, Hume and others."),
        b("The Bhagavad Gita", "Translated by Eknath Easwaran", 290, [.philosophy], "A talk about duty on the eve of a battle. Arjuna doesn't want to fight his own family, and Krishna answers with teachings on action and devotion."),
        b("Siddhartha", "Hermann Hesse", 150, [.fiction, .philosophy], "A young man leaves home to find wisdom. He tries fasting, riches and love in ancient India before he learns to listen to a river."),
        b("The Art of Living", "Thich Nhat Hanh", 210, [.philosophy, .habits], "Seven ideas for living with less fear. He covers emptiness, impermanence, craving and letting go, with short practices for each."),
        b("When Things Fall Apart", "Pema Chodron", 150, [.philosophy, .mind], "A Buddhist nun on staying with difficulty. Chodron suggests staying with fear and grief instead of running, and being kind to yourself."),
        b("Plato at the Googleplex", "Rebecca Newberger Goldstein", 460, [.philosophy, .society], "Plato goes on a modern book tour. Goldstein puts him on a talk show and at Google's offices, between chapters on his real ideas."),
        b("The Second Mountain", "David Brooks", 350, [.philosophy, .society], "Commitment as what comes after success. Brooks covers marriage, work, faith and community, along with a low point in his own life."),
        b("On the Shortness of Life", "Seneca", 110, [.philosophy], "Life is long enough, if you use it. Seneca looks at how people give their time away to work, status and worry."),
        b("Consider the Lobster", "David Foster Wallace", 340, [.creativity, .society], "Essays on food, language and politics. Wallace visits a Maine festival, a radio host and a presidential campaign, with plenty of footnotes."),
        b("Keep Going", "Austin Kleon", 220, [.creativity, .habits], "Ten ways to stay creative on dull days. Kleon suggests a daily routine, airplane mode, long walks and making gifts for people."),
        b("Making Comics", "Scott McCloud", 270, [.creativity, .design], "Storytelling in pictures, step by step. McCloud covers facial expressions, body language, pacing, words and tools."),
        b("Save the Cat!", "Blake Snyder", 200, [.creativity], "A screenwriter's beat sheet for stories. Snyder breaks films into fifteen beats and ten story types, and the title refers to making a hero likable."),
        b("Story", "Robert McKee", 470, [.creativity], "A detailed study of how stories are built. McKee covers structure, scenes, character and dialogue, with close readings of films such as Chinatown."),
        b("Steering the Craft", "Ursula K. Le Guin", 170, [.creativity], "Writing exercises on sound and sentences. Le Guin covers rhythm, point of view, tense and cutting, for writers alone or in a group."),
        b("Camera Lucida", "Roland Barthes", 120, [.creativity, .philosophy], "Why some photographs wound us. Barthes wrote it after his mother's death, and looks for her in one picture from her childhood."),
        b("Understanding Exposure", "Bryan Peterson", 180, [.creativity, .technology], "Light, aperture and shutter speed made clear. Peterson shows how the three work together with paired photos taken at different settings."),
        b("The Photographer's Eye", "Michael Freeman", 190, [.creativity, .design], "Composition for digital photographers. Freeman covers framing, balance, lines, light and timing, with diagrams over real photos."),
        b("The Story of Art", "E. H. Gombrich", 690, [.creativity, .history], "The best-known introduction to art history. Gombrich goes from cave paintings to the twentieth century in plain language, with pictures of what he discusses."),
        b("How Music Works", "David Byrne", 350, [.creativity, .technology], "How places, tools and money shape songs. Byrne, of Talking Heads, covers recording, performing, contracts and starting your own scene."),
        b("Angela's Ashes", "Frank McCourt", 360, [.memoir, .history], "A poor childhood in Limerick, told with humor. McCourt's father drinks away the wages while his mother keeps the family going, and it won a Pulitzer Prize. Heavy."),
        b("The Color of Water", "James McBride", 330, [.memoir, .society], "A son's tribute to his mother. She was a rabbi's daughter who raised twelve Black children in New York, and her own voice tells half the book."),
        b("A Long Way Gone", "Ishmael Beah", 230, [.memoir, .history], "A former child soldier's story. Beah was separated from his family in Sierra Leone at twelve, made to fight at thirteen and later rehabilitated. Heavy."),
        b("Finding Me", "Viola Davis", 290, [.memoir], "An actor's hard road to herself. Davis writes about poverty and abuse in Rhode Island, and how acting gave her a way out. Heavy."),
        b("Solito", "Javier Zamora", 400, [.memoir, .society], "A nine-year-old's journey from El Salvador. He set out in 1999 to join his parents, and strangers on the route became a kind of family."),
        b("The Sixth Man", "Andre Iguodala with Carvell Wallace", 250, [.memoir, .body], "Basketball, business and speaking up. Iguodala writes about growing up in Illinois, his NBA titles with Golden State and life after the game."),
        b("Black Boy", "Richard Wright", 450, [.memoir, .society], "Growing up hungry for books in the Jim Crow South. Wright covers hunger, violence and his move north to Chicago, where he starts to write."),
    ]
}

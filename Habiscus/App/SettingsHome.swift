import SwiftUI

/// One page in Settings: where it is listed, what it says beside its name, and the words that find it.
private struct Place: Identifiable {
    var title: String, icon: String, color: Color
    /// Other words people might look for.
    var words = ""
    /// The page it is found on. Set for pages that only show up in a search.
    var within: String?
    var value: String?
    var page: () -> AnyView
    var id: String { title }

    init(_ title: String, _ icon: String, _ color: Color, _ words: String = "", in within: String? = nil, value: String? = nil, @ViewBuilder page: @escaping () -> some View) {
        (self.title, self.icon, self.color, self.words, self.within, self.value) = (title, icon, color, words, within, value)
        self.page = { AnyView(page()) }
    }

    /// Every typed word has to start a word in the name or the hints.
    func matches(_ typed: [Substring]) -> Bool {
        let all = "\(title) \(within ?? "") \(words)".lowercased().split { !$0.isLetter && !$0.isNumber }
        return typed.allSatisfy { t in all.contains { $0.hasPrefix(t) } }
    }
}

struct SettingsView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var type
    @State private var peek = Peek()
    @State private var notifications = UNAuthorizationStatus.authorized
    @State private var typed = ""
    @State private var resetting = false
    @State private var erasing = false
    @FocusState private var searching: Bool

    private func setUpAgain() { router.setup = true }

    private var groups: [(String, [Place])] {
        let s = store.settings, habits = s.goals.habits.count
        let on = s.reminders.filter { $0.on && ($0.kind != .outfitPhoto || s.outfitPhotos) }.count
        return [
            ("Every day", [
                Place("Daily goals", "target", Palette.moss, "water reading pages minutes chapters full day tasks gallon ounces") { GoalsForm() },
                Place("Habits", "checklist", Palette.plum, "add edit delete pause streak", value: habits == 0 ? nil : "\(habits)") { HabitsForm() },
                Place("Reminders", "bell.fill", Palette.sun, "notifications alerts times", value: on == 0 ? "Off" : "\(on) on") { RemindersForm() },
                Place("Today screen", "rectangle.grid.1x2.fill", Palette.water, "home cards order hide") { TodayForm() },
            ]),
            ("Your plan", [
                Place("Challenge", "flag.fill", Palette.petal, "75 hard day 1 start date restart miss rule midnight new day") { ChallengeForm() },
                Place("Food plan", "fork.knife", Palette.pear, "calories protein carbs fiber diet lose weight goal targets") { FoodPlanForm() },
                Place("Workouts", "dumbbell.fill", Palette.bark, "routine exercise outdoor run walk gym home equipment import") { RoutinesForm() },
                Place("Books", "book.fill", Palette.stone, "interests suggestions reading categories nonfiction") { InterestsForm() },
                Place("Weight and height", "scalemass.fill", Palette.clay, "goal pounds kilograms kg lb body units") { BodyForm() },
            ]),
            ("App", [
                Place("Look and sound", "circle.lefthalf.filled", Palette.moss, "dark mode light theme appearance volume mute voices haptics vibration touch", value: s.appearance.label) { LookForm() },
                Place("App icon", "app.fill", Palette.petal, "creature home") { AppIconForm() },
                Place("Privacy and backups", "lock.fill", Palette.stone, "data icloud files reinstall export") { PrivacyForm() },
            ]),
            ("About", [
                Place("Health and safety", "cross.case.fill", Palette.clay, "medical advice doctor sources 988 help") { HealthPage() },
                Place("Credits", "heart.fill", Palette.petal, "licence license font sources about version github author") { CreditsPage() },
            ]),
        ]
    }

    /// Pages one step further in, for searching.
    private var inner: [Place] {
        [
            Place("Cards on Today", "rectangle.grid.1x2.fill", Palette.water, "hide show order reorder quick tools", in: "Today screen") { TodayCardsForm() },
            Place("Daily snapshot", "text.book.closed.fill", Palette.water, "journal summary", in: "Today screen") { SnapshotForm() },
            Place("Mood words", "sun.max.fill", Palette.sun, "feelings names", in: "Today screen") { MoodForm() },
            Place("Water amounts and bottle", "drop.fill", Palette.water, "ounces oz ml size units quick add buttons intervals", in: "Daily goals") { WaterForm() },
            Place("Diets", "leaf.fill", Palette.pear, "vegan vegetarian halal kosher gluten allergy nut", in: "Food plan") { DietsForm() },
            Place("Numbers and targets", "number", Palette.pear, "calories protein carbs fiber track", in: "Food plan") { NumbersForm() },
            Place("Guess food from photos", "camera.viewfinder", Palette.pear, "ai apple intelligence camera estimate calories picture", in: "Food plan") { FoodPlanForm() },
            Place("Meals and dining hall", "building.2.fill", Palette.pear, "michigan menu breakfast lunch dinner mosher", in: "Food plan") { MealsForm() },
            Place("Rules and foods to avoid", "hand.raised.fill", Palette.pear, "own sugar soda", in: "Food plan") { FoodRulesForm() },
            Place("What Habiscus can pick", "shuffle", Palette.bark, "exercises avoid never kinds", in: "Workouts") { PickingForm() },
        ]
    }

    var body: some View {
        let words = typed.lowercased().split { !$0.isLetter && !$0.isNumber }
        NavigationStack {
            ScrollView {
                HillHeader(title: "Settings", cast: [.init(kind: .outdoor, awake: true)], peek: peek)
                VStack(alignment: .leading, spacing: 8) {
                    search
                    if words.isEmpty {
                        if notifications == .denied {
                            Button("Turn on notifications in iPhone Settings") { UIApplication.shared.open(URL(string: UIApplication.openNotificationSettingsURLString)!) }
                                .foregroundStyle(Palette.moss).frame(maxWidth: .infinity, minHeight: 32, alignment: .leading).tile()
                        }
                        ForEach(groups, id: \.0) { g in
                            heading(g.0)
                            rows(g.1)
                        }
                        heading("Start over")
                        startOver
                    } else {
                        let found = (groups.flatMap(\.1) + inner).filter { $0.matches(words) }
                        if found.isEmpty { Nobody(title: "Nothing found", kind: .reading, text: "Try another word.") } else { rows(found) }
                    }
                }
                .padding(.horizontal, 14).padding(.bottom, 10)
            }
            .ignoresSafeArea(edges: .top).sharpHill(168, peek: peek).background(Palette.page)
            .navigationTitle("Settings").toolbarVisibility(.hidden, for: .navigationBar)
            #if DEBUG
            .navigationDestination(isPresented: .constant(Demo.value("-icons") != nil)) { AppIconForm() }
            .navigationDestination(isPresented: .constant(Demo.value("-set") != nil)) { Demo.page.task { await Demo.scroll() } }
            .navigationDestination(isPresented: .constant(Demo.importing)) { RoutinesForm() }
            .onAppear { if let f = Demo.value("-find") { typed = f } }
            #endif
            .task { notifications = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus }
        }
    }

    private var search: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Palette.soft).accessibilityHidden(true)
            TextField("Find a setting", text: $typed).focused($searching).submitLabel(.done).autocorrectionDisabled()
            if !typed.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { Feedback.play(.back); typed = ""; searching = false }
                    .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(Palette.soft).frame(width: 44, height: 44).contentShape(.rect).padding(.trailing, -12)
            }
        }
        .padding(.horizontal, 14).frame(minHeight: 44).background(Palette.well, in: .capsule).contentShape(.capsule)
        .onTapGesture { searching = true }
    }

    private func heading(_ t: String) -> some View {
        Text(t).crayon(.headline).foregroundStyle(Palette.ink).padding(.leading, 14).padding(.top, 8).accessibilityAddTraits(.isHeader)
    }

    private func rows(_ places: [Place]) -> some View {
        VStack(spacing: 0) {
            ForEach(places) { p in
                NavigationLink { p.page() } label: {
                    HStack(spacing: 12) {
                        badge(p.icon, p.color)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(p.title).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                            if let w = p.within { Text("In \(w)").font(.footnote).foregroundStyle(Palette.soft) }
                            if type.isAccessibilitySize, let v = p.value { Text(v).font(.subheadline).foregroundStyle(Palette.soft) }
                        }
                        Spacer(minLength: 8)
                        if !type.isAccessibilitySize, let v = p.value { Text(v).font(.subheadline).foregroundStyle(Palette.soft).lineLimit(1) }
                        Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(Palette.soft)
                    }
                    .frame(minHeight: 46).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(p.title).accessibilityValue(p.value ?? p.within.map { "In \($0)" } ?? "").accessibilityAddTraits(.isButton)
                if p.id != places.last?.id { Divider().padding(.leading, 44) }
            }
        }
        .padding(.vertical, -6).tile()
    }

    private func badge(_ icon: String, _ c: Color) -> some View {
        Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(c).frame(width: 32, height: 32).background(c.opacity(0.14), in: .circle).accessibilityHidden(true)
    }

    private var startOver: some View {
        VStack(spacing: 0) {
            Button { Feedback.play(.tap); setUpAgain() } label: { action("Go through setup again", "arrow.counterclockwise", Palette.moss, text: Palette.ink) }
            Divider().padding(.leading, 44)
            Button(role: .destructive) { Feedback.play(.tap); resetting = true } label: { action("Reset", "trash.fill", Palette.red, text: Palette.red) }
                .confirmationDialog("Reset Habiscus?", isPresented: $resetting, titleVisibility: .visible) {
                    Button("Reset settings", role: .destructive) { store.resetSettings(); setUpAgain() }
                    Button("Erase everything", role: .destructive) { erasing = true }
                } message: { Text("Resetting settings also clears your habits and workout routines. Your days, photos and books stay unless you erase everything.") }
                .alert("Erase everything?", isPresented: $erasing) {
                    Button("Erase", role: .destructive) { store.eraseEverything(); setUpAgain() }
                    Button("Cancel", role: .cancel) {}
                } message: { Text("This deletes every day, photo and book from this iPhone. It can't be undone.") }
        }
        .buttonStyle(.plain).padding(.vertical, -6).tile()
    }
    private func action(_ t: String, _ icon: String, _ c: Color, text: Color) -> some View {
        HStack(spacing: 12) { badge(icon, c); Text(t).foregroundStyle(text); Spacer(minLength: 0) }.frame(minHeight: 46).contentShape(.rect)
    }
}

/// The app's name with all six creatures standing under it.
struct Logo: View {
    var body: some View {
        VStack(spacing: -4) {
            Text("Habiscus").crayon(.largeTitle).foregroundStyle(Palette.sky).dynamicTypeSize(...DynamicTypeSize.xLarge)
            HStack(alignment: .bottom, spacing: -12) {
                ForEach(TaskKind.allCases) { t in
                    PlayfulCritter(kind: t, awake: true, size: 70, onHill: true, grass: false).accessibilityHidden(true)
                }
            }
        }
        .frame(maxWidth: .infinity).padding(.top, 14).padding(.bottom, 10)
        .background { Hillside(cut: 112, lights: false) }
        .clipShape(.rect(cornerRadius: 22))
    }
}

/// Who and what Habiscus is built from.
struct CreditsPage: View {
    var body: some View {
        Form {
            Section { Logo() }.listRowInsets(.init()).listRowBackground(Color.clear)
            Section {
                credit("Made by Yohan Park", "Source code on GitHub, MIT license", "https://github.com/yypark120/habiscus")
                credit("Inspired by 75 Hard", "Created by Andy Frisella", Credit.link)
                credit("Grandstander", "Title font, SIL Open Font License", "https://github.com/Etcetera-Type-Co/Grandstander")
            }
            Section("Food") {
                credit("Michigan Dining", "Menus and nutrition facts", "https://dining.umich.edu")
                credit("USDA FNDDS 2021–2023", "Food facts, public domain", "https://www.ars.usda.gov/nea/bhnrc/fsrg")
                credit("Nutrition5k", "Photo guesses, CC BY 4.0", "https://github.com/google-research-datasets/Nutrition5k")
            }
            Section {} footer: { Note("Habiscus is not affiliated with 75 Hard, the University of Michigan or Michigan Dining.") }
        }
        .formPage().snug().barTitle("Credits")
    }

    private func credit(_ title: String, _ about: String, _ url: String) -> some View {
        Link(destination: URL(string: url)!) {
            VStack(alignment: .leading, spacing: 1) { Text(title).foregroundStyle(Palette.moss); Text(about).font(.subheadline).foregroundStyle(Palette.soft) }.multilineTextAlignment(.leading)
        }
        .accessibilityHint("Opens in your browser")
    }
}

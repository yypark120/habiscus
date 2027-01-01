import SwiftUI

/// A short safety line with a way to the full page. Needs a navigation stack around it.
struct HealthNote: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Note(text).font(.footnote).foregroundStyle(Palette.soft).fixedSize(horizontal: false, vertical: true)
            NavigationLink { HealthPage() } label: { Text("Health and safety").font(.footnote.weight(.semibold)).foregroundStyle(Palette.moss).frame(minHeight: 44).contentShape(.rect) }.buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The same line at the end of a form, in small print under the last card.
struct HealthSection: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View { Section {} footer: { HealthNote(text) } }
}

/// Where the challenge comes from.
struct Credit: View {
    static let link = "https://andyfrisella.com/pages/75hard-info"
    var body: some View {
        Section {} footer: {
            VStack(spacing: 2) {
                Note("Inspired by the 75 Hard challenge, created by Andy Frisella. Habiscus is not affiliated with it.").font(.footnote).foregroundStyle(Palette.soft).fixedSize(horizontal: false, vertical: true)
                Link(destination: URL(string: Self.link)!) { Text("About 75 Hard").font(.footnote.weight(.semibold)).foregroundStyle(Palette.moss).frame(minHeight: 44).contentShape(.rect) }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
        }
    }
}

/// What the app's numbers are, what they aren't, and where they come from.
struct HealthPage: View {
    static let short = "Habiscus gives general guidelines for healthy adults. It is not medical advice, and it doesn't diagnose or treat anything."
    static let ask = "Talk to a doctor before you start if you are under 18 or pregnant, have a health condition, take medication, or have had an eating disorder."

    var body: some View {
        Form {
            Section("Before you start") {
                Note(Self.short)
                Note(Self.ask)
                Note("75 Hard is a strict challenge, not a medical program. You can lower any goal, or turn it off, in Daily goals.")
            }
            Section("Water") {
                Note("The app starts at 64 oz. The original challenge asks for a gallon, which is more than most people need. Spread it out, and don't drink a lot at once.")
                Note("Ask a doctor about your goal if you have heart, kidney or liver disease, or take water pills or antidepressants. Some of these make low blood sodium more likely.")
                Note("Headache, nausea or confusion after drinking a lot of water can mean low sodium. Get medical help.")
            }
            Section("Workouts") {
                Note("Plans are general and don't know your injuries. Use weights you can control, and rest when you need to.")
                Note("Stop if you get chest pain, dizziness, faintness, trouble breathing or sharp joint pain. Call emergency services if chest pain or trouble breathing doesn't pass.")
            }
            Section("Food and weight") {
                Note("Calorie, protein, carb and fiber targets are estimates from your height and weight. Your real needs can be quite different.")
                Note("Menu facts and photo guesses can be wrong. For an allergy, always check the label or ask the staff.")
                Note("Strict diets such as keto don't suit everyone. Ask a doctor first if you have diabetes or kidney disease, or take medicine for blood sugar or blood pressure.")
                Note("Diet labels come from Michigan Dining. Habiscus can't check halal or kosher certification, or cross-contact.")
                Note("If counting food or weighing yourself makes you anxious, turn those numbers off in Food plan and hide the weight card on Today.")
            }
            Section("Mood") {
                Note("The mood check-in is a diary, not a screening.")
                Note("If you are struggling or thinking about hurting yourself in the US, call or text 988 at any time. Elsewhere, call your local emergency number.")
                Link("Call 988", destination: URL(string: "tel:988")!)
            }
            Section {
                source("The 75 Hard challenge", "Andy Frisella", Credit.link)
                source("Lean mass from height and weight", "Boer, 1984", "https://pubmed.ncbi.nlm.nih.gov/6496691/")
                source("Protein for active people", "International Society of Sports Nutrition, 2017", "https://pubmed.ncbi.nlm.nih.gov/28642676/")
                source("Fiber, carbs and fat", "National Academies, 2005", "https://nap.nationalacademies.org/read/10490/chapter/9")
                source("Everyday water needs", "National Academies, 2004", "https://www.nationalacademies.org/news/2004/02/report-sets-dietary-intake-levels-for-water-salt-and-potassium-to-maintain-health-and-reduce-chronic-disease-risk")
                source("Low blood sodium", "MedlinePlus", "https://medlineplus.gov/ency/article/000394.htm")
                source("Antidepressants and sodium", "Research review, 2014", "https://pubmed.ncbi.nlm.nih.gov/24926764/")
                source("How much activity adults need", "CDC", "https://www.cdc.gov/physical-activity-basics/guidelines/adults.html")
                source("Losing weight at a steady pace", "CDC", "https://www.cdc.gov/healthy-weight-growth/losing-weight/index.html")
            } header: { Text("Sources") } footer: {
                Note("Resting burn uses the Katch-McArdle formula: 370 + 21.6 × lean mass in kilograms. Food facts come from Michigan Dining and the USDA.")
            }
        }
        .formPage().navigationTitle("Health and safety").navigationBarTitleDisplayMode(.inline)
    }

    private func source(_ title: String, _ who: String, _ url: String) -> some View {
        Link(destination: URL(string: url)!) {
            VStack(alignment: .leading) { Text(title); Text(who).font(.subheadline).foregroundStyle(Palette.soft) }
        }
        .foregroundStyle(Palette.moss).accessibilityHint("Opens in your browser")
    }
}

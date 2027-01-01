import Charts
import SwiftUI

struct JourneyView: View {
    enum Page: String, CaseIterable { case days = "Days", lapse = "Timelapse", weight = "Weight", books = "Books" }
    @State private var peek = Peek()
    @Environment(Router.self) private var router
    @Environment(Store.self) private var store
    private var pages: [Page] { Page.allCases.filter { $0 != .weight || store.settings.isShown(QuickTool.weight) } }

    private var cast: [HillHeader<EmptyView>.Actor] {
        switch router.journey {
        case .books: [.init(kind: .reading, awake: true)]
        case .lapse: [.init(kind: .photo, awake: true)]
        default: [TaskKind.water, .outdoor, .diet].map { .init(kind: $0, awake: true, size: 76) }
        }
    }

    init() {
        #if DEBUG
        if let p = Demo.value("-page").flatMap(Page.init) { Router.shared.journey = p }
        #endif
    }

    var body: some View {
        @Bindable var router = router
        NavigationStack {
            ScrollView {
                HillHeader(title: "Journey", cast: cast, peek: peek)
                VStack(spacing: 8) {
                    Segments("View", selection: $router.journey, pages.map { ($0, $0.rawValue) })
                    ZStack(alignment: .top) {
                        switch router.journey {
                        case .days: DaysPage().transition(.opacity)
                        case .lapse: TimelapsePage().transition(.opacity)
                        case .weight: WeightPage().transition(.opacity)
                        case .books: VStack(spacing: 8) { BooksPage() }.transition(.opacity)
                        }
                    }
                    .animation(.smooth(duration: 0.3), value: router.journey)
                }
                .padding(.horizontal, 14).padding(.bottom, 10)
            }
            .onChange(of: pages, initial: true) { if !pages.contains(router.journey) { router.journey = .days } }
            .ignoresSafeArea(edges: .top).sharpHill(168, peek: peek).background(Palette.page)
            .navigationTitle("Journey").toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { DayDetail(key: $0) }
        }
    }
}

private struct DaysPage: View {
    @Environment(Store.self) private var store

    var body: some View {
        let keys = store.days.values.filter { $0.snapshot != nil || ($0.key < store.today && $0.hasContent) }.map(\.key).sorted(by: >)
        VStack(spacing: 8) {
            map
            if keys.isEmpty {
                Nobody(title: "No snapshots yet", kind: .photo, text: "Save one from Today. If you forget, the day is saved for you.")
            }
            if !keys.isEmpty {
                VStack(spacing: 6) {
                    ForEach(keys.prefix(4), id: \.self) { k in
                        DayRow(key: k)
                        if k != keys.prefix(4).last { Divider() }
                    }
                }
                .tile()
                if keys.count > 4 {
                    NavigationLink {
                        List { ForEach(keys, id: \.self) { DayRow(key: $0) }.listRowBackground(Palette.card) }.formPage().navigationTitle("All days").navigationBarTitleDisplayMode(.inline)
                    } label: { Text("All \(keys.count) days").font(.subheadline.weight(.medium)).frame(maxWidth: .infinity, minHeight: 28) }
                    .buttonStyle(.glass)
                }
            }
        }
    }

    /// 75 spots. Each full day adds a creature, and a missed day leaves one asleep.
    private var map: some View {
        let c = store.challenge
        let gap = max(0, Day.distance(from: c.start, to: store.today))
        let past = (0...gap).map { Day.adding($0, to: c.start) }.filter { $0 <= store.today }
        let filled = past.map { k in store.days[k]?.isComplete == true ? 1 : k == store.today ? 2 : 0 }
        let left = max(0, Challenge.length - c.completed - (filled.contains(2) ? 1 : 0))
        let spots = filled + Array(repeating: 3, count: left)
        return Card(title: "\(c.completed) of 75 days") {
            LazyVGrid(columns: Array(repeating: .init(.flexible(), spacing: 3), count: 15), spacing: 3) {
                ForEach(spots.indices, id: \.self) { i in
                    Group {
                        switch spots[i] {
                        case 1: Critter(kind: TaskKind.allCases[i % 6], awake: true).scaleEffect(1.5)
                        case 0: Critter(kind: TaskKind.allCases[i % 6], awake: false).compositingGroup().scaleEffect(1.5).opacity(0.45)
                        case 2: Image(systemName: "circle.dotted.circle").font(.system(size: 18)).foregroundStyle(Palette.sun)
                        default: Circle().fill(Palette.well).frame(width: 7)
                        }
                    }
                    .frame(height: 22)
                }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("\(c.completed) full days, \(c.missed.count) missed")
        }
    }
}

/// One day on one line.
private struct DayRow: View {
    var key: String
    @Environment(Store.self) private var store
    var body: some View {
        let d = store.log(key), f = d.snapshot?.fields ?? store.settings.snapshotFields
        NavigationLink(value: key) {
            HStack(spacing: 10) {
                if f.contains(.progressPhoto), let p = d.progressPhoto { StoredPhoto(name: p, maxPixels: 200).frame(width: 38, height: 44).clipShape(.rect(cornerRadius: 10)) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(Challenge.number(for: key, settings: store.settings, days: store.days).map { "Day \($0)" } ?? "Before day 1").font(.subheadline.weight(.semibold))
                    Text(key.dayTitle).font(.footnote).foregroundStyle(Palette.soft)
                }
                Spacer()
                if f.contains(.mood), let m = d.mood { Image(systemName: m.symbol).symbolRenderingMode(.hierarchical).foregroundStyle(m.color).accessibilityLabel("Mood: \(store.settings.name(m))") }
                Text("\(d.doneCount) of \(d.neededCount)").font(.subheadline.weight(.semibold)).foregroundStyle(d.isComplete ? Palette.moss : Palette.soft)
            }
            .foregroundStyle(Palette.ink).frame(minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct DayDetail: View {
    var key: String
    @State var editing = false
    @State private var sheet: Router.Sheet?
    var body: some View {
        ScrollView {
            VStack(spacing: 14) { if editing { DayCards(key: key) { sheet = $0 } } else { SnapshotCard(key: key) } }.padding(16)
        }
        .background(Palette.page).pageSounds()
        .navigationTitle(key.dayTitle).navigationBarTitleDisplayMode(.inline)
        .toolbar { Button(editing ? "Done" : "Edit") { withAnimation { editing.toggle() } } }
        .sheet(item: $sheet) { SheetView(sheet: $0) }
    }
}

private struct TimelapsePage: View {
    @Environment(Store.self) private var store
    @State private var outfit = false
    @State private var at = 0.0
    @State private var playing = false
    @AppStorage("lapseSpeed") private var fps = 4

    var body: some View {
        let path: KeyPath<DayLog, String?> = outfit && store.settings.outfitPhotos ? \.outfitPhoto : \.progressPhoto
        let frames = store.days.values.filter { $0[keyPath: path] != nil }.sorted { $0.key < $1.key }
        let i = min(Int(at.rounded()), max(frames.count - 1, 0))
        VStack(spacing: 10) {
            if store.settings.outfitPhotos { Segments("Photos", selection: $outfit, [(false, "Progress"), (true, "Outfits")]) }
            if frames.isEmpty {
                Nobody(title: "No photos yet", kind: .photo, text: "Each day's photo becomes a frame here.")
            } else {
                let d = frames[i]
                Color.clear.aspectRatio(3 / 4, contentMode: .fit).frame(maxHeight: store.settings.outfitPhotos ? 400 : 440)
                    .overlay { StoredPhoto(name: d[keyPath: path], maxPixels: 1200).accessibilityLabel("\(outfit ? "Outfit" : "Progress") photo") }
                    .clipShape(.rect(cornerRadius: 26))
                    .overlay(alignment: .bottomLeading) {
                        VStack(alignment: .leading) {
                            Text(Challenge.number(for: d.key, settings: store.settings, days: store.days).map { "Day \($0)" } ?? "Before day 1").font(.headline)
                            Text([d.key.dayTitle, store.settings.isShown(QuickTool.weight) ? d.weight.map(store.settings.bodyUnit.text) : nil].compactMap { $0 }.joined(separator: " · ")).font(.subheadline)
                        }
                        .monospacedDigit().padding(.horizontal, 16).padding(.vertical, 10).glassEffect(.regular, in: .rect(cornerRadius: 18)).padding(12)
                    }
                if frames.count > 1 {
                    HStack(spacing: 14) {
                        Button(playing ? "Pause" : "Play", systemImage: playing ? "pause.fill" : "play.fill") {
                            if !playing, i == frames.count - 1 { at = 0 }
                            Feedback.play(.tap); playing.toggle()
                        }
                        .labelStyle(.iconOnly).buttonStyle(MainButton()).buttonBorderShape(.circle).controlSize(.large)
                        Slider(value: $at, in: 0...Double(frames.count - 1), step: 1) { Text("Day") } onEditingChanged: { if $0 { playing = false } }
                        Menu("\(fps)/s") { Picker("Speed", selection: $fps) { ForEach([2, 4, 8, 12], id: \.self) { Text("\($0) days a second").tag($0) } } }.buttonStyle(.glass)
                    }
                }
            }
        }
        .onChange(of: outfit) { at = 0; playing = false }
        .onDisappear { playing = false }
        .task(id: playing) {
            while playing, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1 / Double(fps)))
                guard !Task.isCancelled else { return }
                if Int(at.rounded()) < frames.count - 1 { at += 1 } else { playing = false }
            }
        }
    }
}

private struct WeightPage: View {
    @Environment(Store.self) private var store

    private struct Point: Identifiable { var date: Date, lb: Double, avg: Double; var id: Date { date } }

    var body: some View {
        let logs = store.days.values.filter { $0.weight != nil }.sorted { $0.key < $1.key }
        let points = logs.map { d in
            let week = logs.filter { let g = Day.distance(from: $0.key, to: d.key); return g >= 0 && g < 7 }.compactMap(\.weight)
            return Point(date: Day.date(d.key), lb: d.weight!, avg: week.reduce(0, +) / Double(week.count))
        }
        if let last = points.last {
            let u = store.settings.bodyUnit, goal = store.settings.goalWeight
            let change = last.avg - store.settings.startWeight
            Card(title: "7-day average") {
                HStack(alignment: .firstTextBaseline) {
                    Text(u.text(last.avg)).font(.title.bold())
                    Note("\(change > 0 ? "+" : change < 0 ? "−" : "")\(u.text(abs(change))) since you started").font(.subheadline).foregroundStyle(Palette.soft)
                }
                if let goal { Note(abs(last.avg - goal) < 0.5 ? "At your goal of \(u.text(goal))" : "\(u.text(abs(last.avg - goal))) from your goal of \(u.text(goal))").font(.subheadline).foregroundStyle(Palette.soft) }
                Chart {
                    if let goal { RuleMark(y: .value("Goal", u.shown(goal))).foregroundStyle(Palette.sun).lineStyle(.init(lineWidth: 2, dash: [6, 5])) }
                    ForEach(points) { p in
                    PointMark(x: .value("Date", p.date), y: .value("Weight", u.shown(p.lb))).foregroundStyle(Palette.soft.opacity(0.75)).symbolSize(22)
                    LineMark(x: .value("Date", p.date), y: .value("Average", u.shown(p.avg))).foregroundStyle(Palette.moss).lineStyle(.init(lineWidth: 3, lineCap: .round)).interpolationMethod(.monotone)
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .dynamicTypeSize(...DynamicTypeSize.xxLarge) // date labels run into each other above this
                .frame(height: 220)
                HealthNote("Weight varies from day to day. Not medical advice.")
            }
        } else {
            Nobody(title: "No weigh-ins yet", kind: .main, text: "Your trend shows up here after the first one.")
        }
    }
}

import Charts
import SwiftUI

struct JourneyView: View {
    enum Page: String, CaseIterable { case days = "Days", lapse = "Timelapse", weight = "Weight", books = "Books" }
    @Environment(Router.self) private var router

    private var cast: [HillHeader<EmptyView>.Actor] {
        switch router.journey {
        case .books: [.init(kind: .reading, awake: true, size: 150)]
        case .lapse: [.init(kind: .photo, awake: true, size: 150)]
        default: TaskKind.allCases.map { .init(kind: $0, awake: true, size: 74) }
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
                HillHeader(title: "Journey", cast: cast)
                VStack(spacing: 16) {
                    Picker("View", selection: $router.journey) { ForEach(Page.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented)
                    switch router.journey {
                    case .days: DaysPage()
                    case .lapse: TimelapsePage()
                    case .weight: WeightPage()
                    case .books: BooksPage()
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
            .ignoresSafeArea(edges: .top).background(Palette.page)
            .navigationTitle("Journey").toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { DayDetail(key: $0) }
        }
    }
}

private struct DaysPage: View {
    @Environment(Store.self) private var store

    var body: some View {
        let keys = store.days.values.filter { $0.snapshot != nil || ($0.key < store.today && $0.hasContent) }.map(\.key).sorted(by: >)
        VStack(spacing: 16) {
            map
            if keys.isEmpty {
                Nobody(title: "No snapshots yet", kind: .photo, text: "Save one from Today. If you forget, the day is saved for you.")
            }
            LazyVStack(spacing: 14) {
                ForEach(keys, id: \.self) { k in
                    NavigationLink(value: k) { SnapshotCard(key: k, compact: true) }.buttonStyle(.plain)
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
            LazyVGrid(columns: Array(repeating: .init(.flexible(), spacing: 4), count: 10), spacing: 4) {
                ForEach(spots.indices, id: \.self) { i in
                    Group {
                        switch spots[i] {
                        case 1: Critter(kind: TaskKind.allCases[i % 6], awake: true).scaleEffect(1.5)
                        case 0: Critter(kind: TaskKind.allCases[i % 6], awake: false).scaleEffect(1.5).opacity(0.45)
                        case 2: Image(systemName: "circle.dotted.circle").foregroundStyle(Palette.sun)
                        default: Circle().fill(Palette.well).frame(width: 10)
                        }
                    }
                    .frame(height: 32)
                }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("\(c.completed) full days, \(c.missed.count) missed")
        }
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
        .background(Palette.page)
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
        let path: KeyPath<DayLog, String?> = outfit ? \.outfitPhoto : \.progressPhoto
        let frames = store.days.values.filter { $0[keyPath: path] != nil }.sorted { $0.key < $1.key }
        let i = min(Int(at.rounded()), max(frames.count - 1, 0))
        VStack(spacing: 14) {
            Picker("Photos", selection: $outfit) { Text("Progress").tag(false); Text("Outfits").tag(true) }.pickerStyle(.segmented)
            if frames.isEmpty {
                Nobody(title: "No photos yet", kind: .photo, text: "Each day's photo becomes a frame here.")
            } else {
                let d = frames[i]
                Color.clear.aspectRatio(3 / 4, contentMode: .fit)
                    .overlay { StoredPhoto(name: d[keyPath: path], maxPixels: 1200) }
                    .clipShape(.rect(cornerRadius: 26))
                    .overlay(alignment: .bottomLeading) {
                        VStack(alignment: .leading) {
                            Text(Challenge.number(for: d.key, settings: store.settings, days: store.days).map { "Day \($0)" } ?? "Before day 1").font(.headline)
                            Text([d.key.dayTitle, d.weight.map { "\($0.lbs) lb" }].compactMap { $0 }.joined(separator: " · ")).font(.subheadline)
                        }
                        .monospacedDigit().padding(.horizontal, 16).padding(.vertical, 10).glassEffect(.regular, in: .rect(cornerRadius: 18)).padding(12)
                    }
                if frames.count > 1 {
                    HStack(spacing: 14) {
                        Button(playing ? "Pause" : "Play", systemImage: playing ? "pause.fill" : "play.fill") {
                            if !playing, i == frames.count - 1 { at = 0 }
                            playing.toggle()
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
            let change = last.avg - store.settings.startWeight
            Card(title: "Weekly average") {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(last.avg.lbs) lb").font(.title.bold())
                    Text("\(change > 0 ? "+" : change < 0 ? "−" : "")\(abs(change).lbs) lb since you started").font(.subheadline).foregroundStyle(Palette.soft)
                }
                Chart(points) { p in
                    PointMark(x: .value("Date", p.date), y: .value("Pounds", p.lb)).foregroundStyle(Palette.soft.opacity(0.5)).symbolSize(22)
                    LineMark(x: .value("Date", p.date), y: .value("Average", p.avg)).foregroundStyle(Palette.moss).lineStyle(.init(lineWidth: 3, lineCap: .round)).interpolationMethod(.monotone)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 260)
                Text("Dots are single weigh-ins. The line averages the last seven days.").font(.footnote).foregroundStyle(Palette.soft)
            }
        } else {
            Nobody(title: "No weigh-ins yet", kind: .main, text: "Your trend shows up here after the first one.")
        }
    }
}

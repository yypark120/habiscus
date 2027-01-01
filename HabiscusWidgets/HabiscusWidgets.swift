import SwiftUI
import WidgetKit

@main
struct HabiscusWidgets: WidgetBundle {
    var body: some Widget { HomeWidget(); DayWidget(); WaterWidget() }
}

struct Moment: TimelineEntry {
    var date: Date
    var day: WidgetData.Day
    var look = "sun"
    var creature: String
}

struct Provider: TimelineProvider {
    /// Shown in the widget gallery, and before the app has been opened.
    static let sample = WidgetData.Day(begins: .distantPast, title: "Day 1", number: 1, done: 2, needed: 6,
        tasks: [("water", "Water", true), ("main", "Workout", false), ("outdoor", "Outdoor", true), ("diet", "Food", false), ("reading", "Reading", false), ("photo", "Photo", false)].map { .init(id: $0.0, label: $0.1, done: $0.2) },
        water: "40 of 64 oz", waterShare: 0.62)

    func moment(_ date: Date, _ g: WidgetData?) -> Moment { .init(date: date, day: g?.day(at: date) ?? Self.sample, look: g?.look ?? "sun", creature: WidgetData.creature(at: date)) }

    func placeholder(in context: Context) -> Moment { moment(Date(), nil) }
    func getSnapshot(in context: Context, completion: @escaping (Moment) -> Void) { completion(moment(Date(), context.isPreview ? nil : WidgetData.read())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Moment>) -> Void) {
        let g = WidgetData.read(), now = Date()
        completion(Timeline(entries: (g ?? WidgetData(days: [Self.sample])).moments(from: now).map { moment($0, g) }, policy: .atEnd))
    }
}

struct HomeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "home", provider: Provider()) { HomeView(now: $0) }
            .configurationDisplayName("Today").description("Your day, your checklist and a visitor.")
            .supportedFamilies([.systemSmall, .systemMedium]).contentMarginsDisabled()
    }
}
struct DayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "day", provider: Provider()) { DayView(now: $0) }
            .configurationDisplayName("Day count").description("Which day you're on, and what's done.")
            .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}
struct WaterWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "water", provider: Provider()) { WaterView(now: $0) }
            .configurationDisplayName("Water").description("How much you've had today.")
            .supportedFamilies([.accessoryCircular])
    }
}

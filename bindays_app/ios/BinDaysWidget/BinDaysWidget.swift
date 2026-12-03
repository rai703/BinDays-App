import SwiftUI
import WidgetKit

// MARK: - Shared data

/// App Group shared with the Flutter app (see HomeWidgetManager.appGroupId).
private let appGroupId = "group.com.bindays.app"

/// Key the Flutter side stores the payload JSON under.
private let dataKey = "bindays_widget_data"

/// Rows shown per week before collapsing the rest into "+N more".
private let maxRows = 4

private let accent = Color(red: 74 / 255, green: 149 / 255, blue: 117 / 255)

struct WidgetBin: Identifiable {
    let id = UUID()
    let date: Date
    let name: String
    let colour: Color
}

struct WidgetData {
    /// Nil when no address has been set up in the app.
    let location: String?
    let bins: [WidgetBin]

    static let empty = WidgetData(location: nil, bins: [])

    static let preview = WidgetData(
        location: "Home",
        bins: [
            WidgetBin(date: Date(), name: "General Waste", colour: .black),
            WidgetBin(
                date: Calendar.current.date(byAdding: .day, value: 7, to: Date())!,
                name: "Recycling", colour: .blue),
            WidgetBin(
                date: Calendar.current.date(byAdding: .day, value: 7, to: Date())!,
                name: "Food Waste", colour: .brown),
        ])

    private struct Payload: Decodable {
        struct Collection: Decodable {
            let date: String
            let bins: [Bin]
        }
        struct Bin: Decodable {
            let name: String
            let colour: Int64
        }
        let location: String?
        let collections: [Collection]
    }

    static func load() -> WidgetData {
        guard
            let json = UserDefaults(suiteName: appGroupId)?.string(forKey: dataKey),
            let data = json.data(using: .utf8),
            let payload = try? JSONDecoder().decode(Payload.self, from: data)
        else { return .empty }

        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"

        var bins: [WidgetBin] = []
        for collection in payload.collections {
            guard let date = formatter.date(from: collection.date) else { continue }
            for bin in collection.bins {
                bins.append(WidgetBin(date: date, name: bin.name, colour: Color(argb: bin.colour)))
            }
        }
        bins.sort { $0.date < $1.date }
        return WidgetData(location: payload.location, bins: bins)
    }

    /// Bins collected between [start] and [end] (inclusive, by day).
    func bins(from start: Date, to end: Date) -> [WidgetBin] {
        bins.filter { $0.date >= start && $0.date <= end }
    }
}

extension Color {
    init(argb: Int64) {
        let value = UInt32(truncatingIfNeeded: argb)
        self.init(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255,
            opacity: Double((value >> 24) & 0xFF) / 255)
    }
}

// MARK: - Weeks

/// Weeks run Monday to Sunday. "This week" starts from today.
struct Weeks {
    let today: Date
    let thisWeekEnd: Date
    let nextWeekStart: Date
    let nextWeekEnd: Date

    init(now: Date) {
        let calendar = Calendar.current
        today = calendar.startOfDay(for: now)
        // weekday: 1 = Sunday ... 7 = Saturday.
        let weekday = calendar.component(.weekday, from: today)
        let daysToSunday = (8 - weekday) % 7
        thisWeekEnd = calendar.date(byAdding: .day, value: daysToSunday, to: today)!
        nextWeekStart = calendar.date(byAdding: .day, value: 1, to: thisWeekEnd)!
        nextWeekEnd = calendar.date(byAdding: .day, value: 7, to: thisWeekEnd)!
    }

    func label(for date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDate(date, inSameDayAs: today) { return "Today" }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: today),
            calendar.isDate(date, inSameDayAs: tomorrow)
        {
            return "Tomorrow"
        }
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEE")
        return formatter.string(from: date)
    }
}

// MARK: - Timeline

struct BinEntry: TimelineEntry {
    let date: Date
    let data: WidgetData
}

struct BinProvider: TimelineProvider {
    func placeholder(in context: Context) -> BinEntry {
        BinEntry(date: Date(), data: .preview)
    }

    func getSnapshot(in context: Context, completion: @escaping (BinEntry) -> Void) {
        let data = WidgetData.load()
        completion(BinEntry(date: Date(), data: context.isPreview && data.location == nil ? .preview : data))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BinEntry>) -> Void) {
        let data = WidgetData.load()
        let now = Date()
        let calendar = Calendar.current
        // Redraw at the start of each of the next 7 days so "Today"/"Tomorrow"
        // and the week boundaries stay correct without the app running.
        var entries = [BinEntry(date: now, data: data)]
        for offset in 1...7 {
            if let day = calendar.date(
                byAdding: .day, value: offset, to: calendar.startOfDay(for: now))
            {
                entries.append(BinEntry(date: day, data: data))
            }
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

// MARK: - Views

struct BinRow: View {
    let bin: WidgetBin
    let weeks: Weeks

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(bin.colour)
                .frame(width: 12, height: 12)
                .overlay(Circle().stroke(Color.secondary.opacity(0.4), lineWidth: 1))
            Text(bin.name)
                .font(.footnote)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(weeks.label(for: bin.date))
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(1)
        }
    }
}

struct WeekSection: View {
    let title: String
    let bins: [WidgetBin]
    let weeks: Weeks

    var body: some View {
        let shown = bins.count > maxRows ? Array(bins.prefix(maxRows - 1)) : bins
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.footnote.bold())
                .foregroundColor(accent)
            if bins.isEmpty {
                Text("No collections")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            } else {
                ForEach(shown) { BinRow(bin: $0, weeks: weeks) }
                if shown.count < bins.count {
                    Text("+\(bins.count - shown.count) more")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct WidgetChrome<Content: View>: View {
    let data: WidgetData
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(data.location ?? "BinDays")
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(1)
            if data.location == nil {
                Text("Open BinDays to add your address")
                    .font(.footnote)
            } else {
                content()
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetBackground()
    }
}

struct ThisWeekView: View {
    let entry: BinEntry

    var body: some View {
        let weeks = Weeks(now: entry.date)
        WidgetChrome(data: entry.data) {
            WeekSection(
                title: "This week",
                bins: entry.data.bins(from: weeks.today, to: weeks.thisWeekEnd),
                weeks: weeks)
        }
    }
}

struct TwoWeekView: View {
    let entry: BinEntry

    var body: some View {
        let weeks = Weeks(now: entry.date)
        WidgetChrome(data: entry.data) {
            HStack(alignment: .top, spacing: 12) {
                WeekSection(
                    title: "This week",
                    bins: entry.data.bins(from: weeks.today, to: weeks.thisWeekEnd),
                    weeks: weeks)
                Divider()
                WeekSection(
                    title: "Next week",
                    bins: entry.data.bins(from: weeks.nextWeekStart, to: weeks.nextWeekEnd),
                    weeks: weeks)
            }
        }
    }
}

extension View {
    /// Uses the iOS 17 container background API when available, falling back
    /// to the system background (and default padding) on older versions.
    @ViewBuilder
    func widgetBackground() -> some View {
        if #available(iOSApplicationExtension 17.0, *) {
            containerBackground(for: .widget) { Color(UIColor.systemBackground) }
        } else {
            padding().background(Color(UIColor.systemBackground))
        }
    }
}

// MARK: - Widgets

struct ThisWeekWidget: Widget {
    let kind = "ThisWeekWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: BinProvider()) { entry in
            ThisWeekView(entry: entry)
        }
        .configurationDisplayName("This week")
        .description("Shows which bins are collected this week.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct TwoWeekWidget: Widget {
    let kind = "TwoWeekWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: BinProvider()) { entry in
            TwoWeekView(entry: entry)
        }
        .configurationDisplayName("This & next week")
        .description("Shows which bins are collected this week and next week.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

@main
struct BinDaysWidgetBundle: WidgetBundle {
    var body: some Widget {
        ThisWeekWidget()
        TwoWeekWidget()
    }
}

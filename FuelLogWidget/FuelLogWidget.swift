import SwiftUI
import WidgetKit

private let brandGreen = Color(red: 20.0 / 255.0, green: 108.0 / 255.0, blue: 74.0 / 255.0)
private let widgetBackgroundColor = Color(red: 13.0 / 255.0, green: 16.0 / 255.0, blue: 13.0 / 255.0)

private let voiceURL = URL(string: "fuellog://voice")!

private func addURL(fuel: String?) -> URL? {
    var components = URLComponents()
    components.scheme = "fuellog"
    components.host = "add"
    if let fuel = fuel, !fuel.isEmpty {
        components.queryItems = [URLQueryItem(name: "fuel", value: fuel)]
    }
    return components.url
}

private func accentColor(_ hex: String?) -> Color {
    Color(hex: hex) ?? brandGreen
}

private func deltaColor(_ direction: Int?) -> Color {
    if direction == 1 { return Color(red: 0.93, green: 0.45, blue: 0.42) }
    if direction == -1 { return Color(red: 0.36, green: 0.82, blue: 0.58) }
    return Color.white.opacity(0.6)
}

private extension Color {
    init?(hex: String?) {
        guard let raw = hex?.trimmingCharacters(in: .whitespacesAndNewlines), raw.hasPrefix("#") else {
            return nil
        }
        var body = String(raw.dropFirst())
        if body.count == 3 {
            body = body.map { "\($0)\($0)" }.joined()
        }
        guard body.count == 6 else { return nil }
        var value: UInt64 = 0
        guard Scanner(string: body).scanHexInt64(&value) else { return nil }
        self.init(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255.0,
            green: Double((value >> 8) & 0xFF) / 255.0,
            blue: Double(value & 0xFF) / 255.0,
            opacity: 1
        )
    }
}

private extension View {
    @ViewBuilder
    func widgetBackground(_ color: Color) -> some View {
        if #available(iOS 17.0, *) {
            containerBackground(for: .widget) { color }
        } else {
            background(color)
        }
    }
}

// MARK: - Timeline

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct SnapshotProvider: TimelineProvider {

    func placeholder(in context: Context) -> SnapshotEntry {
        SnapshotEntry(date: Date(), snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        if context.isPreview {
            completion(SnapshotEntry(date: Date(), snapshot: .placeholder))
            return
        }
        completion(SnapshotEntry(date: Date(), snapshot: WidgetSnapshot.decode(WidgetShared.loadStateJSON())))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let entry = SnapshotEntry(date: Date(), snapshot: WidgetSnapshot.decode(WidgetShared.loadStateJSON()))
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: Date())
            ?? Date().addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

// MARK: - Widget

struct FuelLogWidget: Widget {
    let kind: String = "FuelLogWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SnapshotProvider()) { entry in
            FuelLogWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Топливо")
        .description("Расход, уровень бака и запас хода.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct FuelLogWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    var body: some View {
        Group {
            if let snapshot = entry.snapshot, snapshot.hasData != false, let primary = snapshot.primary {
                if family == .systemMedium {
                    MediumWidgetView(snapshot: snapshot, primary: primary)
                } else {
                    SmallWidgetView(snapshot: snapshot, primary: primary)
                }
            } else {
                EmptyWidgetView()
            }
        }
        .widgetBackground(widgetBackgroundColor)
        .widgetURL(addURL(fuel: entry.snapshot?.primary?.label))
    }
}

// MARK: - Views

struct SmallWidgetView: View {
    let snapshot: WidgetSnapshot
    let primary: WidgetFuelInfo

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Circle()
                    .fill(accentColor(primary.color))
                    .frame(width: 8, height: 8)
                Text(primary.label ?? "Топливо")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundColor(.white)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if let delta = primary.deltaText, !delta.isEmpty {
                    Text(delta)
                        .font(.caption2)
                        .foregroundColor(deltaColor(primary.deltaDir))
                        .lineLimit(1)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(primary.avgText ?? "—")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(primary.unitText ?? "")
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.6))
                    .lineLimit(1)
            }
            ProgressBar(pct: primary.pct ?? 0, color: accentColor(primary.color))
            HStack(spacing: 4) {
                Text(primary.tankText ?? "")
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.75))
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text(primary.rangeText ?? "")
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .foregroundColor(.white.opacity(0.9))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }
}

struct MediumWidgetView: View {
    let snapshot: WidgetSnapshot
    let primary: WidgetFuelInfo

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(accentColor(primary.color))
                        .frame(width: 8, height: 8)
                    Text(primary.label ?? "Топливо")
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if let delta = primary.deltaText, !delta.isEmpty {
                        Text(delta)
                            .font(.caption2)
                            .foregroundColor(deltaColor(primary.deltaDir))
                            .lineLimit(1)
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(primary.avgText ?? "—")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text(primary.unitText ?? "")
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.6))
                        .lineLimit(1)
                }
                ProgressBar(pct: primary.pct ?? 0, color: accentColor(primary.color))
                HStack(spacing: 4) {
                    Text(primary.tankText ?? "")
                    Spacer(minLength: 0)
                    Text(primary.rangeText ?? "")
                }
                .font(.caption2)
                .foregroundColor(.white.opacity(0.8))
                .lineLimit(1)

                if let second = snapshot.second {
                    Rectangle()
                        .fill(Color.white.opacity(0.12))
                        .frame(height: 1)
                    HStack(spacing: 4) {
                        Circle()
                            .fill(accentColor(second.color))
                            .frame(width: 6, height: 6)
                        Text(second.label ?? "")
                            .font(.caption2)
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Text(second.avgText ?? "—")
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .foregroundColor(.white)
                        Text(second.unitText ?? "")
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.6))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .trailing, spacing: 6) {
                TrendChart(values: snapshot.trend ?? [])
                    .frame(width: 88, height: 44)
                Link(destination: voiceURL) {
                    Label("Голос", systemImage: "mic.fill")
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.85))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.1))
                        .clipShape(Capsule())
                }
            }
        }
    }
}

struct ProgressBar: View {
    let pct: Int
    let color: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.14))
                Capsule()
                    .fill(color)
                    .frame(width: max(3, geo.size.width * CGFloat(min(100, max(0, pct))) / 100.0))
            }
        }
        .frame(height: 6)
    }
}

struct TrendChart: View {
    let values: [Double]
    private let maxHeight: CGFloat = 44

    var body: some View {
        if values.count >= 2 {
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(values.indices, id: \.self) { index in
                    Capsule()
                        .fill(brandGreen.opacity(0.9))
                        .frame(maxWidth: .infinity)
                        .frame(height: barHeight(values[index]))
                }
            }
            .frame(height: maxHeight, alignment: .bottom)
        } else {
            Text("Нет истории")
                .font(.caption2)
                .foregroundColor(.white.opacity(0.5))
                .frame(height: maxHeight)
        }
    }

    private func barHeight(_ value: Double) -> CGFloat {
        let maxValue = max(values.max() ?? 1, 0.1)
        let minValue = min(values.min() ?? 0, maxValue)
        let span = max(maxValue - minValue, 0.2)
        let fraction = (value - minValue + span * 0.25) / (span * 1.25)
        return max(3, maxHeight * CGFloat(min(1, max(0.08, fraction))))
    }
}

struct EmptyWidgetView: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "fuelpump.fill")
                .font(.title2)
                .foregroundColor(.white.opacity(0.7))
            Text("Топливо")
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundColor(.white)
            Text("Добавьте первую заправку")
                .font(.caption2)
                .multilineTextAlignment(.center)
                .foregroundColor(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

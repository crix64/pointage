// PointageWidget/PointageWidget.swift
// Widget écran d'accueil / écran verrouillé : statut, nombre de points, dernier relevé.

import WidgetKit
import SwiftUI

struct PointageEntry: TimelineEntry {
    let date: Date
    let state: SharedState
}

struct PointageProvider: TimelineProvider {
    func placeholder(in context: Context) -> PointageEntry {
        PointageEntry(date: Date(), state: .preview)
    }

    func getSnapshot(in context: Context, completion: @escaping (PointageEntry) -> Void) {
        completion(PointageEntry(date: Date(), state: context.isPreview ? .preview : SharedState.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PointageEntry>) -> Void) {
        let now = Date()
        let entry = PointageEntry(date: now, state: SharedState.load())
        // L'app force aussi un rafraîchissement à chaque point enregistré.
        completion(Timeline(entries: [entry], policy: .after(now.addingTimeInterval(15 * 60))))
    }
}

struct PointageWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PointageEntry

    private var state: SharedState { entry.state.effective(at: entry.date) }

    private var color: Color {
        switch state.status {
        case .arrete: return .gray
        case .enCours: return .blue
        case .pause: return .orange
        case .cloture: return .green
        }
    }

    var body: some View {
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Label(state.statusLabel, systemImage: state.symbol)
                    .font(.headline)
                Text("\(state.pointCount) point\(state.pointCount > 1 ? "s" : "")")
                if let last = state.lastPointDate {
                    Text("Dernier : \(last, style: .time)")
                }
            }
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: state.symbol)
                    Text("\(state.pointCount)").font(.headline)
                }
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: state.symbol).foregroundStyle(color)
                    Text("Pointage").font(.caption).foregroundStyle(.secondary)
                }
                Text(state.statusLabel)
                    .font(.title3.bold())
                    .foregroundStyle(color)
                Text("\(state.pointCount) point\(state.pointCount > 1 ? "s" : "") aujourd'hui")
                    .font(.subheadline)
                if let last = state.lastPointDate {
                    Text("Dernier : \(last, style: .time)")
                        .font(.caption)
                }
                if family == .systemMedium, let address = state.lastAddress {
                    Text(address)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

@main
struct PointageWidget: Widget {
    let kind = "PointageWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PointageProvider()) { entry in
            PointageWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Pointage")
        .description("Statut de ta journée et dernier relevé GPS.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular])
    }
}

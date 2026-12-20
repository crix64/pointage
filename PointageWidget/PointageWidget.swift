// PointageWidget/PointageWidget.swift
// Widget écran d'accueil / écran verrouillé : statut de la journée + bouton
// Démarrer / Pause / Reprendre (ouvre Pointage pour lancer ou arrêter le GPS).

import WidgetKit
import SwiftUI
import AppIntents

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
        // L'app force aussi un rafraîchissement à chaque changement (début, pause, point, fin).
        // Rafraîchissement à minuit pour repasser sur « Démarrer » le lendemain.
        let midnight = Calendar.current.startOfDay(for: now.addingTimeInterval(86_400))
        let next = min(now.addingTimeInterval(15 * 60), midnight)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

// MARK: - Bouton d'action

struct ActionButton: View {
    let status: SharedState.Status
    var compact = false

    var body: some View {
        switch status {
        case .arrete:
            Button(intent: StartDayIntent()) {
                label(compact ? "Démarrer" : "Démarrer la journée", icon: "play.fill")
            }
            .tint(.blue)
        case .enCours:
            Button(intent: PauseDayIntent()) {
                label("Pause", icon: "pause.fill")
            }
            .tint(.orange)
        case .pause:
            Button(intent: ResumeDayIntent()) {
                label("Reprendre", icon: "play.fill")
            }
            .tint(.blue)
        case .cloture:
            Label("Journée clôturée", systemImage: "checkmark.seal.fill")
                .font(.caption.bold())
                .foregroundStyle(.green)
        }
    }

    private func label(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.subheadline.bold())
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity)
    }
}

// MARK: - Vues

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

    private var pointsText: String {
        "\(state.pointCount) point\(state.pointCount > 1 ? "s" : "")"
    }

    var body: some View {
        switch family {
        case .accessoryRectangular:
            lockScreen
        case .accessoryCircular:
            circular
        case .systemMedium:
            medium
        default:
            small
        }
    }

    // Écran d'accueil, petit format : statut + bouton
    private var small: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: state.symbol).foregroundStyle(color)
                Text("Pointage").font(.caption).foregroundStyle(.secondary)
            }
            Text(state.statusLabel)
                .font(.headline)
                .foregroundStyle(color)
            Text(pointsText)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            ActionButton(status: state.status, compact: true)
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // Écran d'accueil, format moyen : détails à gauche, bouton à droite
    private var medium: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: state.symbol).foregroundStyle(color)
                    Text("Pointage").font(.caption).foregroundStyle(.secondary)
                }
                Text(state.statusLabel)
                    .font(.title3.bold())
                    .foregroundStyle(color)
                Text("\(pointsText) aujourd'hui").font(.subheadline)
                if let last = state.lastPointDate {
                    Text("Dernier : \(last, style: .time)").font(.caption)
                }
                if let address = state.lastAddress {
                    Text(address)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            ActionButton(status: state.status)
                .buttonStyle(.borderedProminent)
                .frame(width: 120)
        }
    }

    // Écran verrouillé, rectangulaire : statut + bouton
    private var lockScreen: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(state.statusLabel, systemImage: state.symbol)
                .font(.headline)
            if state.status == .cloture {
                Text(pointsText).font(.caption)
            } else {
                ActionButton(status: state.status, compact: true)
                    .buttonStyle(.bordered)
            }
        }
    }

    // Écran verrouillé, rond : un seul bouton
    @ViewBuilder
    private var circular: some View {
        switch state.status {
        case .arrete:
            Button(intent: StartDayIntent()) { circle("play.fill") }.buttonStyle(.plain)
        case .enCours:
            Button(intent: PauseDayIntent()) { circle("pause.fill") }.buttonStyle(.plain)
        case .pause:
            Button(intent: ResumeDayIntent()) { circle("play.fill") }.buttonStyle(.plain)
        case .cloture:
            circle("checkmark")
        }
    }

    private func circle(_ icon: String) -> some View {
        ZStack {
            AccessoryWidgetBackground()
            Image(systemName: icon).font(.title2)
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
        .description("Démarre, mets en pause ou reprends ta journée d'un geste.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular])
    }
}

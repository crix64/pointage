// Pointage/Views/TodayView.swift
// Écran principal : statut, boutons Début / Pause / Fin, carte et points du jour.

import SwiftUI
import CoreLocation

struct TodayView: View {
    @EnvironmentObject private var tracker: LocationTracker
    @EnvironmentObject private var planning: PlanningStore
    @EnvironmentObject private var settings: AppSettings
    @State private var confirmEnd = false

    var body: some View {
        NavigationStack {
            List {
                if tracker.authorization != .authorizedAlways {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Localisation « Toujours » nécessaire", systemImage: "exclamationmark.triangle.fill")
                                .font(.headline)
                                .foregroundStyle(.orange)
                            Text("Sans elle, iOS coupe l'enregistrement quand l'écran est verrouillé.")
                                .font(.subheadline)
                            Button(permissionButtonTitle) { tracker.requestPermission() }
                                .buttonStyle(.borderedProminent)
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section {
                    statusHeader
                    actionButtons
                }

                if !settings.isMailConfigured {
                    Section {
                        Label("Envoi par mail non configuré (onglet Réglages).", systemImage: "envelope.badge")
                            .font(.subheadline)
                            .foregroundStyle(.orange)
                    }
                }

                if let message = tracker.message {
                    Section {
                        Text(message).foregroundStyle(.red)
                    }
                }

                if let day = tracker.today, !day.points.isEmpty {
                    Section("Carte") {
                        JournalMapView(points: day.points)
                            .frame(height: 240)
                            .listRowInsets(EdgeInsets())
                    }
                    Section("Points (\(day.points.count))") {
                        ForEach(Array(day.points.reversed())) { point in
                            PointRow(point: point)
                        }
                    }
                }
            }
            .navigationTitle("Pointage")
            .task {
                // Demandée une seule fois par iOS, au premier lancement.
                if await NotificationService.shared.requestAuthorization() {
                    NotificationService.shared.refresh()
                }
            }
            .confirmationDialog("Terminer la journée ?", isPresented: $confirmEnd, titleVisibility: .visible) {
                Button("Terminer et envoyer le journal", role: .destructive) {
                    tracker.endDay(auto: false)
                }
            } message: {
                Text("Le journal sera figé, le PDF créé et envoyé par mail. Impossible de reprendre la journée ensuite.")
            }
        }
    }

    // MARK: - Statut

    private var permissionButtonTitle: String {
        tracker.authorization == .notDetermined ? "Autoriser la localisation" : "Passer en « Toujours »"
    }

    private var statusText: String {
        guard let day = tracker.today else { return "Journée non démarrée" }
        if tracker.isFinalizing { return "Clôture en cours…" }
        if day.isClosed { return "Journée clôturée" }
        if day.isPaused { return "En pause" }
        if day.isRunning { return "Enregistrement en cours" }
        return "Journée non démarrée"
    }

    private var statusColor: Color {
        guard let day = tracker.today else { return .secondary }
        if day.isClosed { return .green }
        if day.isPaused { return .orange }
        if day.isRunning { return .blue }
        return .secondary
    }

    private var planText: String {
        let today = planning.today
        if today.plan.works {
            return "Prévu aujourd'hui : \(Fmt.hm(minutes: today.plan.startMinutes)) – \(Fmt.hm(minutes: today.plan.endMinutes))"
        }
        return "Aujourd'hui : \(today.reason ?? "repos")"
    }

    private var statusHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Circle().fill(statusColor).frame(width: 12, height: 12)
                Text(statusText).font(.title3.bold())
            }
            Text(planText)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let day = tracker.today, let start = day.startDate {
                Text("Démarrée à \(Fmt.time.string(from: start)) — pauses : \(Fmt.duration(day.pauseDuration()))")
                    .font(.subheadline)
            }
            if tracker.isSampling {
                Label("Relevé GPS en cours…", systemImage: "location.fill")
                    .font(.footnote)
                    .foregroundStyle(.blue)
            } else if let next = tracker.nextPointDate {
                Text("Prochain point à \(Fmt.time.string(from: next))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: - Boutons

    @ViewBuilder
    private var actionButtons: some View {
        if let day = tracker.today, day.isRunning {
            HStack(spacing: 12) {
                if day.isPaused {
                    Button {
                        tracker.resume()
                    } label: {
                        Label("Reprendre", systemImage: "play.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                } else {
                    Button {
                        tracker.pause()
                    } label: {
                        Label("Pause", systemImage: "pause.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.orange)
                }
                Button {
                    confirmEnd = true
                } label: {
                    Label("Fin", systemImage: "stop.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(tracker.isFinalizing)
            }
            .controlSize(.large)
        } else if tracker.today?.isClosed == true {
            Label("Le journal du jour est figé et disponible dans l'historique.", systemImage: "checkmark.seal")
                .foregroundStyle(.green)
        } else {
            Button {
                tracker.startDay(trigger: .manual)
            } label: {
                Label("Démarrer la journée", systemImage: "play.circle.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
    }
}

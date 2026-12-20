// Pointage/Views/HistoryView.swift
// Historique : calendrier, liste des journaux, détail d'un jour (carte, PDF, renvoi par mail).

import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var tracker: LocationTracker
    @EnvironmentObject private var mail: MailService
    @State private var selectedDate = Date()
    @State private var keys: [String] = []

    var body: some View {
        NavigationStack {
            List {
                Section {
                    DatePicker("Jour", selection: $selectedDate, in: ...Date(), displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .environment(\.locale, Fmt.fr)
                    let key = DayKey.string(for: selectedDate)
                    if keys.contains(key) {
                        NavigationLink {
                            DayDetailView(dayKey: key)
                        } label: {
                            Label("Ouvrir le journal du \(Fmt.shortDate(selectedDate))", systemImage: "doc.text.magnifyingglass")
                        }
                    } else {
                        Text("Aucun journal ce jour-là")
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Tous les journaux") {
                    if keys.isEmpty {
                        Text("Aucun journal pour l'instant").foregroundStyle(.secondary)
                    }
                    ForEach(keys, id: \.self) { key in
                        NavigationLink {
                            DayDetailView(dayKey: key)
                        } label: {
                            HistoryRow(dayKey: key, sentAt: mail.sent[key], isPending: mail.pending.contains(key))
                        }
                    }
                }
            }
            .navigationTitle("Historique")
            .onAppear { keys = JournalStore.shared.allDayKeys() }
            .onChange(of: tracker.today) { _, _ in keys = JournalStore.shared.allDayKeys() }
        }
    }
}

private struct HistoryRow: View {
    let dayKey: String
    let sentAt: Date?
    let isPending: Bool

    var body: some View {
        let day = JournalStore.shared.load(dayKey)
        VStack(alignment: .leading, spacing: 2) {
            Text(Fmt.longDate(dayKey: dayKey)).font(.headline)
            HStack(spacing: 8) {
                Text("\(day?.points.count ?? 0) points")
                if day?.isClosed == false {
                    Text("en cours").foregroundStyle(.blue)
                } else if sentAt != nil {
                    Label("envoyé", systemImage: "checkmark").foregroundStyle(.green)
                } else if isPending {
                    Label("envoi en attente", systemImage: "clock").foregroundStyle(.orange)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
}

struct DayDetailView: View {
    let dayKey: String
    @EnvironmentObject private var mail: MailService
    @State private var day: JournalDay?
    @State private var sending = false
    @State private var info: String?

    private var store: JournalStore { JournalStore.shared }

    var body: some View {
        List {
            if let day {
                Section("Résumé") {
                    LabeledContent("Début", value: day.startDate.map { Fmt.time.string(from: $0) } ?? "—")
                    LabeledContent("Fin", value: day.endDate.map { Fmt.time.string(from: $0) } ?? "—")
                    LabeledContent("Pauses", value: Fmt.duration(day.pauseDuration(now: day.endDate ?? Date())))
                    LabeledContent("Points GPS", value: "\(day.points.count)")
                    LabeledContent("Intégrité", value: day.verifyChain() ? "Chaîne intègre ✓" : "Chaîne rompue ✗")
                    if let sent = mail.sent[dayKey] {
                        LabeledContent("Envoyé par mail", value: Fmt.dateTime(sent))
                    }
                }

                if !day.points.isEmpty {
                    Section("Carte") {
                        JournalMapView(points: day.points)
                            .frame(height: 220)
                            .listRowInsets(EdgeInsets())
                    }
                }

                Section("Documents") {
                    if store.pdfExists(dayKey) {
                        ShareLink(item: store.pdfURL(dayKey)) {
                            Label("Partager le PDF", systemImage: "doc.richtext")
                        }
                    }
                    ShareLink(item: store.jsonURL(dayKey)) {
                        Label("Partager le fichier de preuve (JSON)", systemImage: "curlybraces")
                    }
                    if day.isClosed {
                        Button {
                            Task { await resend() }
                        } label: {
                            Label(sending ? "Envoi…" : "Renvoyer par mail", systemImage: "paperplane")
                        }
                        .disabled(sending)
                    } else {
                        Text("Journée en cours : le PDF sera créé à la clôture.")
                            .foregroundStyle(.secondary)
                    }
                    if let info {
                        Text(info).font(.footnote)
                    }
                }

                Section("Points (\(day.points.count))") {
                    ForEach(day.points) { point in
                        PointRow(point: point)
                    }
                }

                Section("Événements") {
                    ForEach(day.events) { event in
                        HStack {
                            Text(Fmt.time.string(from: event.date)).monospacedDigit()
                            Text(event.label)
                        }
                    }
                }
            } else {
                Text("Journal introuvable").foregroundStyle(.secondary)
            }
        }
        .navigationTitle(Fmt.shortDate(dayKey: dayKey))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { day = store.load(dayKey) }
    }

    private func resend() async {
        sending = true
        defer { sending = false }
        do {
            try await mail.send(dayKey: dayKey)
            info = "Mail envoyé ✓"
        } catch {
            info = error.localizedDescription
        }
    }
}

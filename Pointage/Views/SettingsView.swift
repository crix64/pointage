// Pointage/Views/SettingsView.swift
// Réglages : identité, envoi par mail (Brevo), domicile / dépôt, automatismes, autorisations.

import SwiftUI
import CoreLocation
import UserNotifications

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var tracker: LocationTracker
    @EnvironmentObject private var mail: MailService

    @State private var apiKey = ""
    @State private var keySaved = false
    @State private var testResult: String?
    @State private var testing = false
    @State private var capturing: String?
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined

    var body: some View {
        NavigationStack {
            Form {
                Section("Identité") {
                    TextField("Nom affiché sur le journal", text: $settings.ownerName)
                        .textContentType(.name)
                }

                mailSection

                Section {
                    placeRow(title: "Domicile", id: "domicile", place: settings.home)
                    placeRow(title: "Dépôt", id: "depot", place: settings.depot)
                    Stepper("Rayon : \(Int(settings.regionRadius)) m", value: $settings.regionRadius, in: 100...500, step: 50)
                        .onChange(of: settings.regionRadius) { _, _ in tracker.configureRegions() }
                } header: {
                    Text("Lieux de départ")
                } footer: {
                    Text("Place-toi sur le lieu et touche « Enregistrer ici ». La journée démarre quand tu quittes l'un de ces lieux, dans les 2 h avant ton heure de début.")
                }

                Section("Automatismes") {
                    Toggle("Démarrage auto en quittant domicile / dépôt", isOn: $settings.autoStart)
                        .onChange(of: settings.autoStart) { _, _ in tracker.configureRegions() }
                    Toggle("Fin auto à l'heure de fin prévue", isOn: $settings.autoStop)
                    Stepper("Rappel \(settings.reminderDelay) min après l'heure de début",
                            value: $settings.reminderDelay, in: 0...60, step: 5)
                        .onChange(of: settings.reminderDelay) { _, _ in NotificationService.shared.refresh() }
                }

                Section("Autorisations") {
                    LabeledContent("Localisation", value: locationLabel)
                    if tracker.authorization != .authorizedAlways {
                        Button("Autoriser « Toujours »") { tracker.requestPermission() }
                    }
                    LabeledContent("Notifications", value: notificationLabel)
                    if notificationStatus == .notDetermined {
                        Button("Autoriser les notifications") {
                            Task {
                                await NotificationService.shared.requestAuthorization()
                                await refreshNotificationStatus()
                                NotificationService.shared.refresh()
                            }
                        }
                    }
                    Button("Ouvrir les réglages iOS") { tracker.openSettings() }
                }

                Section("À propos") {
                    LabeledContent("Version", value: appVersion)
                    Text("Les journaux (PDF et JSON) sont aussi dans l'app Fichiers › Sur mon iPhone › Pointage › Journaux.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text("Ne ferme pas Pointage depuis le sélecteur d'apps pendant ta journée : iOS arrêterait l'enregistrement.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Réglages")
            .onAppear {
                apiKey = settings.brevoKey
                Task { await refreshNotificationStatus() }
            }
        }
    }

    // MARK: - Mail

    private var mailSection: some View {
        Section {
            SecureField("Clé API Brevo", text: $apiKey)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button(keySaved ? "Clé enregistrée ✓" : "Enregistrer la clé dans le trousseau") {
                settings.brevoKey = apiKey
                keySaved = true
                settings.objectWillChange.send()
            }
            .disabled(apiKey.isEmpty)
            TextField("Adresse d'envoi (validée dans Brevo)", text: $settings.senderEmail)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            TextField("Nom de l'expéditeur", text: $settings.senderName)
            TextField("Destinataire du journal", text: $settings.recipientEmail)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button {
                Task { await sendTest() }
            } label: {
                Label(testing ? "Envoi…" : "Envoyer un mail de test", systemImage: "paperplane")
            }
            .disabled(testing || !settings.isMailConfigured)
            if let testResult {
                Text(testResult).font(.footnote)
            }
            if !mail.pending.isEmpty {
                HStack {
                    Text("\(mail.pending.count) journal(aux) en attente d'envoi")
                    Spacer()
                    Button("Réessayer") { Task { await mail.flush() } }
                }
                if let error = mail.lastError {
                    Text(error).font(.footnote).foregroundStyle(.red)
                }
            }
        } header: {
            Text("Envoi par mail (Brevo)")
        } footer: {
            Text("Le PDF et le fichier de preuve sont envoyés automatiquement à la fin de chaque journée. La clé reste dans le trousseau de l'iPhone.")
        }
    }

    private func sendTest() async {
        testing = true
        defer { testing = false }
        do {
            try await mail.sendTest()
            testResult = "Mail de test envoyé ✓"
        } catch {
            testResult = error.localizedDescription
        }
    }

    // MARK: - Lieux

    private func placeRow(title: String, id: String, place: SavedPlace?) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let place {
                    Text(String(format: "%.5f, %.5f", place.latitude, place.longitude))
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                } else {
                    Text("Non enregistré").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if capturing == id {
                ProgressView()
            } else {
                Button("Enregistrer ici") { capture(id) }
                    .buttonStyle(.bordered)
            }
            if place != nil {
                Button(role: .destructive) {
                    if id == "domicile" { settings.home = nil } else { settings.depot = nil }
                    tracker.configureRegions()
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
            }
        }
    }

    private func capture(_ id: String) {
        capturing = id
        tracker.captureLocation { location in
            capturing = nil
            guard let location else {
                testResult = nil
                tracker.message = "Position introuvable, réessaie à l'extérieur."
                return
            }
            let place = SavedPlace(latitude: location.coordinate.latitude,
                                   longitude: location.coordinate.longitude,
                                   savedAt: Date())
            if id == "domicile" { settings.home = place } else { settings.depot = place }
            tracker.configureRegions()
        }
    }

    // MARK: - Libellés

    private var locationLabel: String {
        switch tracker.authorization {
        case .authorizedAlways: return "Toujours ✓"
        case .authorizedWhenInUse: return "Pendant l'utilisation"
        case .denied: return "Refusée"
        case .restricted: return "Restreinte"
        default: return "Non demandée"
        }
    }

    private var notificationLabel: String {
        switch notificationStatus {
        case .authorized, .provisional, .ephemeral: return "Autorisées ✓"
        case .denied: return "Refusées"
        default: return "Non demandées"
        }
    }

    private func refreshNotificationStatus() async {
        notificationStatus = await NotificationService.shared.authorizationStatus()
    }

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}

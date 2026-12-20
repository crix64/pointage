// Pointage/Services/AppSettings.swift
// Réglages de l'app (nom, mail, lieux, automatismes), enregistrés dans UserDefaults.

import Foundation

struct SavedPlace: Codable, Equatable {
    var latitude: Double
    var longitude: Double
    var savedAt: Date
}

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let d = UserDefaults.standard

    @Published var ownerName: String { didSet { d.set(ownerName, forKey: "ownerName") } }
    @Published var senderName: String { didSet { d.set(senderName, forKey: "senderName") } }
    @Published var senderEmail: String { didSet { d.set(senderEmail, forKey: "senderEmail") } }
    @Published var recipientEmail: String { didSet { d.set(recipientEmail, forKey: "recipientEmail") } }
    @Published var autoStart: Bool { didSet { d.set(autoStart, forKey: "autoStart") } }
    @Published var autoStop: Bool { didSet { d.set(autoStop, forKey: "autoStop") } }
    /// Délai (minutes) après l'heure de début avant le rappel « journée pas démarrée ».
    @Published var reminderDelay: Int { didSet { d.set(reminderDelay, forKey: "reminderDelay") } }
    /// Rayon (mètres) des zones domicile / dépôt.
    @Published var regionRadius: Double { didSet { d.set(regionRadius, forKey: "regionRadius") } }
    @Published var home: SavedPlace? { didSet { savePlace(home, key: "home") } }
    @Published var depot: SavedPlace? { didSet { savePlace(depot, key: "depot") } }

    private init() {
        ownerName = d.string(forKey: "ownerName") ?? ""
        senderName = d.string(forKey: "senderName") ?? "Pointage"
        senderEmail = d.string(forKey: "senderEmail") ?? ""
        recipientEmail = d.string(forKey: "recipientEmail") ?? ""
        autoStart = d.object(forKey: "autoStart") as? Bool ?? true
        autoStop = d.object(forKey: "autoStop") as? Bool ?? true
        reminderDelay = d.object(forKey: "reminderDelay") as? Int ?? 10
        regionRadius = d.object(forKey: "regionRadius") as? Double ?? 150
        home = Self.loadPlace(d, key: "home")
        depot = Self.loadPlace(d, key: "depot")
    }

    var brevoKey: String {
        get { Keychain.read("brevo") ?? "" }
        set { Keychain.write(newValue.trimmingCharacters(in: .whitespacesAndNewlines), account: "brevo") }
    }

    var isMailConfigured: Bool {
        !brevoKey.isEmpty && senderEmail.contains("@") && recipientEmail.contains("@")
    }

    private func savePlace(_ place: SavedPlace?, key: String) {
        if let place, let data = try? JSONEncoder().encode(place) {
            d.set(data, forKey: key)
        } else {
            d.removeObject(forKey: key)
        }
    }

    private static func loadPlace(_ d: UserDefaults, key: String) -> SavedPlace? {
        guard let data = d.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(SavedPlace.self, from: data)
    }
}

// Shared/SharedState.swift
// Code partagé entre l'app et le widget : clé de jour et état affiché par le widget.

import Foundation

/// Groupe d'apps partagé entre l'app et le widget.
enum AppGroup {
    static let id = "group.com.crix64.pointage"
    static var defaults: UserDefaults { UserDefaults(suiteName: id) ?? .standard }
}

/// Clé « AAAA-MM-JJ » d'un jour, dans le fuseau du téléphone.
enum DayKey {
    static func string(for date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func date(from key: String, calendar: Calendar = .current) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}

/// Résumé de la journée publié par l'app pour le widget.
struct SharedState: Codable, Equatable {
    enum Status: String, Codable {
        case arrete, enCours, pause, cloture
    }

    var status: Status
    var dayKey: String
    var pointCount: Int
    var lastPointDate: Date?
    var lastAddress: String?
    var nextPointDate: Date?

    static let storageKey = "etatWidget"

    static var empty: SharedState {
        SharedState(status: .arrete, dayKey: "", pointCount: 0, lastPointDate: nil, lastAddress: nil, nextPointDate: nil)
    }

    static var preview: SharedState {
        SharedState(status: .enCours, dayKey: DayKey.string(for: Date()), pointCount: 12,
                    lastPointDate: Date(), lastAddress: "12 rue des Lilas, 64100 Bayonne", nextPointDate: nil)
    }

    static func load() -> SharedState {
        guard let data = AppGroup.defaults.data(forKey: storageKey),
              let state = try? JSONDecoder().decode(SharedState.self, from: data) else { return .empty }
        return state
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            AppGroup.defaults.set(data, forKey: Self.storageKey)
        }
    }

    /// Si l'état date d'un autre jour, le widget affiche « Arrêté ».
    func effective(at date: Date) -> SharedState {
        if dayKey == DayKey.string(for: date) { return self }
        return .empty
    }

    var statusLabel: String {
        switch status {
        case .arrete: return "Arrêté"
        case .enCours: return "En cours"
        case .pause: return "En pause"
        case .cloture: return "Clôturée"
        }
    }

    var symbol: String {
        switch status {
        case .arrete: return "stop.circle"
        case .enCours: return "location.circle.fill"
        case .pause: return "pause.circle.fill"
        case .cloture: return "checkmark.seal.fill"
        }
    }
}

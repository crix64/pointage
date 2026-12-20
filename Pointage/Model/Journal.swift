// Pointage/Model/Journal.swift
// Journal d'une journée : points GPS chaînés par empreintes SHA-256 + événements (début, pause, fin).

import Foundation
import CryptoKit

// MARK: - Empreintes

enum ChainHash {
    /// Format canonique v1 d'un point (doit rester identique à outils/verifier_journal.py) :
    /// index|date ISO 8601 UTC|latitude %.6f|longitude %.6f|précision %.1f|empreinte précédente
    static let version = 1

    static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()

    static func sha256Hex(_ string: String) -> String {
        sha256Hex(Data(string.utf8))
    }

    static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Premier maillon de la chaîne d'un jour.
    static func genesis(dayKey: String) -> String {
        sha256Hex("POINTAGE|v1|\(dayKey)")
    }

    static func canonical(index: Int, date: Date, latitude: Double, longitude: Double,
                          accuracy: Double, previousHash: String) -> String {
        [
            String(index),
            iso.string(from: date),
            String(format: "%.6f", latitude),
            String(format: "%.6f", longitude),
            String(format: "%.1f", accuracy),
            previousHash
        ].joined(separator: "|")
    }

    /// Les dates sont arrondies à la seconde pour être identiques après passage en JSON.
    static func truncated(_ date: Date) -> Date {
        Date(timeIntervalSince1970: date.timeIntervalSince1970.rounded(.down))
    }
}

// MARK: - Quarts d'heure

enum Quarter {
    /// Prochain quart d'heure pile (xx:00, xx:15, xx:30, xx:45) strictement après `date`.
    static func next(after date: Date, calendar: Calendar = .current) -> Date {
        var c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let minute = c.minute ?? 0
        let nextQuarter = (minute / 15 + 1) * 15
        c.minute = 0
        c.second = 0
        let hourStart = calendar.date(from: c) ?? date
        return hourStart.addingTimeInterval(TimeInterval(nextQuarter * 60))
    }
}

// MARK: - Modèle

enum JournalEventType: String, Codable {
    case debut, pause, reprise, fin, finAuto
}

struct JournalEvent: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    let date: Date
    let type: JournalEventType
    var note: String?

    var label: String {
        let base: String
        switch type {
        case .debut: base = "Début de journée"
        case .pause: base = "Pause"
        case .reprise: base = "Reprise"
        case .fin: base = "Fin de journée"
        case .finAuto: base = "Fin automatique"
        }
        if let note, !note.isEmpty { return "\(base) (\(note))" }
        return base
    }
}

struct LocationPoint: Codable, Identifiable, Equatable {
    let index: Int
    let date: Date
    let latitude: Double
    let longitude: Double
    let accuracy: Double
    /// Adresse lisible (calculée après coup, ne fait pas partie de l'empreinte).
    var address: String?
    let previousHash: String
    let hash: String

    var id: Int { index }

    var computedHash: String {
        ChainHash.sha256Hex(ChainHash.canonical(index: index, date: date, latitude: latitude,
                                                longitude: longitude, accuracy: accuracy,
                                                previousHash: previousHash))
    }
}

struct JournalDay: Codable, Identifiable, Equatable {
    var version: Int
    let dayKey: String
    var ownerName: String
    let genesisHash: String
    var points: [LocationPoint]
    var events: [JournalEvent]
    var isClosed: Bool
    var closedAt: Date?

    var id: String { dayKey }

    init(dayKey: String, ownerName: String) {
        self.version = ChainHash.version
        self.dayKey = dayKey
        self.ownerName = ownerName
        self.genesisHash = ChainHash.genesis(dayKey: dayKey)
        self.points = []
        self.events = []
        self.isClosed = false
        self.closedAt = nil
    }

    var lastHash: String { points.last?.hash ?? genesisHash }

    var hasStarted: Bool { events.contains { $0.type == .debut } }

    var isRunning: Bool { hasStarted && !isClosed }

    var isPaused: Bool {
        guard isRunning else { return false }
        let last = events.last { [.debut, .pause, .reprise].contains($0.type) }
        return last?.type == .pause
    }

    var startDate: Date? { events.first { $0.type == .debut }?.date }

    var endDate: Date? { events.last { $0.type == .fin || $0.type == .finAuto }?.date }

    /// Durée totale des pauses (une pause non reprise compte jusqu'à `now`).
    func pauseDuration(now: Date = Date()) -> TimeInterval {
        var total: TimeInterval = 0
        var pauseStart: Date?
        for event in events {
            switch event.type {
            case .pause:
                pauseStart = event.date
            case .reprise, .fin, .finAuto:
                if let start = pauseStart { total += event.date.timeIntervalSince(start) }
                pauseStart = nil
            case .debut:
                break
            }
        }
        if let start = pauseStart { total += now.timeIntervalSince(start) }
        return total
    }

    @discardableResult
    mutating func appendPoint(date: Date, latitude: Double, longitude: Double,
                              accuracy: Double, address: String? = nil) -> LocationPoint {
        let index = points.count
        let d = ChainHash.truncated(date)
        let previous = lastHash
        let hash = ChainHash.sha256Hex(ChainHash.canonical(index: index, date: d, latitude: latitude,
                                                           longitude: longitude, accuracy: accuracy,
                                                           previousHash: previous))
        let point = LocationPoint(index: index, date: d, latitude: latitude, longitude: longitude,
                                  accuracy: accuracy, address: address, previousHash: previous, hash: hash)
        points.append(point)
        return point
    }

    mutating func addEvent(_ type: JournalEventType, at date: Date, note: String? = nil) {
        events.append(JournalEvent(date: ChainHash.truncated(date), type: type, note: note))
    }

    /// Vérifie que chaque point est intact et bien relié au précédent.
    func verifyChain() -> Bool {
        guard genesisHash == ChainHash.genesis(dayKey: dayKey) else { return false }
        var previous = genesisHash
        for (i, point) in points.enumerated() {
            guard point.index == i,
                  point.previousHash == previous,
                  point.computedHash == point.hash else { return false }
            previous = point.hash
        }
        return true
    }
}

// Pointage/Services/JournalStore.swift
// Lecture / écriture des journaux dans Documents/Journaux (visible dans l'app Fichiers).

import Foundation

enum JournalStoreError: LocalizedError {
    case closed(String)

    var errorDescription: String? {
        switch self {
        case .closed(let key): return "Le journal du \(key) est clôturé : il ne peut plus être modifié."
        }
    }
}

@MainActor
final class JournalStore {
    static let shared = JournalStore()

    let directory: URL

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        directory = docs.appendingPathComponent("Journaux", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func jsonURL(_ dayKey: String) -> URL {
        directory.appendingPathComponent("Pointage_\(dayKey).json")
    }

    func pdfURL(_ dayKey: String) -> URL {
        directory.appendingPathComponent("Pointage_\(dayKey).pdf")
    }

    func load(_ dayKey: String) -> JournalDay? {
        guard let data = try? Data(contentsOf: jsonURL(dayKey)) else { return nil }
        return try? Self.decoder.decode(JournalDay.self, from: data)
    }

    /// Enregistre le journal. Refuse d'écraser un journal déjà clôturé.
    func save(_ day: JournalDay) throws {
        if let existing = load(day.dayKey), existing.isClosed {
            throw JournalStoreError.closed(day.dayKey)
        }
        let data = try Self.encoder.encode(day)
        try data.write(to: jsonURL(day.dayKey), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func savePDF(_ data: Data, dayKey: String) throws {
        try data.write(to: pdfURL(dayKey), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func pdfExists(_ dayKey: String) -> Bool {
        FileManager.default.fileExists(atPath: pdfURL(dayKey).path)
    }

    func jsonSHA256(_ dayKey: String) -> String? {
        guard let data = try? Data(contentsOf: jsonURL(dayKey)) else { return nil }
        return ChainHash.sha256Hex(data)
    }

    /// Clés des jours enregistrés, du plus récent au plus ancien.
    func allDayKeys() -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        return files
            .filter { $0.hasPrefix("Pointage_") && $0.hasSuffix(".json") }
            .map { String($0.dropFirst("Pointage_".count).dropLast(".json".count)) }
            .sorted(by: >)
    }
}

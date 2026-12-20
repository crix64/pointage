// Pointage/Services/MailService.swift
// Envoi du journal par mail via l'API Brevo, avec file d'attente et nouvelles tentatives.

import Foundation

enum MailError: LocalizedError {
    case notConfigured
    case missingFile(String)
    case http(Int, String)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Envoi par mail non configuré : renseigne la clé Brevo, l'expéditeur et le destinataire dans Réglages."
        case .missingFile(let key):
            return "Fichiers du journal du \(key) introuvables."
        case .http(let code, let body):
            return "Brevo a refusé l'envoi (code \(code)) : \(body.prefix(200))"
        }
    }
}

@MainActor
final class MailService: ObservableObject {
    static let shared = MailService()

    @Published private(set) var pending: [String]
    @Published private(set) var sent: [String: Date]
    @Published private(set) var lastError: String?

    private let defaults = UserDefaults.standard
    private var flushing = false
    private static let endpoint = URL(string: "https://api.brevo.com/v3/smtp/email")!

    private init() {
        pending = defaults.stringArray(forKey: "mailPending") ?? []
        if let data = defaults.data(forKey: "mailSent"),
           let saved = try? JSONDecoder().decode([String: Date].self, from: data) {
            sent = saved
        } else {
            sent = [:]
        }
    }

    func enqueue(_ dayKey: String) {
        guard !pending.contains(dayKey) else { return }
        pending.append(dayKey)
        save()
    }

    /// Envoie tous les journaux en attente (appelé au lancement, au retour au premier plan, en tâche de fond).
    func flush() async {
        guard !flushing, !pending.isEmpty else { return }
        guard AppSettings.shared.isMailConfigured else {
            lastError = MailError.notConfigured.errorDescription
            return
        }
        flushing = true
        defer { flushing = false }
        for key in pending {
            do {
                try await send(dayKey: key)
                lastError = nil
            } catch {
                lastError = error.localizedDescription
            }
        }
    }

    func send(dayKey: String) async throws {
        let store = JournalStore.shared
        guard let day = store.load(dayKey),
              let pdf = try? Data(contentsOf: store.pdfURL(dayKey)),
              let json = try? Data(contentsOf: store.jsonURL(dayKey)) else {
            throw MailError.missingFile(dayKey)
        }

        let pdfHash = ChainHash.sha256Hex(pdf)
        let jsonHash = ChainHash.sha256Hex(json)
        let date = Fmt.longDate(dayKey: dayKey)
        let owner = day.ownerName.isEmpty ? "" : " – \(day.ownerName)"
        let subject = "Journal de présence – \(date)\(owner)"

        var summary: [String] = []
        if let start = day.startDate { summary.append("Début : \(Fmt.time.string(from: start))") }
        if let end = day.endDate { summary.append("Fin : \(Fmt.time.string(from: end))") }
        summary.append("Points GPS : \(day.points.count)")

        let html = """
        <p>Journal de présence du <b>\(escape(date))</b>\(escape(owner)).</p>
        <p>\(summary.map(escape).joined(separator: "<br>"))</p>
        <p>Chaîne d'empreintes : <b>\(day.verifyChain() ? "intègre" : "ROMPUE")</b></p>
        <p style="font-family:monospace;font-size:12px">
        SHA-256 du PDF : \(pdfHash)<br>
        SHA-256 du fichier de preuve (JSON) : \(jsonHash)<br>
        Dernier maillon de la chaîne : \(day.lastHash)
        </p>
        <p style="font-size:12px;color:#666">Ce mail horodaté par le serveur sert de preuve de date : \
        si le PDF ou le fichier de preuve étaient modifiés plus tard, leurs empreintes ne correspondraient plus.</p>
        """

        // Brevo n'accepte pas l'extension .json : le fichier de preuve est joint en .json.txt (contenu identique).
        try await post(subject: subject, html: html, attachments: [
            ("Pointage_\(dayKey).pdf", pdf),
            ("Pointage_\(dayKey)_preuve.json.txt", json)
        ])

        pending.removeAll { $0 == dayKey }
        sent[dayKey] = Date()
        save()
    }

    func sendTest() async throws {
        try await post(subject: "Pointage – mail de test",
                       html: "<p>La configuration Brevo de l'app Pointage fonctionne ✅</p>",
                       attachments: [])
    }

    private func post(subject: String, html: String, attachments: [(String, Data)]) async throws {
        let settings = AppSettings.shared
        guard settings.isMailConfigured else { throw MailError.notConfigured }

        var body: [String: Any] = [
            "sender": ["name": settings.senderName.isEmpty ? "Pointage" : settings.senderName,
                       "email": settings.senderEmail],
            "to": [["email": settings.recipientEmail]],
            "subject": subject,
            "htmlContent": html
        ]
        if !attachments.isEmpty {
            body["attachment"] = attachments.map { ["name": $0.0, "content": $0.1.base64EncodedString()] }
        }

        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue(settings.brevoKey, forHTTPHeaderField: "api-key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            throw MailError.http(code, String(data: data, encoding: .utf8) ?? "")
        }
    }

    private func save() {
        defaults.set(pending, forKey: "mailPending")
        if let data = try? JSONEncoder().encode(sent) {
            defaults.set(data, forKey: "mailSent")
        }
    }

    private func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}

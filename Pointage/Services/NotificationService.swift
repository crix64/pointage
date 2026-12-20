// Pointage/Services/NotificationService.swift
// Rappels « journée pas démarrée », rappel du dimanche soir et notifications d'information.

import Foundation
import UserNotifications

@MainActor
final class NotificationService {
    static let shared = NotificationService()

    static let startAction = "DEMARRER"
    static let reminderCategory = "RAPPEL_DEBUT"
    private static let reminderPrefix = "rappel-"
    private static let sundayId = "planning-dimanche"

    private let center = UNUserNotificationCenter.current()

    private init() {}

    func registerCategories() {
        let start = UNNotificationAction(identifier: Self.startAction, title: "Démarrer la journée",
                                         options: [.foreground])
        let category = UNNotificationCategory(identifier: Self.reminderCategory, actions: [start],
                                              intentIdentifiers: [], options: [])
        center.setNotificationCategories([category])
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    /// Reprogramme les rappels des 7 prochains jours + le rappel hebdomadaire du dimanche.
    /// Différé (Task) pour ne jamais être exécuté pendant l'initialisation des singletons.
    func refresh() {
        Task { @MainActor in
            await self.rebuild()
        }
    }

    private func rebuild() async {
        let pending = await center.pendingNotificationRequests()
        let old = pending.map(\.identifier).filter { $0.hasPrefix(Self.reminderPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)

        let settings = AppSettings.shared
        let planning = PlanningStore.shared.planning
        let store = JournalStore.shared
        let cal = Calendar.current
        let now = Date()
        let today = cal.startOfDay(for: now)

        for offset in 0..<7 {
            guard let date = cal.date(byAdding: .day, value: offset, to: today) else { continue }
            let resolved = planning.resolve(date)
            guard resolved.plan.works else { continue }
            let fire = resolved.start.addingTimeInterval(TimeInterval(settings.reminderDelay * 60))
            guard fire > now else { continue }
            if let journal = store.load(resolved.dayKey), journal.hasStarted { continue }

            let content = UNMutableNotificationContent()
            content.title = "Journée pas démarrée"
            content.body = "Il est \(Fmt.time.string(from: fire)) et le pointage n'a pas commencé."
            content.sound = .default
            content.categoryIdentifier = Self.reminderCategory

            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let request = UNNotificationRequest(identifier: Self.reminderPrefix + resolved.dayKey,
                                                content: content, trigger: trigger)
            try? await center.add(request)
        }

        // Dimanche 19 h : valider le planning de la semaine.
        let content = UNMutableNotificationContent()
        content.title = "Planning de la semaine"
        content.body = "Vérifie tes horaires et tes congés pour la semaine qui arrive."
        content.sound = .default
        content.userInfo = ["onglet": "planning"]
        let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 19, minute: 0, weekday: 1),
                                                    repeats: true)
        try? await center.add(UNNotificationRequest(identifier: Self.sundayId, content: content, trigger: trigger))
    }

    func cancelReminder(dayKey: String) {
        center.removePendingNotificationRequests(withIdentifiers: [Self.reminderPrefix + dayKey])
        center.removeDeliveredNotifications(withIdentifiers: [Self.reminderPrefix + dayKey])
    }

    func notifyNow(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        center.add(request)
    }
}

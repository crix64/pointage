// Shared/PointageIntents.swift
// Actions « Démarrer / Pause / Reprendre » utilisées par les boutons du widget et par Siri.
// Compilé dans l'app et dans le widget : le widget n'a besoin que de la déclaration,
// l'action réelle s'exécute dans l'app (openAppWhenRun), seule à pouvoir lancer le GPS.

import AppIntents

struct StartDayIntent: AppIntent {
    static let title: LocalizedStringResource = "Démarrer la journée"
    static let description = IntentDescription("Démarre l'enregistrement de ta journée de travail dans Pointage.")
    static let openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        #if POINTAGE_APP
        LocationTracker.shared.startDay(trigger: .shortcut)
        AppRouter.shared.tab = .today
        #endif
        return .result()
    }
}

struct PauseDayIntent: AppIntent {
    static let title: LocalizedStringResource = "Mettre la journée en pause"
    static let description = IntentDescription("Met en pause l'enregistrement de la journée dans Pointage.")
    static let openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        #if POINTAGE_APP
        LocationTracker.shared.pause()
        AppRouter.shared.tab = .today
        #endif
        return .result()
    }
}

struct ResumeDayIntent: AppIntent {
    static let title: LocalizedStringResource = "Reprendre la journée"
    static let description = IntentDescription("Reprend l'enregistrement de la journée dans Pointage après une pause.")
    static let openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        #if POINTAGE_APP
        LocationTracker.shared.resume()
        AppRouter.shared.tab = .today
        #endif
        return .result()
    }
}

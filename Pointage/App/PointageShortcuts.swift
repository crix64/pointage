// Pointage/App/PointageShortcuts.swift
// Phrases Siri et raccourcis proposés automatiquement (app Raccourcis, Spotlight).

import AppIntents

struct PointageShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartDayIntent(),
            phrases: [
                "Démarrer ma journée avec \(.applicationName)",
                "Démarrer \(.applicationName)",
                "Commencer le pointage avec \(.applicationName)"
            ],
            shortTitle: "Démarrer la journée",
            systemImageName: "play.circle.fill"
        )
        AppShortcut(
            intent: PauseDayIntent(),
            phrases: [
                "Pause dans \(.applicationName)",
                "Mettre \(.applicationName) en pause"
            ],
            shortTitle: "Pause",
            systemImageName: "pause.circle.fill"
        )
        AppShortcut(
            intent: ResumeDayIntent(),
            phrases: [
                "Reprendre \(.applicationName)",
                "Reprendre ma journée avec \(.applicationName)"
            ],
            shortTitle: "Reprendre",
            systemImageName: "play.circle"
        )
    }
}

// Pointage/App/AppDelegate.swift
// Démarrage de l'app : notifications, tâches de fond, et reprise du suivi GPS
// quand iOS relance l'app en arrière-plan (départ du domicile, changement de position).

import UIKit
import UserNotifications

/// Onglet affiché (modifiable depuis une notification).
@MainActor
final class AppRouter: ObservableObject {
    static let shared = AppRouter()

    enum Tab: Hashable {
        case today, history, planning, settings
    }

    @Published var tab: Tab = .today

    private init() {}
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        NotificationService.shared.registerCategories()
        BackgroundRefresh.register()
        // Crée le gestionnaire de position tout de suite : indispensable quand iOS
        // relance l'app pour un événement de position.
        LocationTracker.shared.bootstrap()
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let action = response.actionIdentifier
        let tab = response.notification.request.content.userInfo["onglet"] as? String
        Task { @MainActor in
            if action == NotificationService.startAction {
                LocationTracker.shared.startDay(trigger: .notification)
                AppRouter.shared.tab = .today
            } else if tab == "planning" {
                AppRouter.shared.tab = .planning
            }
            completionHandler()
        }
    }
}

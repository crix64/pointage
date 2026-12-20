// Pointage/App/PointageApp.swift
// Point d'entrée SwiftUI.

import SwiftUI

@main
struct PointageApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase

    @StateObject private var tracker = LocationTracker.shared
    @StateObject private var planning = PlanningStore.shared
    @StateObject private var settings = AppSettings.shared
    @StateObject private var mail = MailService.shared
    @StateObject private var router = AppRouter.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(tracker)
                .environmentObject(planning)
                .environmentObject(settings)
                .environmentObject(mail)
                .environmentObject(router)
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            tracker.reloadToday()
            NotificationService.shared.refresh()
            Task {
                await tracker.closeStaleDays()
                await MailService.shared.flush()
            }
        }
    }
}

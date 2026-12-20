// Pointage/Views/ContentView.swift
// Onglets principaux.

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        TabView(selection: $router.tab) {
            TodayView()
                .tabItem { Label("Aujourd'hui", systemImage: "location.circle") }
                .tag(AppRouter.Tab.today)
            HistoryView()
                .tabItem { Label("Historique", systemImage: "calendar") }
                .tag(AppRouter.Tab.history)
            PlanningView()
                .tabItem { Label("Planning", systemImage: "clock") }
                .tag(AppRouter.Tab.planning)
            SettingsView()
                .tabItem { Label("Réglages", systemImage: "gearshape") }
                .tag(AppRouter.Tab.settings)
        }
    }
}

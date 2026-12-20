// Pointage/App/BackgroundRefresh.swift
// Tâche de fond périodique : clôture des journées oubliées et renvoi des mails en attente.

import Foundation
import BackgroundTasks

enum BackgroundRefresh {
    static let identifier = "com.crix64.pointage.envoi"

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: nil) { task in
            guard let refresh = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            handle(refresh)
        }
    }

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 60 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    private static func handle(_ task: BGAppRefreshTask) {
        schedule()
        let work = Task { @MainActor in
            await LocationTracker.shared.closeStaleDays()
            await MailService.shared.flush()
            NotificationService.shared.refresh()
            task.setTaskCompleted(success: true)
        }
        task.expirationHandler = {
            work.cancel()
            task.setTaskCompleted(success: false)
        }
    }
}

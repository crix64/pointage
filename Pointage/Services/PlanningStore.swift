// Pointage/Services/PlanningStore.swift
// Planning enregistré + actions (congés, exceptions, validation de la semaine).

import Foundation

@MainActor
final class PlanningStore: ObservableObject {
    static let shared = PlanningStore()

    private let key = "planning"

    @Published var planning: Planning {
        didSet {
            save()
            NotificationService.shared.refresh()
        }
    }

    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode(Planning.self, from: data) {
            planning = saved
        } else {
            planning = Planning()
        }
        pruneOldOverrides()
    }

    var today: ResolvedDay { planning.resolve(Date()) }

    func resolve(_ date: Date) -> ResolvedDay { planning.resolve(date) }

    func setOverride(_ dayKey: String, plan: DayPlan) {
        planning.overrides[dayKey] = plan
    }

    func clearOverride(_ dayKey: String) {
        planning.overrides[dayKey] = nil
    }

    /// Pose des congés du `from` au `to` inclus.
    func addLeave(from: Date, to: Date, note: String) {
        let cal = Calendar.current
        var day = cal.startOfDay(for: min(from, to))
        let last = cal.startOfDay(for: max(from, to))
        var copy = planning
        while day <= last {
            let key = DayKey.string(for: day)
            var plan = copy.template.plan(forWeekday: cal.component(.weekday, from: day))
            plan.works = false
            plan.note = note.isEmpty ? "Congé" : note
            copy.overrides[key] = plan
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        planning = copy
    }

    var currentWeekKey: String { Planning.weekKey(for: Date()) }

    var isWeekValidated: Bool { planning.validatedWeekKey == currentWeekKey }

    func validateWeek() {
        planning.validatedWeekKey = currentWeekKey
    }

    private func save() {
        if let data = try? JSONEncoder().encode(planning) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    /// Supprime les exceptions de plus de 60 jours.
    private func pruneOldOverrides() {
        guard let limit = Calendar.current.date(byAdding: .day, value: -60, to: Date()) else { return }
        let limitKey = DayKey.string(for: limit)
        let kept = planning.overrides.filter { $0.key >= limitKey }
        if kept.count != planning.overrides.count {
            planning.overrides = kept
        }
    }
}

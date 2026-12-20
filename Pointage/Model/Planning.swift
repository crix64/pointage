// Pointage/Model/Planning.swift
// Semaine type, exceptions (congés, horaires modifiés) et jours fériés français.

import Foundation

struct DayPlan: Codable, Equatable {
    var works: Bool
    /// Minutes depuis minuit (ex. 480 = 8 h 00).
    var startMinutes: Int
    var endMinutes: Int
    var note: String?

    static let standard = DayPlan(works: true, startMinutes: 8 * 60, endMinutes: 17 * 60 + 30, note: nil)
    static let off = DayPlan(works: false, startMinutes: 8 * 60, endMinutes: 17 * 60 + 30, note: nil)
}

struct WeekTemplate: Codable, Equatable {
    /// Index 0 = dimanche … 6 = samedi (comme `Calendar.weekday - 1`).
    var days: [DayPlan]

    static let `default` = WeekTemplate(days: [.off, .standard, .standard, .standard, .standard, .standard, .off])

    func plan(forWeekday weekday: Int) -> DayPlan {
        let i = (weekday - 1) % 7
        return days.indices.contains(i) ? days[i] : .off
    }
}

/// Journée telle qu'elle s'applique réellement (exception > férié > semaine type).
struct ResolvedDay: Equatable {
    let date: Date
    let dayKey: String
    let plan: DayPlan
    /// « Férié : Noël », « Congé »… ou nil pour un jour normal.
    let reason: String?
    let isOverride: Bool
    let start: Date
    let end: Date
}

struct Planning: Codable, Equatable {
    var template: WeekTemplate = .default
    /// Exceptions par jour (clé AAAA-MM-JJ).
    var overrides: [String: DayPlan] = [:]
    /// Lundi (clé) de la dernière semaine validée.
    var validatedWeekKey: String?

    func resolve(_ date: Date, calendar: Calendar = .current) -> ResolvedDay {
        let day = calendar.startOfDay(for: date)
        let key = DayKey.string(for: day, calendar: calendar)
        let plan: DayPlan
        let reason: String?
        let isOverride: Bool

        if let override = overrides[key] {
            plan = override
            isOverride = true
            reason = override.works ? nil : (override.note ?? "Congé")
        } else if let holiday = FrenchHolidays.name(for: day, calendar: calendar) {
            var off = template.plan(forWeekday: calendar.component(.weekday, from: day))
            off.works = false
            plan = off
            isOverride = false
            reason = "Férié : \(holiday)"
        } else {
            plan = template.plan(forWeekday: calendar.component(.weekday, from: day))
            isOverride = false
            reason = nil
        }

        let start = calendar.date(byAdding: .minute, value: plan.startMinutes, to: day) ?? day
        let end = calendar.date(byAdding: .minute, value: plan.endMinutes, to: day) ?? day
        return ResolvedDay(date: day, dayKey: key, plan: plan, reason: reason,
                           isOverride: isOverride, start: start, end: end)
    }

    /// Lundi de la semaine à valider : le lendemain si on est dimanche, sinon le lundi de la semaine en cours.
    static func weekKey(for date: Date, calendar: Calendar = .current) -> String {
        let day = calendar.startOfDay(for: date)
        let weekday = calendar.component(.weekday, from: day) // 1 = dimanche
        let offset = weekday == 1 ? 1 : -(weekday - 2)
        let monday = calendar.date(byAdding: .day, value: offset, to: day) ?? day
        return DayKey.string(for: monday, calendar: calendar)
    }
}

enum FrenchHolidays {
    /// Date de Pâques (algorithme grégorien anonyme / Meeus-Jones-Butcher).
    static func easter(year: Int) -> DateComponents {
        let a = year % 19
        let b = year / 100
        let c = year % 100
        let d = b / 4
        let e = b % 4
        let f = (b + 8) / 25
        let g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4
        let k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let month = (h + l - 7 * m + 114) / 31
        let day = ((h + l - 7 * m + 114) % 31) + 1
        return DateComponents(year: year, month: month, day: day)
    }

    /// Les 11 jours fériés de métropole (clé AAAA-MM-JJ → nom).
    static func holidays(year: Int, calendar: Calendar = .current) -> [String: String] {
        var result: [String: String] = [:]
        func add(_ month: Int, _ day: Int, _ name: String) {
            if let date = calendar.date(from: DateComponents(year: year, month: month, day: day)) {
                result[DayKey.string(for: date, calendar: calendar)] = name
            }
        }
        add(1, 1, "Jour de l'an")
        add(5, 1, "Fête du Travail")
        add(5, 8, "Victoire 1945")
        add(7, 14, "Fête nationale")
        add(8, 15, "Assomption")
        add(11, 1, "Toussaint")
        add(11, 11, "Armistice")
        add(12, 25, "Noël")

        if let easter = calendar.date(from: easter(year: year)) {
            let movable: [(Int, String)] = [(1, "Lundi de Pâques"), (39, "Ascension"), (50, "Lundi de Pentecôte")]
            for (offset, name) in movable {
                if let date = calendar.date(byAdding: .day, value: offset, to: easter) {
                    result[DayKey.string(for: date, calendar: calendar)] = name
                }
            }
        }
        return result
    }

    static func name(for date: Date, calendar: Calendar = .current) -> String? {
        let year = calendar.component(.year, from: date)
        return holidays(year: year, calendar: calendar)[DayKey.string(for: date, calendar: calendar)]
    }
}

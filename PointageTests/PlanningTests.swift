// PointageTests/PlanningTests.swift
// Tests des jours fériés, de la semaine type et des exceptions (congés).

import XCTest
@testable import Pointage

final class PlanningTests: XCTestCase {
    private var paris: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Paris")!
        return c
    }

    private func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        paris.date(from: DateComponents(year: y, month: m, day: d))!
    }

    func testEaster() {
        let e2026 = FrenchHolidays.easter(year: 2026)
        XCTAssertEqual([e2026.month, e2026.day], [4, 5])
        let e2027 = FrenchHolidays.easter(year: 2027)
        XCTAssertEqual([e2027.month, e2027.day], [3, 28])
        let e2025 = FrenchHolidays.easter(year: 2025)
        XCTAssertEqual([e2025.month, e2025.day], [4, 20])
    }

    func testHolidays2027() {
        let h = FrenchHolidays.holidays(year: 2027, calendar: paris)
        XCTAssertEqual(h.count, 11)
        XCTAssertEqual(h["2027-03-29"], "Lundi de Pâques")
        XCTAssertEqual(h["2027-05-06"], "Ascension")
        XCTAssertEqual(h["2027-05-17"], "Lundi de Pentecôte")
        XCTAssertEqual(h["2027-12-25"], "Noël")
    }

    func testTemplateWeekdays() {
        let planning = Planning()
        // Lundi 21/12/2026 travaillé, samedi 26/12 non.
        let monday = planning.resolve(day(2026, 12, 21), calendar: paris)
        XCTAssertTrue(monday.plan.works)
        XCTAssertEqual(monday.dayKey, "2026-12-21")
        XCTAssertEqual(paris.component(.hour, from: monday.start), 8)
        XCTAssertFalse(planning.resolve(day(2026, 12, 26), calendar: paris).plan.works)
    }

    func testHolidayThenOverride() {
        var planning = Planning()
        // Vendredi 25/12/2026 : férié.
        let christmas = planning.resolve(day(2026, 12, 25), calendar: paris)
        XCTAssertFalse(christmas.plan.works)
        XCTAssertEqual(christmas.reason, "Férié : Noël")

        // Une exception l'emporte sur le férié.
        planning.overrides["2026-12-25"] = .standard
        XCTAssertTrue(planning.resolve(day(2026, 12, 25), calendar: paris).plan.works)

        // Congé sur un jour normal.
        planning.overrides["2026-12-22"] = DayPlan(works: false, startMinutes: 480, endMinutes: 1050, note: "RTT")
        let leave = planning.resolve(day(2026, 12, 22), calendar: paris)
        XCTAssertFalse(leave.plan.works)
        XCTAssertEqual(leave.reason, "RTT")
        XCTAssertTrue(leave.isOverride)
    }

    func testWeekKey() {
        // Dimanche 20/12 → semaine du lundi 21/12 ; mercredi 23/12 → lundi 21/12.
        XCTAssertEqual(Planning.weekKey(for: day(2026, 12, 20), calendar: paris), "2026-12-21")
        XCTAssertEqual(Planning.weekKey(for: day(2026, 12, 23), calendar: paris), "2026-12-21")
        XCTAssertEqual(Planning.weekKey(for: day(2026, 12, 21), calendar: paris), "2026-12-21")
    }
}

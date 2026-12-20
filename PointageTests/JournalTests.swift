// PointageTests/JournalTests.swift
// Tests de la chaîne d'empreintes (mêmes valeurs que outils/verifier_journal.py) et des quarts d'heure.

import XCTest
@testable import Pointage

@MainActor
final class JournalTests: XCTestCase {
    private var paris: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Paris")!
        return c
    }

    /// Vecteur calculé par outils/verifier_journal.py : l'app et l'outil doivent donner exactement la même chose.
    func testChainMatchesPythonVerifier() {
        var day = JournalDay(dayKey: "2026-12-21", ownerName: "Test")
        XCTAssertEqual(day.genesisHash, "179f97382b08911bf67e02c46c9b97eb2f60155c15c6721fb754a25eff96ce60")

        let d0 = ChainHash.iso.date(from: "2026-12-21T07:15:03Z")!
        let p0 = day.appendPoint(date: d0, latitude: 43.4832115, longitude: -1.5586631, accuracy: 12.34)
        XCTAssertEqual(ChainHash.canonical(index: 0, date: d0, latitude: 43.4832115, longitude: -1.5586631,
                                           accuracy: 12.34, previousHash: day.genesisHash),
                       "0|2026-12-21T07:15:03Z|43.483212|-1.558663|12.3|179f97382b08911bf67e02c46c9b97eb2f60155c15c6721fb754a25eff96ce60")
        XCTAssertEqual(p0.hash, "8f5905daea4edcc0f436cbf00481ae89f3b37495df83ff90894cd933fe7ff9b5")

        let d1 = ChainHash.iso.date(from: "2026-12-21T07:30:01Z")!
        let p1 = day.appendPoint(date: d1, latitude: 43.49, longitude: -1.47, accuracy: 5.0)
        XCTAssertEqual(p1.hash, "183df73a158b78b5755b2423d8dd0e9cc19ea0fe7c84d5e7a57e156668199d42")
        XCTAssertTrue(day.verifyChain())
    }

    func testTamperingIsDetected() {
        var day = JournalDay(dayKey: "2026-12-21", ownerName: "Test")
        day.appendPoint(date: Date(), latitude: 43.48, longitude: -1.55, accuracy: 10)
        day.appendPoint(date: Date(), latitude: 43.49, longitude: -1.56, accuracy: 10)

        // L'adresse ne fait pas partie de l'empreinte.
        var withAddress = day
        withAddress.points[0].address = "Quelque part"
        XCTAssertTrue(withAddress.verifyChain())

        // Point déplacé.
        var moved = day
        let p = moved.points[0]
        moved.points[0] = LocationPoint(index: p.index, date: p.date, latitude: 45.0, longitude: p.longitude,
                                        accuracy: p.accuracy, address: nil, previousHash: p.previousHash, hash: p.hash)
        XCTAssertFalse(moved.verifyChain())

        // Point supprimé.
        var removed = day
        removed.points.remove(at: 0)
        XCTAssertFalse(removed.verifyChain())
    }

    func testJSONRoundTripKeepsChainValid() throws {
        var day = JournalDay(dayKey: "2026-12-21", ownerName: "Test")
        day.addEvent(.debut, at: Date(), note: "manuel")
        day.appendPoint(date: Date(timeIntervalSince1970: 1_798_000_123.789), latitude: 43.4832115,
                        longitude: -1.5586631, accuracy: 7.25)
        let data = try JournalStore.encoder.encode(day)
        let decoded = try JournalStore.decoder.decode(JournalDay.self, from: data)
        XCTAssertEqual(decoded, day)
        XCTAssertTrue(decoded.verifyChain())
    }

    func testNextQuarter() {
        let cal = paris
        func date(_ h: Int, _ m: Int, _ s: Int = 0) -> Date {
            cal.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: h, minute: m, second: s))!
        }
        XCTAssertEqual(Quarter.next(after: date(8, 0), calendar: cal), date(8, 15))
        XCTAssertEqual(Quarter.next(after: date(8, 7, 30), calendar: cal), date(8, 15))
        XCTAssertEqual(Quarter.next(after: date(8, 15), calendar: cal), date(8, 30))
        XCTAssertEqual(Quarter.next(after: date(8, 59, 59), calendar: cal), date(9, 0))
        XCTAssertEqual(Quarter.next(after: date(23, 50), calendar: cal),
                       cal.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 0, minute: 0))!)
    }

    func testPauseAndStatus() {
        var day = JournalDay(dayKey: "2026-12-21", ownerName: "Test")
        XCTAssertFalse(day.isRunning)
        let t0 = Date(timeIntervalSince1970: 1_798_000_000)
        day.addEvent(.debut, at: t0)
        XCTAssertTrue(day.isRunning)
        day.addEvent(.pause, at: t0.addingTimeInterval(3600))
        XCTAssertTrue(day.isPaused)
        day.addEvent(.reprise, at: t0.addingTimeInterval(3600 + 45 * 60))
        XCTAssertFalse(day.isPaused)
        day.addEvent(.fin, at: t0.addingTimeInterval(8 * 3600))
        XCTAssertEqual(day.pauseDuration(now: t0.addingTimeInterval(9 * 3600)), 45 * 60)
    }
}

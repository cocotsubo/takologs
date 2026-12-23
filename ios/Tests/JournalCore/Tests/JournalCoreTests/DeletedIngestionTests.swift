import XCTest
@testable import JournalCore

/// Une prise supprimée ne doit pas revenir après une synchronisation.
final class DeletedIngestionTests: XCTestCase {
    private func t(_ s: Double) -> Date { Date(timeIntervalSince1970: 1_700_000_000 + s) }

    private func session(_ modified: Double, _ ids: [String], title: String = "origine") -> Experience {
        var e = Experience(id: "S", title: title, experienceDate: t(0),
                           ingestions: ids.map { Ingestion(id: $0, experienceId: "S", substanceName: "Test", ingestionTime: t(0)) })
        e.modifiedAt = t(modified)
        return e
    }
    private func deletedX() -> Experience {
        var e = session(3000, ["X", "Y"])
        e.removeIngestion(id: "X", at: t(3000))
        return e
    }
    private func db(_ e: Experience...) -> JournalDB { var d = JournalDB(); d.experiences = e; return d }
    /// Ce que l'autre appareil reçoit après passage par le JSON du serveur.
    private func viaServer(_ d: JournalDB) throws -> JournalDB { try JSONDecoder().decode(JournalDB.self, from: JSONEncoder().encode(d)) }
    private func merged(_ local: Experience, _ remote: Experience, lastSync: Double) throws -> Experience {
        var d = db(local)
        d.merge(try viaServer(db(remote)), lastSync: t(lastSync))
        XCTAssertEqual(d.experiences.count, 1)
        return d.experiences[0]
    }

    func testDeletionThenSyncFromOtherDevice() throws {
        XCTAssertEqual(deletedX().ingestions.map(\.id), ["Y"])
        // Autre appareil : copie ancienne non modifiée, avec la prise.
        let other = try merged(session(2000, ["X", "Y"]), deletedX(), lastSync: 2500)
        XCTAssertEqual(other.ingestions.map(\.id), ["Y"])
        XCTAssertEqual(other.deletedIngestions, [DeletedIngestion(id: "X", at: t(3000))])
        // Appareil d'origine : le serveur renvoie encore la prise (ancien serveur ou ancienne app), même date.
        let back = try merged(deletedX(), session(3000, ["X", "Y"]), lastSync: 4000)
        XCTAssertEqual(back.ingestions.map(\.id), ["Y"])
        XCTAssertEqual(back.deletedIngestions.count, 1)
    }

    func testConcurrentEditAndDeletion() throws {
        let edited = session(4000, ["X", "Y", "Z"], title: "modifiée")
        for (local, remote) in [(edited, deletedX()), (deletedX(), edited)] {
            let m = try merged(local, remote, lastSync: 2500)
            XCTAssertEqual(m.title, "modifiée")
            XCTAssertEqual(m.ingestions.map(\.id), ["Y", "Z"])
            XCTAssertEqual(m.deletedIngestions.map(\.id), ["X"])
        }
    }

    func testJournalWithoutMarkerIsUnchanged() throws {
        let old = session(3000, ["X", "Y"])
        let json = try XCTUnwrap(String(data: JSONEncoder().encode(old), encoding: .utf8))
        XCTAssertFalse(json.contains("deletedIngestions"))
        let m = try merged(session(2000, ["X"]), old, lastSync: 2500)
        XCTAssertEqual(m.ingestions.map(\.id), ["X", "Y"])
        XCTAssertTrue(m.deletedIngestions.isEmpty)
    }

    func testMarkerIsScopedToItsSessionAndReadLeniently() throws {
        var copy = session(3000, ["X"]); copy.id = "S2"
        var d = db(deletedX(), copy)
        d.merge(JournalDB(), lastSync: nil)
        XCTAssertEqual(d.experiences.first { $0.id == "S2" }?.ingestions.map(\.id), ["X"])

        let raw = #"{"id":"S","deletedIngestions":["A",{"id":"B","at":"2023-11-14T22:13:20.000Z"},{"at":"x"}]}"#
        let e = try JSONDecoder().decode(Experience.self, from: Data(raw.utf8))
        XCTAssertEqual(e.deletedIngestions, [DeletedIngestion(id: "A", at: nil), DeletedIngestion(id: "B", at: t(0))])
    }

    /// Le comportement existant ne change pas : sessions supprimées, version la plus récente, version locale non synchronisée.
    func testSessionRulesAreKept() throws {
        XCTAssertEqual(try merged(session(2000, [], title: "local"), session(3000, [], title: "serveur"), lastSync: 1000).title, "serveur")
        XCTAssertEqual(try merged(session(5000, [], title: "local"), session(4000, [], title: "serveur"), lastSync: 1000).title, "local")
        XCTAssertEqual(try merged(session(2000, [], title: "local"), session(1000, [], title: "serveur"), lastSync: 3000).title, "serveur")
        var d = JournalDB(); d.deleted = ["S"]
        d.merge(db(session(2000, [])), lastSync: nil)
        XCTAssertTrue(d.experiences.isEmpty)
        XCTAssertEqual(d.deleted, ["S"])
    }
}

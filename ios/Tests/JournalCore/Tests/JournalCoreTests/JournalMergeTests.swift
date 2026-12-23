import XCTest
@testable import JournalCore

/// Une prise supprimée ne doit pas revenir après une synchronisation.
final class JournalMergeTests: XCTestCase {
    private func t(_ s: Double) -> Date { Date(timeIntervalSince1970: 1_700_000_000 + s) }

    private func db(_ modified: Double, _ ids: [String], title: String = "origine", deleted: [String] = []) -> JournalDB {
        var e = Experience(id: "S", title: title, experienceDate: t(0),
                           ingestions: ids.map { Ingestion(id: $0, experienceId: "S", substanceName: "Test", ingestionTime: t(0)) })
        e.modifiedAt = t(modified)
        var d = JournalDB()
        d.experiences = [e]; d.deleted = deleted
        return d
    }
    /// Session X + Y dont la prise X vient d'être supprimée.
    private func deletedX() -> JournalDB {
        var d = db(2000, ["X", "Y"])
        d.deleteIngestion(id: "X", at: t(3000))
        return d
    }
    /// L'autre journal passe par le JSON, comme avec le serveur.
    private func merged(_ local: JournalDB, _ remote: JournalDB, lastSync: Double) throws -> JournalDB {
        var d = local
        d.merge(try JSONDecoder().decode(JournalDB.self, from: JSONEncoder().encode(remote)), lastSync: t(lastSync))
        return d
    }
    private func doses(_ d: JournalDB) -> [String] { d.experiences.flatMap { $0.ingestions.map(\.id) } }

    func testDeletionIsRecordedInSharedList() {
        let d = deletedX()
        XCTAssertEqual(doses(d), ["Y"])
        XCTAssertEqual(d.deleted, ["X"])
        XCTAssertEqual(d.experiences[0].modifiedAt, t(3000))
        var same = d
        same.deleteIngestion(id: "inconnue", at: t(4000))
        XCTAssertEqual(same, d)
    }

    func testDeletionThenSyncFromOtherDevice() throws {
        // Autre appareil : copie ancienne non modifiée, avec la prise.
        let other = try merged(db(2000, ["X", "Y"]), deletedX(), lastSync: 2500)
        XCTAssertEqual(doses(other), ["Y"])
        XCTAssertEqual(other.deleted, ["X"])
        // Appareil d'origine : le serveur renvoie encore la prise (ancien serveur ou ancienne app), même date.
        let back = try merged(deletedX(), db(3000, ["X", "Y"]), lastSync: 4000)
        XCTAssertEqual(doses(back), ["Y"])
        XCTAssertEqual(back.deleted, ["X"])
    }

    func testConcurrentEditAndDeletion() throws {
        let edited = db(4000, ["X", "Y", "Z"], title: "modifiée")
        for (local, remote) in [(edited, deletedX()), (deletedX(), edited)] {
            let m = try merged(local, remote, lastSync: 2500)
            XCTAssertEqual(m.experiences.map(\.title), ["modifiée"])
            XCTAssertEqual(doses(m), ["Y", "Z"])
            XCTAssertEqual(m.deleted, ["X"])
        }
    }

    func testOldJournalWithoutDeletedDosesIsUnchanged() throws {
        let m = try merged(db(2000, ["X"]), db(3000, ["X", "Y"]), lastSync: 2500)
        XCTAssertEqual(doses(m), ["X", "Y"])
        XCTAssertEqual(m.deleted, [])
        // Très ancien journal : pas de champ `deleted` du tout.
        XCTAssertEqual(try JSONDecoder().decode(JournalDB.self, from: Data(#"{"experiences":[]}"#.utf8)).deleted, [])
    }

    /// Le comportement existant ne change pas : sessions supprimées, version la plus récente, version locale non synchronisée.
    func testSessionRulesAreKept() throws {
        func title(_ local: Double, _ remote: Double, _ lastSync: Double) throws -> [String] {
            try merged(db(local, [], title: "local"), db(remote, [], title: "serveur"), lastSync: lastSync).experiences.map(\.title)
        }
        XCTAssertEqual(try title(2000, 3000, 1000), ["serveur"])
        XCTAssertEqual(try title(5000, 4000, 1000), ["local"])
        XCTAssertEqual(try title(2000, 1000, 3000), ["serveur"])
        var d = JournalDB(); d.deleted = ["S"]
        let m = try merged(d, db(2000, []), lastSync: 0)
        XCTAssertTrue(m.experiences.isEmpty)
        XCTAssertEqual(m.deleted, ["S"])
    }

    /// Réimporter un export après une suppression : la prise revient avec un nouvel id et survit à la synchro suivante.
    func testImportAfterDeletionSurvivesSync() throws {
        var d = deletedX()
        let export = db(2000, ["X", "Y"]).experiences[0]
        let e = JournalDB.readyToImport(export, existing: ["S"], gone: Set(d.deleted))
        XCTAssertNotEqual(e.id, "S")
        XCTAssertNotEqual(e.ingestions[0].id, "X")
        XCTAssertEqual(e.ingestions[1].id, "Y")
        XCTAssertTrue(e.ingestions.allSatisfy { $0.experienceId == e.id })
        d.experiences.append(e)
        let m = try merged(d, deletedX(), lastSync: 2500)
        XCTAssertEqual(m.experiences.first { $0.id == e.id }?.ingestions.count, 2)
    }
}

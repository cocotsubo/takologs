import Foundation
import SwiftUI

/// Prise encore active (dans sa fenêtre de durée totale).
struct ActiveIngestion: Identifiable {
    var ingestion: Ingestion
    var experienceId: String
    var substance: Substance?
    var params: CurveParams
    var start: Date
    var end: Date
    var id: String { ingestion.id }
}

/// Session en cours = expérience qui contient au moins une prise active.
struct LiveSession {
    var experience: Experience
    var items: [ActiveIngestion]     // toutes les prises de la fenêtre (actives ou récentes)
    var start: Date
    var end: Date
    var phaseCode: String
    var curve: [Double]              // 48 points
    var nowFraction: Double
}

@MainActor
final class JournalStore: ObservableObject {
    @Published private(set) var db = JournalDB() { didSet { rebuildCaches() } }
    @Published var lastError: String?
    /// Incrémenté à chaque modification : clé légère pour les calculs mis en cache dans les vues.
    /// (pas @Published : `db` prévient déjà les vues, deux signaux par modification doublaient les rendus.)
    private(set) var revision = 0

    // Caches (le journal peut contenir des milliers de prises : on ne trie / n'aplatit qu'une fois par modification).
    private var experiencesCache: [Experience] = []
    private var ingestionsCache: [Ingestion] = []      // triées par date croissante
    private var indexById: [String: Int] = [:]
    private var liveCache: (date: Date, revision: Int, value: LiveSession?)?

    /// Passe 12 : vrai quand la modification en cours ne touche aucune prise (titre, note, favori…) :
    /// on évite alors de ré-aplatir et retrier des milliers de prises à chaque lettre tapée.
    private var keepIngestionCache = false

    /// Une seule écriture de `db` par action (avant : jusqu'à 4, donc 4 reconstructions de caches).
    private func mutate(ingestionsUnchanged: Bool = false, _ body: (inout JournalDB) -> Void) {
        var copy = db
        body(&copy)
        keepIngestionCache = ingestionsUnchanged
        db = copy
        keepIngestionCache = false
    }

    private func rebuildCaches() {
        experiencesCache = db.experiences.sorted { $0.experienceDate > $1.experienceDate }
        var idx: [String: Int] = [:]
        idx.reserveCapacity(db.experiences.count)
        for (i, e) in db.experiences.enumerated() { idx[e.id] = i }
        indexById = idx
        liveCache = nil
        revision &+= 1
        if keepIngestionCache { return }
        var all: [Ingestion] = []
        all.reserveCapacity(db.experiences.reduce(0) { $0 + $1.ingestions.count })
        for exp in db.experiences {
            for ing in exp.ingestions {
                var i = ing
                i.route = Route.normalize(ing.route)
                i.experienceId = exp.id
                all.append(i)
            }
        }
        all.sort { $0.ingestionTime < $1.ingestionTime }
        ingestionsCache = all
    }

    private var fileURL: URL
    /// Écritures en série, hors du fil d'affichage : une ancienne version ne peut jamais écraser une plus récente.
    private static let ioQueue = DispatchQueue(label: "takologs.journal.io", qos: .utility)
    private var pendingSave: DispatchWorkItem?
    private var dirty = false
    /// Journal leurre affiché (code leurre ou secousse) : le vrai journal n'est pas chargé en mémoire.
    @Published private(set) var isDecoy = false

    private static var dir: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    init() {
        fileURL = Self.dir.appendingPathComponent("journal.json")
        UserDefaults.standard.set(false, forKey: "takologs-decoy-active")
        // 51.4 : la démonstration ne survit pas à un redémarrage de l'app (on repart toujours sur le vrai journal).
        if AppSettings.shared.v.demoMode { AppSettings.shared.v.demoMode = false }
        load()
    }

    /// 51.4 : mode démonstration (journal factice, le vrai journal n'est pas chargé). Protégé comme le journal leurre :
    /// pas de synchronisation, pas de partage communautaire.
    @Published private(set) var isDemo = false

    func setDemo(_ on: Bool) {
        guard on != isDemo else { return }
        flush()
        isDemo = on
        isDecoy = on
        fileURL = Self.dir.appendingPathComponent(on ? "journal-demo.json" : "journal.json")
        db = JournalDB()
        if on {
            db = DemoJournal.generate()
            rebuildTolerance()
            dirty = true
            flush()
        } else {
            load()
        }
    }

    /// Bascule entre le vrai journal et le journal leurre.
    func setDecoy(_ on: Bool) {
        guard on != isDecoy else { return }
        flush()
        isDecoy = on
        UserDefaults.standard.set(on, forKey: "takologs-decoy-active")
        fileURL = Self.dir.appendingPathComponent(on ? "journal-alt.json" : "journal.json")
        db = JournalDB()
        load()
        if on && db.experiences.isEmpty {
            db = DecoyJournal.generate()
            rebuildTolerance()
            dirty = true
            flush()
        }
    }

    // MARK: Persistance

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        if let parsed = try? JSONDecoder().decode(JournalDB.self, from: data) { db = parsed }
    }

    nonisolated private static func write(_ snapshot: JournalDB, to url: URL) throws {
        let data = try JSONEncoder().encode(snapshot)
        // Chiffré par iOS (Data Protection) tant que l'iPhone n'a pas été déverrouillé.
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// Passe 12 : encodage et écriture en arrière-plan (avant : sur le fil d'affichage, d'où un blocage à chaque modification).
    private func scheduleSave() {
        pendingSave?.cancel()
        dirty = true
        let snapshot = db, url = fileURL, rev = revision
        let item = DispatchWorkItem { [weak self] in
            var message: String?
            do { try Self.write(snapshot, to: url) } catch { message = error.localizedDescription }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if let message { self?.lastError = message }
                    else if let self, self.revision == rev { self.dirty = false }
                    NotificationCenter.default.post(name: .takoJournalSaved, object: nil)
                }
            }
        }
        pendingSave = item
        Self.ioQueue.asyncAfter(deadline: .now() + 0.4, execute: item)
    }

    /// Écrit immédiatement (utile avant fermeture ou export). Ne fait rien si tout est déjà sur le disque.
    func flush() {
        guard dirty else { return }
        pendingSave?.cancel()
        let snapshot = db, url = fileURL
        do {
            try Self.ioQueue.sync { try Self.write(snapshot, to: url) }
            dirty = false
        } catch { lastError = error.localizedDescription }
    }

    // MARK: Accès

    var experiences: [Experience] { experiencesCache }

    func experience(id: String) -> Experience? {
        guard let i = indexById[id], i < db.experiences.count else { return nil }
        return db.experiences[i]
    }

    /// Toutes les prises, triées par date croissante (cache).
    var allIngestions: [Ingestion] { ingestionsCache }

    /// Prises récentes (parcourt la fin du cache trié, sans relire tout le journal).
    func recentIngestions(since: Date) -> ArraySlice<Ingestion> {
        var lo = 0, hi = ingestionsCache.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if ingestionsCache[mid].ingestionTime < since { lo = mid + 1 } else { hi = mid }
        }
        return ingestionsCache[lo...]
    }

    // MARK: Expériences

    @discardableResult
    func upsert(_ exp: Experience) -> Experience {
        var e = exp
        e.modifiedAt = Date()
        if e.title.trimmingCharacters(in: .whitespaces).isEmpty { e.title = L10n.shared.longDate(e.experienceDate) }
        for i in e.ingestions.indices { e.ingestions[i].experienceId = e.id }
        let idx = indexById[e.id]
        let same = idx.map { db.experiences[$0].ingestions == e.ingestions } ?? e.ingestions.isEmpty
        mutate(ingestionsUnchanged: same) { d in
            if let idx { d.experiences[idx] = e } else { d.experiences.insert(e, at: 0) }
            if !same { Self.rebuildTolerance(in: &d) }
        }
        scheduleSave()
        return e
    }

    func deleteExperience(id: String) {
        // Supprime aussi les photos, vocaux et fichiers des notes de la session.
        db.experiences.first { $0.id == id }?.timedNotes.flatMap(\.attachments).forEach(NoteMedia.delete)
        mutate { d in
            d.experiences.removeAll { $0.id == id }
            if !d.deleted.contains(id) { d.deleted.append(id) }
            if d.deleted.count > 5000 { d.deleted.removeFirst(d.deleted.count - 5000) }
            Self.rebuildTolerance(in: &d)
        }
        scheduleSave()
    }

    /// Ajoute une prise à une expérience existante, ou en crée une nouvelle. Retourne l'id de l'expérience.
    @discardableResult
    func add(_ ingestion: Ingestion, to experienceId: String?) -> String {
        var ing = ingestion
        if let id = experienceId, let idx = db.experiences.firstIndex(where: { $0.id == id }) {
            ing.experienceId = id
            mutate { d in
                d.experiences[idx].ingestions.append(ing)
                d.experiences[idx].ingestions.sort { $0.ingestionTime < $1.ingestionTime }
                d.experiences[idx].modifiedAt = Date()
                Self.noteTolerance(ing, in: &d)
            }
            scheduleSave()
            return id
        }
        let exp = Experience(title: L10n.shared.longDate(ing.ingestionTime), experienceDate: ing.ingestionTime, ingestions: [])
        var e = exp
        e.modifiedAt = Date()
        ing.experienceId = e.id
        e.ingestions = [ing]
        mutate { d in
            d.experiences.insert(e, at: 0)
            Self.noteTolerance(ing, in: &d)
        }
        scheduleSave()
        return e.id
    }

    func update(_ ingestion: Ingestion) {
        for ei in db.experiences.indices {
            if let ii = db.experiences[ei].ingestions.firstIndex(where: { $0.id == ingestion.id }) {
                mutate { d in
                    d.experiences[ei].ingestions[ii] = ingestion
                    d.experiences[ei].ingestions.sort { $0.ingestionTime < $1.ingestionTime }
                    d.experiences[ei].modifiedAt = Date()
                    Self.rebuildTolerance(in: &d)
                }
                scheduleSave()
                return
            }
        }
    }

    func deleteIngestion(id: String) {
        mutate { d in
            for ei in d.experiences.indices where d.experiences[ei].ingestions.contains(where: { $0.id == id }) {
                d.experiences[ei].ingestions.removeAll { $0.id == id }
                d.experiences[ei].modifiedAt = Date()
            }
            Self.rebuildTolerance(in: &d)
        }
        scheduleSave()
    }

    /// Dernière expérience créée dans les `hours` dernières heures (pour y rattacher une nouvelle prise).
    func recentExperience(within hours: Double? = nil, now: Date = Date()) -> Experience? {
        let hours = hours ?? AppSettings.shared.sessionGapHours
        return experiences.first { exp in
            let last = exp.ingestions.map(\.ingestionTime).max() ?? exp.experienceDate
            return now.timeIntervalSince(last) < hours * 3600 && last <= now.addingTimeInterval(3600)
        }
    }

    // MARK: Tolérance

    private static func noteTolerance(_ ing: Ingestion, in d: inout JournalDB) {
        let day = ISO.day(ing.ingestionTime)
        if let i = d.tolerance.firstIndex(where: { $0.substanceName.lowercased() == ing.substanceName.lowercased() }) {
            if day >= d.tolerance[i].lastTakenDate { d.tolerance[i].lastTakenDate = day }
        } else {
            d.tolerance.insert(ToleranceEntry(substanceName: ing.substanceName, lastTakenDate: day), at: 0)
        }
    }

    func rebuildTolerance() {
        mutate(ingestionsUnchanged: true) { Self.rebuildTolerance(in: &$0) }
    }

    /// Recalcule la dernière prise de chaque substance en conservant les durées de réinitialisation choisies.
    /// Passe 12 : compare des dates, et ne formate qu'une date par substance (avant : une par prise).
    private static func rebuildTolerance(in d: inout JournalDB) {
        var keyOf: [String: String] = [:]
        var latest: [String: (name: String, date: Date)] = [:]
        for exp in d.experiences {
            for ing in exp.ingestions {
                let key: String
                if let k = keyOf[ing.substanceName] { key = k } else {
                    key = ing.substanceName.trimmingCharacters(in: .whitespaces).lowercased()
                    keyOf[ing.substanceName] = key
                }
                if key.isEmpty { continue }
                if let l = latest[key], l.date >= ing.ingestionTime { continue }
                latest[key] = (ing.substanceName, ing.ingestionTime)
            }
        }
        let existing = Dictionary(d.tolerance.map { ($0.substanceName.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
        var out: [ToleranceEntry] = []
        for (key, v) in latest {
            let old = existing[key]
            out.append(ToleranceEntry(id: old?.id ?? UUID().uuidString, substanceName: old?.substanceName ?? v.name,
                                      lastTakenDate: ISO.day(v.date), resetDays: old?.resetDays ?? 14))
        }
        out.sort { $0.lastTakenDate == $1.lastTakenDate ? $0.substanceName < $1.substanceName : $0.lastTakenDate > $1.lastTakenDate }
        d.tolerance = out
    }

    func setResetDays(id: String, days: Int) {
        if let i = db.tolerance.firstIndex(where: { $0.id == id }) {
            mutate(ingestionsUnchanged: true) { $0.tolerance[i].resetDays = max(1, days) }
            scheduleSave()
        }
    }

    // MARK: Session en cours

    /// Les traitements de fond (catégorie « médicament » ou durée > 16 h) ne pilotent pas la courbe de session :
    /// sinon un antidépresseur quotidien étire la fenêtre sur des centaines d'heures.
    func countsForLiveCurve(_ sub: Substance?, params: CurveParams) -> Bool {
        if AppSettings.shared.medsInCurve { return true }
        if sub?.category == "medication" { return false }
        return params.total <= 16 * 60
    }

    func activeIngestions(now: Date = Date(), catalog: Catalog) -> [ActiveIngestion] {
        var out: [ActiveIngestion] = []
        for ing in recentIngestions(since: now.addingTimeInterval(-36 * 3600)) where ing.ingestionTime <= now {
            let sub = catalog.find(name: ing.substanceName)
            let p = ing.curveParams(sub)
            guard countsForLiveCurve(sub, params: p) else { continue }
            let end = ing.ingestionTime.addingTimeInterval(p.total * 60)
            if now < end {
                out.append(ActiveIngestion(ingestion: ing, experienceId: ing.experienceId ?? "", substance: sub, params: p, start: ing.ingestionTime, end: end))
            }
        }
        return out
    }

    func liveSession(now: Date = Date(), catalog: Catalog) -> LiveSession? {
        // Cache de 20 s : la Live Activity et la musique appellent souvent cette fonction.
        if let c = liveCache, c.revision == revision, abs(now.timeIntervalSince(c.date)) < 20 {
            guard var v = c.value else { return nil }
            v.nowFraction = min(max(now.timeIntervalSince(v.start) / max(v.end.timeIntervalSince(v.start), 1), 0), 1)
            return v
        }
        let value = computeLiveSession(now: now, catalog: catalog)
        liveCache = (now, revision, value)
        return value
    }

    private func computeLiveSession(now: Date, catalog: Catalog) -> LiveSession? {
        let active = activeIngestions(now: now, catalog: catalog)
        guard let newest = active.max(by: { $0.start < $1.start }), let exp = experience(id: newest.experienceId) else { return nil }
        // Fenêtre : prises de l'expérience commencées dans les 24 h.
        let items: [ActiveIngestion] = exp.ingestions
            .filter { now.timeIntervalSince($0.ingestionTime) < 24 * 3600 && $0.ingestionTime <= now.addingTimeInterval(60) }
            .compactMap { ing -> ActiveIngestion? in
                let sub = catalog.find(name: ing.substanceName)
                let p = ing.curveParams(sub)
                guard countsForLiveCurve(sub, params: p) else { return nil }
                return ActiveIngestion(ingestion: ing, experienceId: exp.id, substance: sub, params: p,
                                       start: ing.ingestionTime, end: ing.ingestionTime.addingTimeInterval(p.total * 60))
            }
            .sorted { $0.start < $1.start }
        guard let start = items.map(\.start).min(), let end = items.map(\.end).max(), end > start else { return nil }

        let rawAmps = items.map { catalog.amplitude($0.substance, dose: $0.ingestion.dose, unit: $0.ingestion.doseUnit, route: $0.ingestion.route) }
        let amps = CurveMath.normalize(rawAmps, ceiling: 0.88)
        let curveItems = zip(items, amps).map { CurveMath.Item(start: $0.start, params: $0.params, amplitude: $1) }
        let curve = CurveMath.samples(curveItems, from: start, to: end, count: 48)
        let frac = min(max(now.timeIntervalSince(start) / end.timeIntervalSince(start), 0), 1)

        // Phase de la prise la plus récente encore active.
        let minutes = now.timeIntervalSince(newest.start) / 60
        let phase = CurveMath.phase(newest.params, minutesSince: minutes)
        return LiveSession(experience: exp, items: items, start: start, end: end, phaseCode: phase, curve: curve, nowFraction: frac)
    }

    // MARK: Import / export

    func exportJSON() -> Data? {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let d = try? enc.encode(db) { return d }
        // 51.8 : une valeur non numérique (NaN, infini) dans une ancienne prise faisait échouer tout l'export.
        enc.nonConformingFloatEncodingStrategy = .convertToString(positiveInfinity: "0", negativeInfinity: "0", nan: "0")
        return try? enc.encode(db)
    }

    func exportCSV() -> Data {
        func esc(_ s: String) -> String {
            s.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" }) ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
        }
        var lines = ["experience,date,substance,route,dose,unit,notes"]
        for exp in experiences {
            for ing in exp.sortedIngestions {
                lines.append([esc(exp.title), ISO.string(ing.ingestionTime), esc(ing.substanceName), esc(ing.route),
                              ing.dose.map { String($0) } ?? "", esc(ing.doseUnit), esc(ing.notes)].joined(separator: ","))
            }
        }
        return lines.joined(separator: "\n").data(using: .utf8) ?? Data()
    }

    /// Importe un fichier .json (TakoLogs, PsychonautWiki Journal, ou liste d'expériences). Retourne le nombre d'expériences ajoutées.
    @discardableResult
    func importFile(data: Data) throws -> Int {
        let exps = try JournalImporter.parse(data)
        guard !exps.isEmpty else { throw ImportError.empty }
        var added = 0
        var incoming: [Experience] = []
        let existingIds = Set(db.experiences.map(\.id))
        for var e in exps {
            if existingIds.contains(e.id) { e.id = UUID().uuidString }
            for i in e.ingestions.indices { e.ingestions[i].experienceId = e.id }
            incoming.append(e)
            added += 1
        }
        mutate { d in
            d.experiences.append(contentsOf: incoming)
            Self.rebuildTolerance(in: &d)
        }
        scheduleSave()
        return added
    }

    /// Remplace tout le contenu (restauration depuis le serveur).
    func replaceAll(_ newDB: JournalDB) {
        db = newDB
        rebuildTolerance()
        scheduleSave()
    }

    /// Fusion "par id" (même logique que journal-api.php : les éléments entrants gagnent).
    /// Fusionne un autre journal (serveur, sauvegarde).
    /// - Les suppressions des deux côtés sont respectées.
    /// - Pour une même session, la version modifiée le plus récemment gagne ; une session modifiée ici depuis la dernière
    ///   synchronisation n'est plus écrasée par l'ancienne copie du serveur (modifications hors ligne perdues avant).
    func merge(_ other: JournalDB, lastSync: Date? = nil) {
        let deleted = Set(db.deleted).union(other.deleted)
        var byId = Dictionary(db.experiences.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for r in other.experiences {
            guard let l = byId[r.id] else { byId[r.id] = r; continue }
            let lm = l.modifiedAt ?? .distantPast, rm = r.modifiedAt ?? .distantPast
            if rm > lm { byId[r.id] = r }
            else if lm > (lastSync ?? .distantPast) { continue }   // modifiée ici depuis la dernière synchro
            else { byId[r.id] = r }
        }
        for id in deleted { byId.removeValue(forKey: id) }
        mutate { d in
            d.deleted = Array(deleted)
            d.experiences = Array(byId.values)
            Self.rebuildTolerance(in: &d)
        }
        scheduleSave()
    }

    func eraseAll() {
        db = JournalDB()
        scheduleSave()
    }
}

extension Notification.Name {
    static let takoJournalSaved = Notification.Name("takologs-journal-saved")
}

enum ImportError: LocalizedError {
    case empty, invalid
    var errorDescription: String? {
        switch self {
        case .empty: return T("profile.importEmpty")
        case .invalid: return T("profile.importBad")
        }
    }
}

// MARK: - Importeur (PsychonautWiki Journal, TakoLogs, formats génériques)

enum JournalImporter {
    private static let colors: [String: String] = [
        "red": "#c9493f", "fire_engine_red": "#d94b3d", "orange": "#d9893b", "aureate_gold": "#c9a15a", "yellow": "#c9b04a",
        "bronze": "#b07a45", "khaki": "#9a8b4a", "green": "#3d8a5f", "sea_green": "#3d8a6e", "mint": "#5aaa7a", "teal": "#3d8a8a",
        "cyan": "#4aa0b5", "blue": "#4a6fa0", "royal_blue": "#3d5a9a", "indigo": "#5a4a9a", "blue_violet": "#6a4aaa",
        "purple": "#7a4a9a", "magenta": "#9a4a8a", "grayish_magenta": "#8a6a80", "pink": "#c96a8a", "rose_quartz": "#c98a9a",
        "brown": "#8a5a3a", "saddle_brown": "#7a4a28", "gray": "#7a7a7a", "grey": "#7a7a7a", "white": "#cfcfcf", "black": "#3a3a3a",
        "night_azure": "#3d5a8a", "deep_harbor_blue": "#2f4a6e", "storm_slate_blue": "#5a6a8a",
    ]
    private static let shulginMap: [String: String] = [
        "minus": "minus", "plusminus": "plusminus", "plus_minus": "plusminus", "plus": "plus", "twoplus": "twoplus", "threeplus": "threeplus", "fourplus": "fourplus", "plusfour": "fourplus",
    ]

    static func date(_ value: Any?) -> Date? {
        guard let value else { return nil }
        if let n = value as? NSNumber {
            let v = n.doubleValue
            if v > 1e14 { return Date(timeIntervalSince1970: v / 1e6) }
            if v > 1e11 { return Date(timeIntervalSince1970: v / 1000) }
            if v > 1e9 { return Date(timeIntervalSince1970: v) }
            return nil
        }
        if let s = value as? String {
            if let d = Double(s.trimmingCharacters(in: .whitespaces)), d > 1e9 { return date(NSNumber(value: d)) }
            return ISO.parse(s)
        }
        if let o = value as? [String: Any] {
            return date(o["time"]) ?? date(o["seconds"]) ?? date(o["millis"])
        }
        return nil
    }

    private static func color(_ value: Any?) -> String? {
        guard let s = (value as? String)?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return nil }
        if s.hasPrefix("#") { return s }
        return colors[s.lowercased().replacingOccurrences(of: " ", with: "_")] ?? s
    }

    private static func feeling(from level: String?) -> Int? {
        switch level {
        case nil: return nil
        case "fourplus", "threeplus": return 5
        case "twoplus": return 4
        case "plus": return 3
        case "plusminus": return 2
        default: return 1
        }
    }

    static func parse(_ data: Data) throws -> [Experience] {
        guard let root = try? JSONSerialization.jsonObject(with: data) else { throw ImportError.invalid }
        if let obj = root as? [String: Any], obj["piruExportVersion"] != nil || obj["doseEntries"] != nil { return fromPiru(obj) }
        if isPsychonautWiki(root) { return fromPW(root) }
        if let arr = root as? [Any] { return arr.compactMap { generic($0) } }
        guard let obj = root as? [String: Any] else { throw ImportError.invalid }
        let nested = (obj["data"] as? [String: Any]) ?? (obj["journal"] as? [String: Any])
        let list = (obj["experiences"] as? [Any]) ?? (obj["sessions"] as? [Any])
            ?? (nested?["experiences"] as? [Any]) ?? (nested?["sessions"] as? [Any]) ?? (obj["entries"] as? [Any])
        guard let list, !list.isEmpty else { return [] }
        return list.compactMap { generic($0) }
    }

    static func isPsychonautWiki(_ root: Any) -> Bool {
        guard let obj = root as? [String: Any] else { return false }
        let list = (obj["experiences"] as? [Any]) ?? (obj["journal"] as? [Any]) ?? (obj["data"] as? [Any])
        guard let list, !list.isEmpty else { return false }
        if obj["exportSource"] is String || obj["customUnits"] is [Any] { return true }
        guard let first = list.first as? [String: Any] else { return false }
        if first["creationDate"] is NSNumber || first["sortDate"] is NSNumber { return true }
        if let ings = first["ingestions"] as? [[String: Any]], let f = ings.first,
           f["administrationRoute"] != nil || f["time"] != nil || f["customUnitId"] != nil { return true }
        return false
    }

    private static func fromPW(_ root: Any) -> [Experience] {
        guard let obj = root as? [String: Any] else { return [] }
        // Substances personnalisées de PsychonautWiki Journal → substances personnalisées TakoLogs (si le nom n'existe pas déjà).
        let customs = (obj["customSubstances"] as? [[String: Any]]) ?? []
        if !customs.isEmpty {
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let store = CustomSubstanceStore.shared
                    for c in customs {
                        guard let name = (c["name"] as? String)?.trimmingCharacters(in: .whitespaces), !name.isEmpty,
                              !store.items.contains(where: { norm($0.name) == norm(name) }) else { continue }
                        var item = CustomSubstance(name: name)
                        item.unit = (c["units"] as? String) ?? "mg"
                        item.description = (c["description"] as? String) ?? ""
                        store.upsert(item)
                    }
                }
            }
        }
        let list = (obj["experiences"] as? [[String: Any]]) ?? []
        var units: [Int: [String: Any]] = [:]
        for u in (obj["customUnits"] as? [[String: Any]]) ?? [] {
            if let id = (u["id"] as? NSNumber)?.intValue { units[id] = u }
        }
        var out: [Experience] = []
        for e in list.prefix(800) {
            let ingsRaw = (e["ingestions"] as? [[String: Any]]) ?? []
            let expDate = date(e["sortDate"]) ?? date(e["creationDate"]) ?? date(e["experienceDate"]) ?? date(ingsRaw.first?["time"]) ?? Date()
            let title = ((e["title"] as? String) ?? "").trimmingCharacters(in: .whitespaces)
            var notes: [String] = []
            if let t = e["text"] as? String, !t.isEmpty { notes.append(t) }
            var timed: [TimedNote] = []
            for tn in (e["timedNotes"] as? [[String: Any]]) ?? [] {
                guard let note = tn["note"] as? String, !note.isEmpty else { continue }
                timed.append(TimedNote(time: date(tn["time"]) ?? expDate, text: note))
            }
            var shulgin: [ShulginPoint] = []
            for r in (e["ratings"] as? [[String: Any]]) ?? [] {
                let key = ((r["option"] as? String) ?? "").lowercased().filter { $0.isLetter }
                if let lvl = shulginMap[key] { shulgin.append(ShulginPoint(time: date(r["time"]) ?? expDate, level: lvl)) }
            }
            let expId = UUID().uuidString
            var ings: [Ingestion] = []
            for raw in ingsRaw.prefix(250) {
                let unit = (raw["customUnitId"] as? NSNumber).flatMap { units[$0.intValue] }
                let comp = (unit?["doseComponents"] as? [[String: Any]])?.first
                var name = ((raw["substanceName"] as? String) ?? "").trimmingCharacters(in: .whitespaces)
                var dose = (raw["dose"] as? NSNumber)?.doubleValue
                var u = (raw["units"] as? String) ?? "mg"
                if name.isEmpty, let cn = comp?["substanceName"] as? String {
                    name = cn
                    if let d = dose, let cd = (comp?["dose"] as? NSNumber)?.doubleValue { dose = d * cd }
                    u = (comp?["substanceUnit"] as? String) ?? u
                }
                if name.isEmpty, let un = unit?["name"] as? String { name = un; u = (unit?["unit"] as? String) ?? u }
                if name.isEmpty { name = "Inconnu" }
                ings.append(Ingestion(experienceId: expId, substanceName: name,
                                      route: Route.normalize((raw["administrationRoute"] as? String) ?? ""),
                                      dose: dose, doseUnit: u,
                                      color: color(raw["color"]) ?? color(unit?["color"]),
                                      ingestionTime: date(raw["time"]) ?? date(raw["ingestionTime"]) ?? expDate,
                                      notes: (raw["notes"] as? String) ?? ""))
            }
            ings.sort { $0.ingestionTime < $1.ingestionTime }
            let last = shulgin.last?.level
            out.append(Experience(id: expId,
                                  title: title.isEmpty ? L10n.shared.longDate(expDate) : title,
                                  experienceDate: ings.first?.ingestionTime ?? expDate,
                                  notes: notes.joined(separator: "\n\n"),
                                  feeling: feeling(from: last), shulgin: last, shulginLog: shulgin,
                                  timedNotes: timed, ingestions: ings))
        }
        return out
    }

    // MARK: Piru (export natif v1/v2 + ancien format `doseEntries`)

    private static let piruRoutes: [String: String] = [
        "oral": "Orale", "sublingual": "Sublinguale", "buccal": "Buccale", "insufflation": "Insufflée", "inhalation": "Inhalée",
        "intravenous": "Intraveineuse", "intramuscular": "Intramusculaire", "subcutaneous": "Sous-cutanée",
        "transdermal": "Transdermique", "rectal": "Rectale", "smoked": "Fumée", "vaporized": "Vaporisée",
    ]

    private static func piruDose(_ d: [String: Any], expId: String, fallback: Date, colors: [String: String]) -> Ingestion? {
        let name = ((d["displayNameSnapshot"] as? String) ?? (d["productName"] as? String) ?? (d["substance"] as? String) ?? "").trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return nil }
        let routeRaw = ((d["route"] as? String) ?? "oral").lowercased()
        return Ingestion(id: (d["id"] as? String) ?? UUID().uuidString, experienceId: expId, substanceName: name,
                         route: piruRoutes[routeRaw] ?? Route.normalize(routeRaw),
                         dose: (d["amount"] as? NSNumber)?.doubleValue, doseUnit: (d["unit"] as? String) ?? "mg",
                         color: colors[name.lowercased()],
                         ingestionTime: date(d["timestamp"]) ?? fallback, notes: (d["notes"] as? String) ?? (d["note"] as? String) ?? "")
    }

    private static func fromPiru(_ obj: [String: Any]) -> [Experience] {
        var colors: [String: String] = [:]
        for c in (obj["substanceColors"] as? [[String: Any]]) ?? [] {
            if let n = c["substance"] as? String, let h = c["hexColor"] as? String { colors[n.lowercased()] = h.hasPrefix("#") ? h : "#" + h }
        }
        var out: [Experience] = []
        for sRaw in (obj["sessions"] as? [[String: Any]]) ?? [] {
            let id = (sRaw["id"] as? String) ?? UUID().uuidString
            let start = date(sRaw["startDate"]) ?? Date()
            let ings = ((sRaw["doses"] as? [[String: Any]]) ?? []).compactMap { piruDose($0, expId: id, fallback: start, colors: colors) }
                .sorted { $0.ingestionTime < $1.ingestionTime }
            var timed: [TimedNote] = []
            var heart: [HeartPoint] = []
            for n in (sRaw["notes"] as? [[String: Any]]) ?? [] {
                let t = date(n["timestamp"]) ?? start
                if let text = n["text"] as? String, !text.isEmpty { timed.append(TimedNote(time: t, text: text)) }
                if let hr = (n["heartRate"] as? NSNumber)?.intValue, hr > 0 { heart.append(HeartPoint(time: t, bpm: hr)) }
            }
            let title = ((sRaw["title"] as? String) ?? "").trimmingCharacters(in: .whitespaces)
            out.append(Experience(id: id, title: title.isEmpty ? L10n.shared.longDate(start) : title,
                                  experienceDate: ings.first?.ingestionTime ?? start, notes: (sRaw["note"] as? String) ?? "",
                                  heartRate: heart, timedNotes: timed, ingestions: ings))
        }
        // Doses sans session (ou ancien format) : regroupées par tranches de 12 h.
        let loose = ((obj["orphanDoses"] as? [[String: Any]]) ?? []) + ((obj["doseEntries"] as? [[String: Any]]) ?? [])
        var current: Experience?
        for d in loose.sorted(by: { (date($0["timestamp"]) ?? .distantPast) < (date($1["timestamp"]) ?? .distantPast) }) {
            guard let t = date(d["timestamp"]) else { continue }
            if current == nil || t.timeIntervalSince(current!.ingestions.last?.ingestionTime ?? t) > 12 * 3600 {
                if let c = current { out.append(c) }
                current = Experience(title: L10n.shared.longDate(t), experienceDate: t)
            }
            if let ing = piruDose(d, expId: current!.id, fallback: t, colors: colors) { current!.ingestions.append(ing) }
        }
        if let c = current { out.append(c) }
        return out
    }

    private static func generic(_ item: Any) -> Experience? {
        guard let r = item as? [String: Any] else { return nil }
        let ingsRaw = ((r["ingestions"] as? [[String: Any]]) ?? (r["doses"] as? [[String: Any]])) ?? []
        let when = date(r["experienceDate"]) ?? date(r["date"]) ?? date(r["createdAt"]) ?? date(r["sortDate"]) ?? date(ingsRaw.first?["ingestionTime"]) ?? date(ingsRaw.first?["time"])
        let id = (r["id"] as? String).flatMap { $0.count >= 8 ? $0 : nil } ?? UUID().uuidString
        var ings: [Ingestion] = []
        for raw in ingsRaw {
            let name = ((raw["substanceName"] ?? raw["substance"] ?? raw["name"] ?? raw["drug"]) as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
            if name.isEmpty { continue }
            let doseVal: Double? = (raw["dose"] as? NSNumber)?.doubleValue ?? Double((raw["dose"] as? String) ?? "")
            ings.append(Ingestion(id: (raw["id"] as? String).flatMap { $0.count >= 8 ? $0 : nil } ?? UUID().uuidString,
                                  experienceId: id, substanceName: name, slug: raw["slug"] as? String,
                                  route: Route.normalize(((raw["route"] ?? raw["administrationRoute"] ?? raw["roa"]) as? String) ?? ""),
                                  dose: doseVal,
                                  doseUnit: ((raw["doseUnit"] ?? raw["unit"] ?? raw["units"]) as? String) ?? "mg",
                                  color: color(raw["color"]),
                                  ingestionTime: date(raw["ingestionTime"] ?? raw["time"] ?? raw["at"] ?? raw["startedAt"] ?? raw["date"]) ?? when ?? Date(),
                                  notes: ((raw["notes"] ?? raw["note"]) as? String) ?? ""))
        }
        if ings.isEmpty, ((r["title"] as? String) ?? (r["notes"] as? String) ?? "").isEmpty, when == nil { return nil }
        ings.sort { $0.ingestionTime < $1.ingestionTime }
        let d = ings.first?.ingestionTime ?? when ?? Date()
        var e = Experience(id: id,
                           title: ((r["title"] as? String) ?? "").trimmingCharacters(in: .whitespaces),
                           experienceDate: d,
                           notes: ((r["notes"] ?? r["text"] ?? r["body"]) as? String) ?? "",
                           feeling: (r["feeling"] as? NSNumber)?.intValue,
                           shulgin: r["shulgin"] as? String, ingestions: ings)
        if e.title.isEmpty { e.title = L10n.shared.longDate(d) }
        if let hr = r["heartRate"] as? [[String: Any]] {
            e.heartRate = hr.compactMap { h in
                guard let b = (h["bpm"] as? NSNumber)?.intValue else { return nil }
                return HeartPoint(time: date(h["time"]) ?? d, bpm: b)
            }
        }
        if let tn = r["timedNotes"] as? [[String: Any]] {
            e.timedNotes = tn.compactMap { n in
                guard let t = (n["text"] ?? n["note"]) as? String else { return nil }
                return TimedNote(time: date(n["time"]) ?? d, text: t)
            }
        }
        if let sl = r["shulginLog"] as? [[String: Any]] {
            e.shulginLog = sl.compactMap { n in
                guard let l = n["level"] as? String else { return nil }
                return ShulginPoint(time: date(n["time"]) ?? d, level: l)
            }
        }
        return e
    }
}

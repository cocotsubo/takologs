import Foundation

// MARK: - Dates ISO (compatibles avec le journal du site web)

enum ISO {
    private static let frac: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let plain = ISO8601DateFormatter()
    private static let dayFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    private static let localFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return f
    }()

    static func parse(_ s: String) -> Date? {
        if s.isEmpty { return nil }
        if let d = fastParse(s) { return d }
        if let d = frac.date(from: s) { return d }
        if let d = plain.date(from: s) { return d }
        if let d = localFmt.date(from: String(s.prefix(16))), s.count >= 16 { return d }
        if let d = dayFmt.date(from: String(s.prefix(10))) { return d }
        if let n = Double(s) { return Date(timeIntervalSince1970: n > 1e11 ? n / 1000 : n) }
        return nil
    }
    static func string(_ d: Date) -> String { fastString(d) }

    // Passe 12 : le journal contient des milliers de dates ; ISO8601DateFormatter coûte ~20 fois plus cher que ce calcul direct.

    /// « 2026-12-13T19:04:05.123Z » (UTC), même format que le site.
    static func fastString(_ d: Date) -> String {
        let ms = Int64((d.timeIntervalSince1970 * 1000).rounded())
        let dayMs: Int64 = 86_400_000
        var days = ms / dayMs, rest = ms % dayMs
        if rest < 0 { rest += dayMs; days -= 1 }
        // Jour civil (algorithme de Howard Hinnant).
        let z = days + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let day = doy - (153 * mp + 2) / 5 + 1
        let month = mp < 10 ? mp + 3 : mp - 9
        let year = yoe + era * 400 + (month <= 2 ? 1 : 0)
        guard year >= 0, year <= 9999 else { return frac.string(from: d) }
        var b = [UInt8](); b.reserveCapacity(24)
        func put(_ v: Int64, _ n: Int) {
            var div: Int64 = 1
            for _ in 1..<n { div *= 10 }
            while div > 0 { b.append(UInt8(48 + (v / div) % 10)); div /= 10 }
        }
        put(year, 4); b.append(45); put(month, 2); b.append(45); put(day, 2); b.append(84)
        put(rest / 3_600_000, 2); b.append(58); put(rest / 60_000 % 60, 2); b.append(58); put(rest / 1000 % 60, 2)
        b.append(46); put(rest % 1000, 3); b.append(90)
        return String(decoding: b, as: UTF8.self)
    }

    /// Lit uniquement « yyyy-MM-ddTHH:mm:ss[.fff](Z|±HH:mm) » ; toute autre forme passe par les formateurs classiques.
    private static func fastParse(_ s: String) -> Date? {
        let u = Array(s.utf8)
        let n = u.count
        guard n >= 20, n <= 35, u[4] == 45, u[7] == 45, u[10] == 84, u[13] == 58, u[16] == 58 else { return nil }
        func num(_ i: Int, _ len: Int) -> Int? {
            guard i + len <= n else { return nil }
            var v = 0
            for k in i..<(i + len) { let c = u[k]; guard c >= 48, c <= 57 else { return nil }; v = v * 10 + Int(c - 48) }
            return v
        }
        guard let y = num(0, 4), let mo = num(5, 2), let d = num(8, 2), let h = num(11, 2), let mi = num(14, 2), let sec = num(17, 2),
              (1...12).contains(mo), h < 24, mi < 60, sec < 60 else { return nil }
        let leap = (y % 4 == 0 && y % 100 != 0) || y % 400 == 0
        let lengths = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        guard d >= 1, d <= lengths[mo - 1] else { return nil }
        var i = 19
        var fraction = 0.0
        if u[i] == 46 {
            i += 1
            var scale = 0.1
            let first = i
            while i < n, u[i] >= 48, u[i] <= 57 { fraction += Double(u[i] - 48) * scale; scale /= 10; i += 1 }
            guard i > first else { return nil }
        }
        guard i < n else { return nil }
        var offset = 0
        if u[i] == 90 { guard i == n - 1 else { return nil } }
        else if u[i] == 43 || u[i] == 45 {
            guard n == i + 6, u[i + 3] == 58, let oh = num(i + 1, 2), let om = num(i + 4, 2) else { return nil }
            offset = (oh * 3600 + om * 60) * (u[i] == 43 ? 1 : -1)
        } else { return nil }
        let yy = mo <= 2 ? y - 1 : y
        let era = yy / 400
        let yoe = yy - era * 400
        let doy = (153 * (mo > 2 ? mo - 3 : mo + 9) + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        let days = era * 146_097 + doe - 719_468
        return Date(timeIntervalSince1970: Double(days * 86_400 + h * 3600 + mi * 60 + sec - offset) + fraction)
    }
    static func day(_ d: Date) -> String { dayFmt.string(from: d) }
    static func dayDate(_ s: String) -> Date? { dayFmt.date(from: String(s.prefix(10))) }
}

// MARK: - JSON souple (pour conserver les champs inconnus du site : médias, pistes…)

enum JSONValue: Codable, Hashable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([JSONValue].self) { self = .array(a) }
        else if let o = try? c.decode([String: JSONValue].self) { self = .object(o) }
        else { self = .null }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let b): try c.encode(b)
        case .number(let n): try c.encode(n)
        case .string(let s): try c.encode(s)
        case .array(let a): try c.encode(a)
        case .object(let o): try c.encode(o)
        }
    }

    var stringValue: String? { if case .string(let s) = self { return s }; return nil }
    var doubleValue: Double? {
        switch self {
        case .number(let n): return n
        case .string(let s): return Double(s)
        default: return nil
        }
    }
    subscript(key: String) -> JSONValue? {
        if case .object(let o) = self { return o[key] }
        return nil
    }
}

extension KeyedDecodingContainer {
    /// Décode un nombre même s'il est stocké sous forme de chaîne.
    func lenientDouble(_ key: Key) -> Double? {
        if let d = try? decodeIfPresent(Double.self, forKey: key) { return d }
        if let s = try? decodeIfPresent(String.self, forKey: key) {
            return Double(s.replacingOccurrences(of: ",", with: "."))
        }
        return nil
    }
    func lenientInt(_ key: Key) -> Int? {
        if let d = lenientDouble(key) { return Int(d.rounded()) }
        return nil
    }
    func lenientDate(_ key: Key) -> Date? {
        if let s = try? decodeIfPresent(String.self, forKey: key) { return ISO.parse(s) }
        if let n = try? decodeIfPresent(Double.self, forKey: key) {
            return Date(timeIntervalSince1970: n > 1e11 ? n / 1000 : n)
        }
        return nil
    }
}

// MARK: - Journal : prises, expériences, tolérance

struct Ingestion: Codable, Identifiable, Hashable {
    var id: String
    var experienceId: String?
    var substanceName: String
    var slug: String?
    var route: String
    var dose: Double?
    var doseUnit: String
    var color: String?
    var ingestionTime: Date
    var notes: String
    /// 60.0 : fin de la prise quand elle s'étale (ex. un verre de 21 h à 21 h 30) ; nil = prise ponctuelle.
    var endTime: Date? = nil

    init(id: String = UUID().uuidString, experienceId: String? = nil, substanceName: String, slug: String? = nil,
         route: String = "Orale", dose: Double? = nil, doseUnit: String = "mg", color: String? = nil,
         ingestionTime: Date = Date(), notes: String = "", endTime: Date? = nil) {
        self.id = id
        self.experienceId = experienceId
        self.substanceName = substanceName
        self.slug = slug
        self.route = route
        self.dose = dose
        self.doseUnit = doseUnit
        self.color = color
        self.ingestionTime = ingestionTime
        self.notes = notes
        self.endTime = endTime
    }

    enum CodingKeys: String, CodingKey {
        case id, experienceId, substanceName, slug, route, dose, doseUnit, color, ingestionTime, notes, endTime
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? c.lenientDouble(.id).map { String(Int64($0)) } ?? UUID().uuidString
        experienceId = try? c.decodeIfPresent(String.self, forKey: .experienceId)
        substanceName = (try? c.decodeIfPresent(String.self, forKey: .substanceName)) ?? ""
        slug = try? c.decodeIfPresent(String.self, forKey: .slug)
        route = (try? c.decodeIfPresent(String.self, forKey: .route)) ?? "Orale"
        dose = c.lenientDouble(.dose)
        doseUnit = (try? c.decodeIfPresent(String.self, forKey: .doseUnit)) ?? "mg"
        color = try? c.decodeIfPresent(String.self, forKey: .color)
        ingestionTime = c.lenientDate(.ingestionTime) ?? Date()
        notes = (try? c.decodeIfPresent(String.self, forKey: .notes)) ?? ""
        if let e = c.lenientDate(.endTime), e > ingestionTime { endTime = e }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encodeIfPresent(experienceId, forKey: .experienceId)
        try c.encode(substanceName, forKey: .substanceName)
        try c.encodeIfPresent(slug, forKey: .slug)
        try c.encode(route, forKey: .route)
        try c.encodeIfPresent(dose, forKey: .dose)
        try c.encode(doseUnit, forKey: .doseUnit)
        try c.encodeIfPresent(color, forKey: .color)
        try c.encode(ISO.string(ingestionTime), forKey: .ingestionTime)
        try c.encode(notes, forKey: .notes)
        if let endTime { try c.encode(ISO.string(endTime), forKey: .endTime) }
    }
}

struct HeartPoint: Codable, Hashable, Identifiable {
    var id: String { "\(time.timeIntervalSince1970)-\(bpm)" }
    var time: Date
    var bpm: Int

    enum CodingKeys: String, CodingKey { case time, bpm }
    init(time: Date, bpm: Int) { self.time = time; self.bpm = bpm }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        time = c.lenientDate(.time) ?? Date()
        bpm = c.lenientInt(.bpm) ?? 0
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(ISO.string(time), forKey: .time)
        try c.encode(bpm, forKey: .bpm)
    }
}

/// Lot 04 : pièce jointe d'une note (photo, enregistrement vocal ou fichier), stockée sur l'iPhone.
struct NoteAttachment: Codable, Hashable, Identifiable {
    enum Kind: String, Codable { case photo, audio, file }
    var id: String = UUID().uuidString
    var kind: Kind
    /// Nom du fichier dans le dossier NoteMedia de l'app.
    var fileName: String
    /// Nom d'origine (fichiers joints).
    var originalName: String = ""
}

struct TimedNote: Codable, Hashable, Identifiable {
    var id: String
    var time: Date
    var text: String
    var attachments: [NoteAttachment] = []
    /// 51.5 : note enrichie — titre, texte mis en forme (RTF : gras, souligné, tailles, couleurs) et couleur de fond.
    var title: String = ""
    var rich: Data?
    var background: String?
    /// 51.9.1 : thème de note repris d'un thème de l'app (dégradé + encre).
    var theme: String?

    enum CodingKeys: String, CodingKey { case id, time, text, note, attachments, title, rich, background, theme }
    init(id: String = UUID().uuidString, time: Date = Date(), text: String) {
        self.id = id; self.time = time; self.text = text
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString
        time = c.lenientDate(.time) ?? Date()
        text = (try? c.decodeIfPresent(String.self, forKey: .text)) ?? (try? c.decodeIfPresent(String.self, forKey: .note)) ?? ""
        attachments = (try? c.decodeIfPresent([NoteAttachment].self, forKey: .attachments)) ?? []
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        rich = (try? c.decodeIfPresent(Data.self, forKey: .rich)) ?? nil
        background = (try? c.decodeIfPresent(String.self, forKey: .background)) ?? nil
        theme = (try? c.decodeIfPresent(String.self, forKey: .theme)) ?? nil
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(ISO.string(time), forKey: .time)
        try c.encode(text, forKey: .text)
        if !attachments.isEmpty { try c.encode(attachments, forKey: .attachments) }
        if !title.isEmpty { try c.encode(title, forKey: .title) }
        if let rich { try c.encode(rich, forKey: .rich) }
        if let background { try c.encode(background, forKey: .background) }
        if let theme { try c.encode(theme, forKey: .theme) }
    }
}

struct ShulginPoint: Codable, Hashable, Identifiable {
    var id: String { "\(time.timeIntervalSince1970)-\(level)" }
    var time: Date
    var level: String

    enum CodingKeys: String, CodingKey { case time, level }
    init(time: Date, level: String) { self.time = time; self.level = level }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        time = c.lenientDate(.time) ?? Date()
        level = (try? c.decodeIfPresent(String.self, forKey: .level)) ?? ""
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(ISO.string(time), forKey: .time)
        try c.encode(level, forKey: .level)
    }
}

/// Prise supprimée, gardée dans sa session : sans cette trace, la synchro reprendrait la prise d'une copie plus ancienne.
/// Même format que l'app Android et le serveur : `deletedIngestions: [{ "id", "at" }]`.
struct DeletedIngestion: Codable, Hashable {
    var id: String
    var at: Date?

    enum CodingKeys: String, CodingKey { case id, at }
    init(id: String, at: Date?) { self.id = id; self.at = at }
    /// Lecture souple : objet `{id, at}` ou simple id.
    init(from decoder: Decoder) throws {
        if let raw = try? decoder.singleValueContainer().decode(String.self) { id = raw; return }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? c.lenientDouble(.id).map { String(Int64($0)) } ?? ""
        at = c.lenientDate(.at)
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        if let at { try c.encode(ISO.string(at), forKey: .at) }
    }
}

struct Experience: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var experienceDate: Date
    var notes: String
    var feeling: Int?
    var shulgin: String?
    var shulginLog: [ShulginPoint]
    var media: [JSONValue]
    var tracks: [JSONValue]
    var heartRate: [HeartPoint]
    var timedNotes: [TimedNote]
    var ingestions: [Ingestion]
    /// Lot 03 : session mise en favori.
    var favorite: Bool = false
    /// Lot 03 : lieu de la session (texte libre, jamais géolocalisé automatiquement).
    var location: String = ""
    /// Lot 03 : « empty » (ventre vide), « full » (ventre plein) ou nil (non renseigné).
    var stomach: String? = nil
    /// Synchronisation : date de dernière modification sur cet appareil (nil pour les anciennes données).
    var modifiedAt: Date? = nil
    /// Lot 09 : compte rendu structuré (clé de section → texte).
    var report: [String: String] = [:]
    /// Prises supprimées de cette session (voir `DeletedIngestion`).
    var deletedIngestions: [DeletedIngestion] = []

    init(id: String = UUID().uuidString, title: String = "", experienceDate: Date = Date(), notes: String = "",
         feeling: Int? = nil, shulgin: String? = nil, shulginLog: [ShulginPoint] = [], media: [JSONValue] = [],
         tracks: [JSONValue] = [], heartRate: [HeartPoint] = [], timedNotes: [TimedNote] = [], ingestions: [Ingestion] = []) {
        self.id = id
        self.title = title
        self.experienceDate = experienceDate
        self.notes = notes
        self.feeling = feeling
        self.shulgin = shulgin
        self.shulginLog = shulginLog
        self.media = media
        self.tracks = tracks
        self.heartRate = heartRate
        self.timedNotes = timedNotes
        self.ingestions = ingestions
    }

    enum CodingKeys: String, CodingKey {
        case id, title, experienceDate, notes, feeling, shulgin, shulginLog, media, tracks, heartRate, timedNotes, ingestions
        case favorite, location, stomach, modifiedAt, report, deletedIngestions
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? c.lenientDouble(.id).map { String(Int64($0)) } ?? UUID().uuidString
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        experienceDate = c.lenientDate(.experienceDate) ?? Date()
        notes = (try? c.decodeIfPresent(String.self, forKey: .notes)) ?? ""
        feeling = c.lenientInt(.feeling)
        shulgin = try? c.decodeIfPresent(String.self, forKey: .shulgin)
        shulginLog = (try? c.decodeIfPresent([ShulginPoint].self, forKey: .shulginLog)) ?? []
        media = (try? c.decodeIfPresent([JSONValue].self, forKey: .media)) ?? []
        tracks = (try? c.decodeIfPresent([JSONValue].self, forKey: .tracks)) ?? []
        heartRate = (try? c.decodeIfPresent([HeartPoint].self, forKey: .heartRate)) ?? []
        timedNotes = (try? c.decodeIfPresent([TimedNote].self, forKey: .timedNotes)) ?? []
        ingestions = (try? c.decodeIfPresent([Ingestion].self, forKey: .ingestions)) ?? []
        favorite = (try? c.decodeIfPresent(Bool.self, forKey: .favorite)) ?? false
        location = (try? c.decodeIfPresent(String.self, forKey: .location)) ?? ""
        stomach = try? c.decodeIfPresent(String.self, forKey: .stomach)
        modifiedAt = c.lenientDate(.modifiedAt)
        report = (try? c.decodeIfPresent([String: String].self, forKey: .report)) ?? [:]
        deletedIngestions = ((try? c.decodeIfPresent([DeletedIngestion].self, forKey: .deletedIngestions)) ?? []).filter { !$0.id.isEmpty }
        for i in ingestions.indices { ingestions[i].experienceId = id }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encode(ISO.string(experienceDate), forKey: .experienceDate)
        try c.encode(notes, forKey: .notes)
        try c.encodeIfPresent(feeling, forKey: .feeling)
        try c.encodeIfPresent(shulgin, forKey: .shulgin)
        try c.encode(shulginLog, forKey: .shulginLog)
        try c.encode(media, forKey: .media)
        try c.encode(tracks, forKey: .tracks)
        try c.encode(heartRate, forKey: .heartRate)
        try c.encode(timedNotes, forKey: .timedNotes)
        try c.encode(ingestions, forKey: .ingestions)
        if favorite { try c.encode(true, forKey: .favorite) }
        if !location.isEmpty { try c.encode(location, forKey: .location) }
        try c.encodeIfPresent(stomach, forKey: .stomach)
        if let modifiedAt { try c.encode(ISO.string(modifiedAt), forKey: .modifiedAt) }
        if !report.isEmpty { try c.encode(report, forKey: .report) }
        if !deletedIngestions.isEmpty { try c.encode(deletedIngestions, forKey: .deletedIngestions) }
    }

    var sortedIngestions: [Ingestion] { ingestions.sorted { $0.ingestionTime < $1.ingestionTime } }

    /// Retire une prise et garde la trace de sa suppression.
    mutating func removeIngestion(id: String, at date: Date) {
        deletedIngestions.removeAll { $0.id == id }
        deletedIngestions.append(DeletedIngestion(id: id, at: date))
        ingestions.removeAll { $0.id == id }
    }

    /// Ajoute les suppressions d'une autre version de la session, puis retire toutes les prises supprimées.
    func withDeletions(of other: Experience? = nil) -> Experience {
        var gone = deletedIngestions
        for d in other?.deletedIngestions ?? [] {
            if let i = gone.firstIndex(where: { $0.id == d.id }) {
                if (d.at ?? .distantPast) > (gone[i].at ?? .distantPast) { gone[i] = d }
            } else { gone.append(d) }
        }
        guard !gone.isEmpty else { return self }
        let ids = Set(gone.map(\.id))
        var e = self
        e.deletedIngestions = gone
        e.ingestions.removeAll { ids.contains($0.id) }
        return e
    }
}

struct ToleranceEntry: Codable, Identifiable, Hashable {
    var id: String
    var substanceName: String
    var lastTakenDate: String      // yyyy-MM-dd
    var resetDays: Int

    init(id: String = UUID().uuidString, substanceName: String, lastTakenDate: String, resetDays: Int = 14) {
        self.id = id; self.substanceName = substanceName; self.lastTakenDate = lastTakenDate; self.resetDays = resetDays
    }
    enum CodingKeys: String, CodingKey { case id, substanceName, lastTakenDate, resetDays }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString
        substanceName = (try? c.decodeIfPresent(String.self, forKey: .substanceName)) ?? ""
        let raw = (try? c.decodeIfPresent(String.self, forKey: .lastTakenDate)) ?? ""
        lastTakenDate = raw.isEmpty ? ISO.day(Date()) : String(raw.prefix(10))
        resetDays = c.lenientInt(.resetDays) ?? 14
    }
}

/// Contenu complet du journal (même forme que le blob `journal` du serveur et que le site).
struct JournalDB: Codable, Hashable {
    var experiences: [Experience] = []
    var tolerance: [ToleranceEntry] = []
    /// Synchronisation : ids des sessions supprimées (sinon le serveur les renvoyait à la synchro suivante).
    var deleted: [String] = []

    init() {}
    enum CodingKeys: String, CodingKey { case experiences, tolerance, deleted }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        experiences = (try? c.decodeIfPresent([Experience].self, forKey: .experiences)) ?? []
        tolerance = (try? c.decodeIfPresent([ToleranceEntry].self, forKey: .tolerance)) ?? []
        deleted = (try? c.decodeIfPresent([String].self, forKey: .deleted)) ?? []
    }

    /// Fusionne un autre journal (serveur, sauvegarde), session par session.
    /// - Les suppressions des deux côtés sont respectées : sessions (`deleted`) et prises (`deletedIngestions`).
    /// - Pour une même session, la version modifiée le plus récemment gagne ; une session modifiée ici depuis la dernière
    ///   synchronisation n'est plus écrasée par l'ancienne copie du serveur (modifications hors ligne perdues avant).
    mutating func merge(_ other: JournalDB, lastSync: Date?) {
        let gone = Set(deleted).union(other.deleted)
        var byId = Dictionary(experiences.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for r in other.experiences {
            guard let l = byId[r.id] else { byId[r.id] = r.withDeletions(); continue }
            let lm = l.modifiedAt ?? .distantPast, rm = r.modifiedAt ?? .distantPast
            // Modifiée ici depuis la dernière synchro et au moins aussi récente : on garde la version locale.
            let keepLocal = rm <= lm && lm > (lastSync ?? .distantPast)
            byId[r.id] = keepLocal ? l.withDeletions(of: r) : r.withDeletions(of: l)
        }
        for id in gone { byId.removeValue(forKey: id) }
        deleted = Array(gone)
        experiences = Array(byId.values)
    }
}

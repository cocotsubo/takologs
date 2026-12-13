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
        if let d = frac.date(from: s) { return d }
        if let d = plain.date(from: s) { return d }
        if let d = localFmt.date(from: String(s.prefix(16))), s.count >= 16 { return d }
        if let d = dayFmt.date(from: String(s.prefix(10))) { return d }
        if let n = Double(s) { return Date(timeIntervalSince1970: n > 1e11 ? n / 1000 : n) }
        return nil
    }
    static func string(_ d: Date) -> String { frac.string(from: d) }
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

    init(id: String = UUID().uuidString, experienceId: String? = nil, substanceName: String, slug: String? = nil,
         route: String = "Orale", dose: Double? = nil, doseUnit: String = "mg", color: String? = nil,
         ingestionTime: Date = Date(), notes: String = "") {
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
    }

    enum CodingKeys: String, CodingKey {
        case id, experienceId, substanceName, slug, route, dose, doseUnit, color, ingestionTime, notes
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

    enum CodingKeys: String, CodingKey { case id, time, text, note, attachments }
    init(id: String = UUID().uuidString, time: Date = Date(), text: String) {
        self.id = id; self.time = time; self.text = text
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString
        time = c.lenientDate(.time) ?? Date()
        text = (try? c.decodeIfPresent(String.self, forKey: .text)) ?? (try? c.decodeIfPresent(String.self, forKey: .note)) ?? ""
        attachments = (try? c.decodeIfPresent([NoteAttachment].self, forKey: .attachments)) ?? []
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(ISO.string(time), forKey: .time)
        try c.encode(text, forKey: .text)
        if !attachments.isEmpty { try c.encode(attachments, forKey: .attachments) }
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
        case favorite, location, stomach, modifiedAt, report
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
    }

    var sortedIngestions: [Ingestion] { ingestions.sorted { $0.ingestionTime < $1.ingestionTime } }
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
}

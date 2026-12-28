import Foundation
import UniformTypeIdentifiers

// Документы на услуги (сайт 1.144.0, lib/service-docs.js): лицензия — у человека, одна на вид услуги.

/// Проверенные документы человека — покупателю: плашки «Проверен» и «Документы проверены».
struct UserDocs: Codable, Hashable {
    struct Item: Codable, Hashable, Identifiable {
        let kind: String
        let title: String
        let doc: String
        let number: String
        let holder: String
        let registry: String?
        let url: String?
        let at: Double?
        /// false — не лицензия, а аттестация, аккредитация или запись в реестре (сайт 1.145.0).
        var lic: Bool? = nil
        /// Свои слова плашки: «Есть в реестре» у гостиниц.
        var badge: [String]? = nil
        var id: String { kind }
        var words: (String, String) {
            if let b = badge, b.count == 2 { return (b[0], b[1]) }
            return ("Проверен", lic == false ? "Документ на эту услугу" : "Лицензия на эту услугу")
        }
    }
    /// «3 лицензии» или «3 документа», если среди них не только лицензии.
    func count(_ n: Int) -> String {
        list.allSatisfy { $0.lic != false } ? "\(n) \(Fmt.plural(n, "лицензия", "лицензии", "лицензий"))" : "\(n) \(Fmt.plural(n, "документ", "документа", "документов"))"
    }
    let list: [Item]
    /// «ИП подтверждён» / «Компания подтверждена», пусто — не подтверждали.
    let biz: String?
    let email: Bool?
}

/// В объявлении: вид проверенного документа и предупреждение, которого требует закон.
struct ListingDoc: Codable, Hashable {
    /// Запись в реестре, которую закон велит показывать в объявлении (гиды, гостиницы).
    struct Entry: Codable, Hashable { let text: String; let url: String? }
    let kind: String
    let warning: String?
    var entry: Entry? = nil
}

struct DocRule: Codable, Hashable, Identifiable {
    let id: String
    let title: String
    let doc: String
    let law: String?
    let registry: String?
    let url: String?
    let without: String?
    /// Нужна ссылка на запись в реестре.
    var link: Bool? = nil
    /// «лицензия на медицинскую деятельность» — в середине фразы.
    var low: String { doc.prefix(1).lowercased() + doc.dropFirst() }
}

struct ServiceDoc: Codable, Hashable {
    struct File: Codable, Hashable, Identifiable { let id: Int; let name: String?; let mime: String?; let size: Int? }
    let id: Int?
    let kind: String
    let number: String?
    let holder: String?
    var link: String? = nil
    /// "" — не указан, pending, verified, rejected
    let status: String
    let note: String?
    let decidedAt: Double?
    let files: [File]?

    /// Указывать (снова) нужно: ещё не указан или не подошёл.
    var open: Bool { !["pending", "verified"].contains(status) }
    var label: String { ["pending": "На проверке", "verified": "Проверен", "rejected": "Не подошёл"][status] ?? "Не указан" }
}

/// Какой документ нужен объявлению и что с ним.
struct DocNeed: Codable, Hashable {
    let rule: DocRule
    let words: [String]?
    /// "" — по словам, moderator — запросил модератор, waived — не нужен.
    let by: String?
    /// Зависит от подробностей: автора не держим, решает модератор.
    var soft: Bool? = nil
    /// Лицензию выдают только ИП и компаниям, а статус не указан.
    var odd: Bool? = nil
    let doc: ServiceDoc
    var waits: Bool { by != "waived" && doc.status != "verified" }
}

struct MyServiceDocs: Codable { let rules: [DocRule]; let docs: [ServiceDoc] }
struct DocCheckResult: Codable { let need: DocNeed? }

/// Поля документа: номер, на кого выдан, файлы. Файлы уходят на сервер сразу, номер — вместе с объявлением или кнопкой.
struct DocForm: Equatable {
    var need: DocNeed?
    var number = ""
    var holder = ""
    var link = ""
    var files: [ServiceDoc.File] = []

    mutating func take(_ n: DocNeed?) {
        // Слова поменялись, а документ тот же — введённое не теряем.
        if let n, n.rule.id != need?.rule.id || n.doc.status != need?.doc.status { fill(n.doc) }
        need = n
    }
    mutating func fill(_ d: ServiceDoc?) { number = d?.number ?? ""; holder = d?.holder ?? ""; link = d?.link ?? ""; files = d?.files ?? [] }

    var empty: Bool { number.isEmpty && holder.isEmpty && link.isEmpty }
    func fieldsProblem(_ rule: DocRule?) -> String? {
        if number.count < 3 || !number.contains(where: \.isNumber) { return "Укажите номер документа — как в реестре" }
        if holder.count < 3 { return "Укажите, на кого выдан документ: ИП или организация" }
        if rule?.link == true, !link.hasPrefix("https://") { return "Вставьте ссылку на запись в реестре: она начинается с https://" }
        return nil
    }
    /// Отправить без документа можно, только если решает модератор.
    var skips: Bool { need?.soft == true && empty }
    var problem: String? { need?.doc.open == true && !skips ? fieldsProblem(need?.rule) : nil }
}

enum DocAPI {
    private struct Files: Decodable { let files: [ServiceDoc.File] }
    static let types: [UTType] = [.pdf, .jpeg, .png, .webP]

    static func save(_ kind: String, _ f: DocForm) async throws {
        let _: JSONValue = try await API.shared.send("PUT", "/api/me/service-docs/\(kind)", body: ["number": f.number, "holder": f.holder, "link": f.link])
    }
    /// Файл с телефона → data:…;base64 для сервера.
    static func dataURL(_ url: URL) throws -> String {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        let mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        return "data:\(mime);base64,\(try Data(contentsOf: url).base64EncodedString())"
    }
    static func upload(_ kind: String, _ url: URL) async throws -> [ServiceDoc.File] {
        let r: Files = try await API.shared.post("/api/me/service-docs/\(kind)/file", ["name": url.lastPathComponent, "data": try dataURL(url)])
        return r.files
    }
    /// Файл автора — модератору, чтобы посмотреть.
    static func adminFile(_ f: ServiceDoc.File) async throws -> URL {
        let data = try await API.shared.data("/api/admin/service-files/\(f.id)")
        let ext = ["application/pdf": "pdf", "image/png": "png", "image/webp": "webp"][f.mime ?? ""] ?? "jpg"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("service-doc-\(f.id).\(ext)")
        try data.write(to: url, options: .atomic)
        return url
    }
    static func remove(_ id: Int) async throws -> [ServiceDoc.File] {
        let r: Files = try await API.shared.send("DELETE", "/api/me/service-files/\(id)", body: Optional<[String: String]>.none)
        return r.files
    }
}

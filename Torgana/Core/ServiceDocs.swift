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
        var id: String { kind }
    }
    let list: [Item]
    /// «ИП подтверждён» / «Компания подтверждена», пусто — не подтверждали.
    let biz: String?
    let email: Bool?
}

/// В объявлении: вид проверенного документа и предупреждение, которого требует закон.
struct ListingDoc: Codable, Hashable { let kind: String; let warning: String? }

struct DocRule: Codable, Hashable, Identifiable {
    let id: String
    let title: String
    let doc: String
    let law: String?
    let registry: String?
    let url: String?
    let without: String?
    /// «лицензия на медицинскую деятельность» — в середине фразы.
    var low: String { doc.prefix(1).lowercased() + doc.dropFirst() }
}

struct ServiceDoc: Codable, Hashable {
    struct File: Codable, Hashable, Identifiable { let id: Int; let name: String?; let mime: String?; let size: Int? }
    let id: Int?
    let kind: String
    let number: String?
    let holder: String?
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
    var files: [ServiceDoc.File] = []

    mutating func take(_ n: DocNeed?) {
        // Слова поменялись, а документ тот же — введённое не теряем.
        if let n, n.rule.id != need?.rule.id || n.doc.status != need?.doc.status { fill(n.doc) }
        need = n
    }
    mutating func fill(_ d: ServiceDoc?) { number = d?.number ?? ""; holder = d?.holder ?? ""; files = d?.files ?? [] }

    var fieldsProblem: String? {
        if number.count < 3 || !number.contains(where: \.isNumber) { return "Укажите номер документа — как в реестре" }
        if holder.count < 3 { return "Укажите, на кого выдан документ: ИП или организация" }
        return nil
    }
    var problem: String? { need?.doc.open == true ? fieldsProblem : nil }
}

enum DocAPI {
    private struct Files: Decodable { let files: [ServiceDoc.File] }
    static let types: [UTType] = [.pdf, .jpeg, .png, .webP]

    static func save(_ kind: String, _ f: DocForm) async throws {
        let _: JSONValue = try await API.shared.send("PUT", "/api/me/service-docs/\(kind)", body: ["number": f.number, "holder": f.holder])
    }
    static func upload(_ kind: String, _ url: URL) async throws -> [ServiceDoc.File] {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        let r: Files = try await API.shared.post("/api/me/service-docs/\(kind)/file", ["name": url.lastPathComponent, "data": "data:\(mime);base64,\(data.base64EncodedString())"])
        return r.files
    }
    static func remove(_ id: Int) async throws -> [ServiceDoc.File] {
        let r: Files = try await API.shared.send("DELETE", "/api/me/service-files/\(id)", body: Optional<[String: String]>.none)
        return r.files
    }
}

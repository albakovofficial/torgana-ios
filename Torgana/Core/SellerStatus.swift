import Foundation

// Кто продаёт (сайт 1.146.0, lib/seller-status.js): частное лицо, самозанятый, ИП, компания. Слова плашки и окна присылает сервер.
struct SellerStatus: Codable, Hashable {
    /// priv, self, ip, org
    let kind: String
    let title: String
    let sub: String
    /// Статус проверен: синяя медаль с узором; частное лицо — спокойная строка.
    let ok: Bool
    let facts: [[String]]
    let tip: String?
    let foot: String?
    let url: String?

    var seal: Seal { Seal(rawValue: kind) ?? .org }
    var steps: [(String, String)] { facts.map { ($0.first ?? "", $0.count > 1 ? $0[1] : "") } }
}

/// Заявка на статус — самому продавцу и модератору (users.biz_*).
struct BizCheck: Codable, Hashable {
    /// Ответ налоговой о самозанятом: yes, down, "" — ещё ждём.
    struct Npd: Codable, Hashable { let state: String; let at: Double?; let error: String? }
    let status: String
    let kind: String?
    let name: String?
    let inn: String?
    let ogrn: String?
    let note: String?
    let at: Double?
    /// «Самозанятый», «ИП», «ООО»
    var title: String? = nil
    var fullName: String? = nil
    var npd: Npd? = nil
    var files: [ServiceDoc.File]? = nil
    /// Прошёл год: модератор сверяет ИП или компанию ещё раз.
    var recheck: Bool? = nil

    var selfEmployed: Bool { kind == "self" }
    /// ИП или компания, отправленные на проверку или проверенные: им доступна галочка бренда.
    var registered: Bool { !selfEmployed && ["pending", "verified"].contains(status) }
}

@MainActor enum StatusAPI {
    private struct Reply: Decodable { let business: BizCheck? }
    private struct SelfBody: Encodable { struct File: Encodable { let name: String; let data: String }; let name: String; let inn: String; let file: File? }

    static func send(kind: String, name: String, inn: String, ogrn: String, file: URL?) async throws -> BizCheck? {
        let r: Reply
        if kind == "self" {
            r = try await API.shared.post("/api/me/business/self", SelfBody(name: name, inn: inn, file: try file.map { SelfBody.File(name: $0.lastPathComponent, data: try DocAPI.dataURL($0)) }))
        } else {
            r = try await API.shared.post("/api/me/business", ["name": name, "inn": inn, "ogrn": ogrn])
        }
        await refresh()
        return r.business
    }
    static func drop() async throws {
        let _: JSONValue = try await API.shared.send("DELETE", "/api/me/business", body: Optional<[String: String]>.none)
        await refresh()
    }
    private static func refresh() async { await AppState.shared.refreshMe(); if BizStore.shared.hub != nil { await BizStore.shared.load() } }
}

import SwiftUI
import QuickLook

// Модерация: документ на услугу — у объявления и в карточке человека (сайт 1.144.0, admin-docs.js).
struct AdminReasonTexts: Decodable {
    struct Fix: Decodable { let label: String; let text: String }
    struct Doc: Decodable { let id: String; let title: String; let text: String }
    let fix: [Fix]
    let docs: [Doc]
    static func load() async throws -> AdminReasonTexts { try await API.shared.get("/api/admin/reason-texts") }
}

struct AdminUserDoc: Decodable, Identifiable {
    let doc: ServiceDoc
    let rule: DocRule
    var id: String { doc.kind }
    private enum K: String, CodingKey { case rule }
    init(from d: Decoder) throws { doc = try ServiceDoc(from: d); rule = try d.container(keyedBy: K.self).decode(DocRule.self, forKey: .rule) }
}

struct AdminDocCard: View {
    let rule: DocRule
    let doc: ServiceDoc
    /// Объявление, которому нужен документ; nil — карточка человека.
    var listing: Int?
    var need: DocNeed?
    @Binding var ask: ReasonAsk?
    var reload: @MainActor () async -> Void
    @Environment(\.openURL) private var openURL
    @State private var file: URL?

    var body: some View {
        let waived = need?.by == "waived"
        AdminTrustCard(title: listing == nil ? rule.title : "Документ на услугу: \(rule.title.lowercased())", state: waived ? "Не нужен" : need?.soft == true && doc.id == nil ? "Решите: нужен или нет" : doc.label,
                       tone: waived ? T.muted : doc.status == "verified" ? T.good : doc.status == "pending" ? T.warn : T.danger) {
            if !waived {
                if let w = need?.words, !w.isEmpty { fact("Слова", w.joined(separator: ", ")) }
                fact("Нужен", rule.doc)
                if let n = doc.number, !n.isEmpty { fact("Номер", "№ \(n)"); fact("Выдан", doc.holder ?? "") }
                if let n = doc.note, !n.isEmpty { fact("Не так", n) }
                if let l = rule.law { Text(l).font(.on(13)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
                FlowLayout(spacing: 8) {
                    ForEach(doc.files ?? []) { f in AdminSmallButton(title: f.name ?? "Файл", icon: "doc.text") { Task { await open(f) } } }
                    if let u = rule.url.flatMap({ $0.isEmpty ? nil : URL(string: $0) }) { AdminSmallButton(title: "Реестр", icon: "magnifyingglass") { openURL(u) } }
                    if let u = doc.link.flatMap({ $0.hasPrefix("https://") ? URL(string: $0) : nil }) { AdminSmallButton(title: "Запись в реестре", icon: "link") { openURL(u) } }
                    if let id = doc.id {
                        if doc.status != "verified" { AdminSmallButton(title: "Документ в порядке", kind: .accent) { act("/api/admin/service-docs/\(id)/decide", ["ok": .bool(true)], "Документ проверен") } }
                        if doc.status != "rejected" { AdminSmallButton(title: doc.status == "verified" ? "Отозвать" : "Не подходит", kind: .line) { ask = Self.no(id) } }
                    } else if let listing { AdminSmallButton(title: "Запросить документ", kind: .accent) { Task { ask = await Self.request(listing, rule.id) } } }
                    if let listing { AdminSmallButton(title: "Документ не нужен", kind: .line) { act("/api/admin/listings/\(listing)/waive-doc", [:], "Документ не нужен") } }
                }
            }
        }
        .quickLookPreview($file)
    }

    private func fact(_ k: String, _ v: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(k).font(.on(14)).foregroundStyle(T.muted).frame(width: 64, alignment: .leading)
            Text(v).font(.on(14.5, .semibold)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
    private func act(_ url: String, _ body: [String: JSONValue], _ ok: String) { Task { await AdminAct.post(url, body, ok: ok, after: reload) } }

    private func open(_ f: ServiceDoc.File) async {
        do {
            let data = try await API.shared.data("/api/admin/service-files/\(f.id)")
            let ext = ["application/pdf": "pdf", "image/png": "png", "image/webp": "webp"][f.mime ?? ""] ?? "jpg"
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("service-doc-\(f.id).\(ext)")
            try data.write(to: url, options: .atomic)
            file = url
        } catch { AppState.shared.fail(error, "Не получилось открыть документ") }
    }

    static func no(_ id: Int) -> ReasonAsk {
        ReasonAsk(title: "Документ не подходит", hint: "Объявления с этой услугой вернутся автору на исправление.", url: "/api/admin/service-docs/\(id)/decide", ok: "Не подходит",
                  reasons: ["Номера нет в реестре", "Документ выдан другому лицу", "Лицензия не действует", "Лицензия на другую услугу", "На файле ничего не видно"], minText: 3, extra: ["ok": .bool(false)])
    }
    /// kind — известен (нашли слова); nil — модератор выберет вид в окне.
    static func request(_ listing: Int, _ kind: String?) async -> ReasonAsk? {
        do {
            let docs = try await AdminReasonTexts.load().docs
            let own = docs.first { $0.id == kind }
            return ReasonAsk(title: "Запросить документ", hint: "Объявление уйдёт автору на исправление. Без документа он его не отправит.", url: "/api/admin/listings/\(listing)/request-doc", ok: "Запросить", danger: false,
                             extra: own.map { ["kind": .string($0.id)] } ?? [:], value: own?.text ?? "", texts: own == nil ? docs.map { .init(label: $0.title, text: $0.text, extra: ["kind": .string($0.id)]) } : [])
        } catch { AppState.shared.fail(error); return nil }
    }
}

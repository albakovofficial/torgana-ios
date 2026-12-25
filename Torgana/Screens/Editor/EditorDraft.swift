import Foundation

/// Черновик нового объявления: что заполнено и какие фото уже загружены на сервер.
/// Хранится на iPhone (выгрузили приложение посреди подачи — всё на месте) и у аккаунта на сервере, /api/my/draft (сайт 1.119.0):
/// начали на телефоне — продолжили на сайте, и наоборот. Шаги 0–4 у сайта и приложения общие.
/// После отправки или «Подать ещё» — удаляется. Фото, не успевшие загрузиться, в черновик не попадают.
struct EditorDraft: Codable, Equatable {
    struct Photo: Codable, Equatable { let file: String; let url: String? }
    var photos: [Photo] = []
    var category = "", sub = "", text = "", price = "", priceUnit = "", condition = "", city = ""
    var attrs: [String: String] = [:]
    var delivery = false, bargain = true, exchange = false
    var step = 0
    /// Цвета и размеры (1.70.0). Необязательное: черновики прежних версий без этого поля тоже читаются.
    var variants: VariantDraft?
    /// Место на карте (26.12) — тоже необязательное.
    var place: EditorPlace?
    /// Когда сохранён (мс) — из двух черновиков, iPhone и сервера, берём новее. Старые черновики без поля читаются.
    var at: Double?

    var isEmpty: Bool { photos.isEmpty && category.isEmpty && attrs.isEmpty && text.isEmpty && price.isEmpty }
}

@MainActor
enum EditorDrafts {
    private static var key: String? { AppState.shared.session.map { "editor.draft.\($0)" } }

    static func load() -> EditorDraft? {
        guard let key, let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(EditorDraft.self, from: data)
    }

    static func save(_ d: EditorDraft, server body: [String: JSONValue]) {
        guard let key else { return }
        if d.isEmpty { UserDefaults.standard.removeObject(forKey: key); return }
        var d = d; d.at = Date().timeIntervalSince1970 * 1000
        if let data = try? JSONEncoder().encode(d) { UserDefaults.standard.set(data, forKey: key) }
        push(body)
    }

    static func clear() {
        if let key { UserDefaults.standard.removeObject(forKey: key) }
        pushTask?.cancel(); pushTask = nil
        Task { let _: OkReply? = try? await API.shared.send("DELETE", "/api/my/draft", body: nil as String?) }
    }

    // MARK: сервер
    private static var pushTask: Task<Void, Never>?
    private struct OkReply: Decodable { let ok: Bool? }
    private struct Body: Encodable { let draft: [String: JSONValue]; let source = "ios" }

    /// Пишем на сервер не чаще раза в полторы секунды — печатают быстро.
    private static func push(_ body: [String: JSONValue]) {
        pushTask?.cancel()
        pushTask = Task {
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            let _: OkReply? = try? await API.shared.send("PUT", "/api/my/draft", body: Body(draft: body))
        }
    }

    /// Черновик с сервера в формате приложения (тело как у POST /api/listings: description, subcategory, attrs числами).
    /// web — черновик последним правили на сайте (иначе — этот или другой iPhone).
    static func fetch() async -> (draft: EditorDraft, web: Bool)? {
        struct R: Decodable { let draft: [String: JSONValue]? }
        guard AppState.shared.session != nil, let r: R = try? await API.shared.get("/api/my/draft"), let x = r.draft else { return nil }
        func str(_ k: String) -> String { if case .string(let v)? = x[k] { return v }; if case .number(let n)? = x[k] { return String(Int(n)) }; return "" }
        func flag(_ k: String, _ def: Bool) -> Bool { if case .bool(let v)? = x[k] { return v }; return def }
        var d = EditorDraft()
        if case .array(let ps)? = x["photos"] {
            d.photos = ps.compactMap { p in
                guard case .object(let o) = p, case .string(let f)? = o["file"] else { return nil }
                if case .string(let u)? = o["url"] { return EditorDraft.Photo(file: f, url: API.shared.media(u)?.absoluteString ?? u) }
                return EditorDraft.Photo(file: f, url: nil)
            }
        }
        d.category = str("category"); d.sub = str("subcategory"); d.text = str("description")
        d.price = str("price").filter(\.isNumber); d.priceUnit = str("priceUnit"); d.condition = str("condition"); d.city = str("city")
        if case .object(let a)? = x["attrs"] { for (k, v) in a { if let t = EditorModel.attrText(v) { d.attrs[k] = t } } }
        d.delivery = flag("delivery", false); d.bargain = flag("bargain", true); d.exchange = flag("exchange", false)
        let p = EditorPlace(json: x)
        d.place = p.isEmpty ? nil : p
        if case .number(let n)? = x["step"] { d.step = max(0, min(EditorModel.stepCount - 1, Int(n))) }
        if case .number(let n)? = x["updatedAt"] { d.at = n }
        if d.isEmpty { return nil }
        if case .string(let src)? = x["source"] { return (d, src == "web") }
        return (d, false)
    }
}

extension EditorModel {
    /// Текущее состояние формы — для черновика (EditorView сохраняет его при каждом изменении).
    var draft: EditorDraft {
        EditorDraft(photos: photos.compactMap { p in p.file.map { EditorDraft.Photo(file: $0, url: p.url?.absoluteString) } },
                    category: category, sub: sub, text: text, price: price, priceUnit: priceUnit,
                    condition: condition, city: city, attrs: attrs, delivery: delivery, bargain: bargain, exchange: exchange, step: step,
                    variants: variants.on ? variants : nil, place: place.isEmpty ? nil : place)
    }

    /// То же для сервера — в формате сайта (тело POST /api/listings): сайт откроет его на том же шаге.
    var serverDraft: [String: JSONValue] {
        place.json.merging([
            "category": .string(category), "subcategory": .string(sub), "description": .string(text), "attrs": .object(attrsJSON),
            "price": .string(price.filter(\.isNumber)), "priceUnit": .string(priceUnit), "condition": .string(condition), "city": .string(city),
            "delivery": .bool(delivery), "bargain": .bool(bargain), "exchange": .bool(exchange), "step": .number(Double(step)),
            "photos": .array(photos.compactMap { p in p.file.map { JSONValue.object(["file": .string($0)]) } })
        ]) { $1 }
    }

    /// Вернуть черновик в форму (новое объявление, форма пустая).
    func restore(_ d: EditorDraft) {
        photos = d.photos.map { EditorPhoto(image: nil, url: $0.url.flatMap(URL.init(string:)), file: $0.file) }
        category = d.category; sub = d.sub; text = d.text; price = d.price; priceUnit = d.priceUnit
        condition = d.condition; city = d.city.isEmpty ? city : d.city; attrs = d.attrs
        delivery = d.delivery; bargain = d.bargain; exchange = d.exchange
        variants = d.variants ?? VariantDraft()
        place = d.place ?? EditorPlace()
        jumpTo(step: d.step)
    }
}

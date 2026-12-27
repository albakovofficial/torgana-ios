import Foundation

/// Черновик нового объявления: что заполнено и какие фото уже загружены на сервер.
/// Хранится у аккаунта на сервере, /api/my/draft (сайт 1.119.0): начали на телефоне — продолжили на сайте, и наоборот.
/// Шаги 0–4 у сайта и приложения общие. 2.3: черновиков несколько (раздел «Черновики»), у открытого — свой номер;
/// на iPhone остаётся только то, что ещё не ушло на сервер (нет сети, приложение выгрузили).
/// После отправки — удаляется. Фото, не успевшие загрузиться, в черновик не попадают.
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
    /// Видео и автопубликация (2.3).
    var video: Photo?
    var seconds: Double?
    var autoRenew: Bool?
    /// Номер черновика на сервере — у копии на iPhone; nil — сервер о нём ещё не знает.
    var id: Int?
    /// Копия на iPhone, которой на сервере ещё нет. nil — осталась от прежней версии приложения (та писала и туда, и сюда).
    var unsent: Bool?

    var isEmpty: Bool { photos.isEmpty && sub.isEmpty && attrs.isEmpty && text.isEmpty && price.isEmpty }
}

/// Строка раздела «Черновики» (GET /api/my/drafts): сколько заполнено и что осталось — считает сервер, как на сайте.
struct DraftItem: Codable, Identifiable, Hashable {
    let id: Int
    let title: String
    let section: String?
    let photo: String?
    let price: Int?
    let priceUnit: String?
    let negotiable: Bool?
    let filled: Int
    let steps: Int
    let left: [String]
    let updatedAt: Double?
    let expiresAt: Double?

    var name: String { !title.isEmpty ? title : ["Без названия", section ?? ""].filter { !$0.isEmpty }.joined(separator: " · ") }
    var priceText: String? { price.map { Fmt.price($0, unit: priceUnit) } ?? (negotiable == true ? "Цена договорная" : nil) }
    var days: Int { max(1, Int((((expiresAt ?? 0) / 1000 - Date().timeIntervalSince1970) / 86400).rounded(.up))) }
}

@MainActor
enum EditorDrafts {
    /// Открытый черновик: номер появляется после первой записи. Запись идёт в тот черновик, в котором печатали, —
    /// даже если за это время открыли другой.
    private final class Doc { var id: Int?; init(_ id: Int?) { self.id = id } }
    private static var doc = Doc(nil)
    private static var base: EditorDraft?               // что было при открытии: не меняли — не пишем
    private static var waiting: [String: JSONValue]?    // ещё не ушло на сервер
    private static var pause: Task<Void, Never>?        // печатают быстро — пишем через полторы секунды тишины
    private static var sending: Task<Bool, Never>?      // записи строго по очереди: две подряд не создадут два черновика
    /// В этот раз что-то записали — уходя с подачи, скажем «Сохранено в Черновиках».
    private(set) static var changed = false

    private static var key: String? { AppState.shared.session.map { "editor.draft.\($0)" } }

    /// Начали новое объявление (id nil) или открыли черновик; base — его содержимое.
    static func begin(_ id: Int? = nil, base: EditorDraft? = nil) {
        pause?.cancel(); waiting = nil; changed = false
        doc = Doc(id); self.base = base
    }

    static func save(_ d: EditorDraft, server body: [String: JSONValue]) {
        guard let key else { return }
        if let base, base == d { return }
        base = nil
        if d.isEmpty { if doc.id != nil || waiting != nil { clear() }; return }
        changed = true
        var copy = d; copy.id = doc.id; copy.unsent = true
        if let data = try? JSONEncoder().encode(copy) { UserDefaults.standard.set(data, forKey: key) }
        waiting = body
        pause?.cancel()
        pause = Task {
            try? await Task.sleep(for: .milliseconds(1500))
            if !Task.isCancelled { Task { await flush() } }
        }
    }

    /// Дописать на сервер сейчас. false — не получилось (нет сети): копия на iPhone, попробуем ещё.
    @discardableResult
    static func flush() async -> Bool {
        pause?.cancel()
        guard let body = waiting else { return await sending?.value ?? true }
        waiting = nil
        let d = doc, before = sending
        let t = Task { () -> Bool in
            _ = await before?.value
            return await put(body, d)
        }
        sending = t
        let ok = await t.value
        if doc === d && waiting == nil {
            if ok { if let key { UserDefaults.standard.removeObject(forKey: key) } } else { waiting = body }
        }
        return ok
    }

    private struct Reply: Decodable { let ok: Bool?; let id: Int? }
    private struct Body: Encodable { let draft: [String: JSONValue]; let source = "ios"; let id: Int?; let new: Bool? }

    private static func put(_ body: [String: JSONValue], _ d: Doc) async -> Bool {
        do {
            let r: Reply = try await API.shared.send("PUT", "/api/my/draft", body: Body(draft: body, id: d.id, new: d.id == nil ? true : nil))
            d.id = r.id
            return true
        } catch let e as APIError where e.status == 404 && d.id != nil {
            d.id = nil   // черновик удалили на другом устройстве — сохраняем заново
            return await put(body, d)
        } catch { return false }
    }

    /// Публикуем: дождаться начатой записи и узнать номер — сервер удалит черновик вместе с публикацией. 0 — черновика нет.
    static func publishId() async -> Int {
        pause?.cancel()
        _ = await sending?.value
        return doc.id ?? 0
    }

    /// Опубликовали или всё стёрли — черновика больше нет.
    static func clear() {
        if let key { UserDefaults.standard.removeObject(forKey: key) }
        let d = doc, before = sending
        begin()
        Task { _ = await before?.value; if let id = d.id { await delete(id) } }
    }

    static func delete(_ id: Int) async {
        let _: Reply? = try? await API.shared.send("DELETE", "/api/my/draft", query: ["id": "\(id)"], body: nil as String?)
    }

    static func list() async throws -> [DraftItem] {
        struct R: Decodable { let items: [DraftItem] }
        return (try await API.shared.get("/api/my/drafts") as R).items
    }

    /// Не отправленное на сервер — с этого iPhone.
    static func local() -> EditorDraft? {
        guard let key, let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(EditorDraft.self, from: data)
    }
    static func forgetLocal() { if let key { UserDefaults.standard.removeObject(forKey: key) } }

    /// Черновик с сервера как есть — чтобы вернуть удалённый.
    static func raw(_ id: Int) async -> [String: JSONValue]? {
        struct R: Decodable { let draft: [String: JSONValue]? }
        return (try? await API.shared.get("/api/my/draft", query: ["id": "\(id)"]) as R)?.draft
    }
    static func putBack(_ x: [String: JSONValue]) async { _ = await put(x, Doc(nil)) }

    /// Черновик с сервера в формате приложения (тело как у POST /api/listings: description, subcategory, attrs числами).
    static func fetch(_ id: Int) async -> EditorDraft? {
        guard let x = await raw(id) else { return nil }
        func str(_ k: String) -> String { if case .string(let v)? = x[k] { return v }; if case .number(let n)? = x[k] { return String(Int(n)) }; return "" }
        func flag(_ k: String, _ def: Bool) -> Bool { if case .bool(let v)? = x[k] { return v }; return def }
        func file(_ v: JSONValue?) -> EditorDraft.Photo? {
            guard let f = v?["file"]?.string else { return nil }
            let u = v?["url"]?.string
            return EditorDraft.Photo(file: f, url: u.flatMap { API.shared.media($0)?.absoluteString } ?? u)
        }
        var d = EditorDraft()
        if case .array(let ps)? = x["photos"] { d.photos = ps.compactMap { file($0) } }
        d.category = str("category"); d.sub = str("subcategory"); d.text = str("description")
        d.price = str("price").filter(\.isNumber); d.priceUnit = str("priceUnit"); d.condition = str("condition"); d.city = str("city")
        if case .object(let a)? = x["attrs"] { for (k, v) in a { if let t = EditorModel.attrText(v) { d.attrs[k] = t } } }
        d.delivery = flag("delivery", false); d.bargain = flag("bargain", true); d.exchange = flag("exchange", false)
        d.autoRenew = flag("autoRenew", false)
        d.variants = VariantDraft(json: x["variants"])
        d.video = file(x["video"])
        if case .number(let n)? = x["video"]?["duration"], n > 0 { d.seconds = n }
        let p = EditorPlace(json: x)
        d.place = p.isEmpty ? nil : p
        if case .number(let n)? = x["step"] { d.step = max(0, min(EditorModel.stepCount - 1, Int(n))) }
        return d
    }
}

extension EditorModel {
    /// Текущее состояние формы — для черновика (EditorView сохраняет его при каждом изменении).
    var draft: EditorDraft {
        var d = EditorDraft(photos: photos.compactMap { p in p.file.map { EditorDraft.Photo(file: $0, url: p.url?.absoluteString) } },
                            category: category, sub: sub, text: text, price: price, priceUnit: priceUnit,
                            condition: condition, city: city, attrs: attrs, delivery: delivery, bargain: bargain, exchange: exchange, step: step)
        if variants.on { d.variants = variants }
        if !place.isEmpty { d.place = place }
        if let v = video, let file = v.file { d.video = EditorDraft.Photo(file: file, url: v.url?.absoluteString); d.seconds = v.seconds }
        d.autoRenew = autoRenew
        return d
    }

    /// То же для сервера — в формате сайта (тело POST /api/listings): сайт откроет его на том же шаге.
    var serverDraft: [String: JSONValue] {
        let files: [JSONValue] = photos.compactMap { p in p.file.map { JSONValue.object(["file": .string($0)]) } }
        var x: [String: JSONValue] = [
            "category": .string(category), "subcategory": .string(sub), "description": .string(text), "attrs": .object(attrsJSON),
            "price": .string(price.filter(\.isNumber)), "priceUnit": .string(priceUnit), "condition": .string(condition), "city": .string(city)
        ]
        x["delivery"] = .bool(delivery); x["bargain"] = .bool(bargain); x["exchange"] = .bool(exchange); x["autoRenew"] = .bool(autoRenew)
        x["step"] = .number(Double(step))
        x["photos"] = .array(files)
        x["variants"] = variantsJSON
        if let v = video, let file = v.file { x["video"] = .object(["file": .string(file), "duration": .number(v.seconds ?? 0)]) }
        x.merge(place.json) { $1 }
        return x
    }

    /// Вернуть черновик в форму (новое объявление, форма пустая).
    func restore(_ d: EditorDraft) {
        photos = d.photos.map { EditorPhoto(image: nil, url: $0.url.flatMap(URL.init(string:)), file: $0.file) }
        category = d.category; sub = d.sub; text = d.text; price = d.price; priceUnit = d.priceUnit
        condition = d.condition; city = d.city.isEmpty ? city : d.city; attrs = d.attrs
        delivery = d.delivery; bargain = d.bargain; exchange = d.exchange
        variants = d.variants ?? VariantDraft()
        place = d.place ?? EditorPlace()
        autoRenew = d.autoRenew ?? false
        if let v = d.video { loadVideo(v.url, info: nil); if video != nil { video?.file = v.file; video?.seconds = d.seconds } }
        jumpTo(step: d.step)
    }

    /// Чистая форма: прежний черновик остаётся в «Черновиках».
    func startNew() {
        EditorDrafts.begin()
        clearForm()
        city = AppState.shared.city
    }

    /// «Продолжить» в «Черновиках» или в вопросе при «Разместить».
    func open(draft id: Int) async {
        await EditorDrafts.flush()
        guard let d = await EditorDrafts.fetch(id) else { AppState.shared.show("Черновик не открылся — попробуйте ещё раз", bad: true); return }
        clearForm()
        restore(d)
        EditorDrafts.begin(id, base: draft)
    }

    /// Открыли «+». Вернёт черновики, если есть из чего выбирать; пусто — остаёмся на форме.
    func enter() async -> [DraftItem] {
        if uploading { return [] }   // фото ещё догружаются — та же форма
        if done != nil { startNew() }
        let sent = await EditorDrafts.flush()
        guard sent, let items = try? await EditorDrafts.list() else {   // нет сети — продолжаем то, что на iPhone
            if draft.isEmpty, let d = EditorDrafts.local() { restore(d); EditorDrafts.begin(d.id, base: draft) }
            return []
        }
        // Приложение выгрузили раньше, чем черновик ушёл на сервер, — сразу его и открываем.
        if draft.isEmpty, let d = EditorDrafts.local() {
            if d.unsent == true || items.isEmpty {
                restore(d); EditorDrafts.begin(d.id); EditorDrafts.save(draft, server: serverDraft)
                return []
            }
            EditorDrafts.forgetLocal()
        }
        if !items.isEmpty { startNew() }
        return items
    }

    /// Ушли с подачи, не закончив: дописываем черновик и освобождаем форму. true — есть что сохранять.
    func leave(still away: @escaping @MainActor () -> Bool) -> Bool {
        guard done == nil, !draft.isEmpty else { return false }
        let kept = EditorDrafts.changed
        let busyPhotos = uploading
        Task { if await EditorDrafts.flush(), !busyPhotos, away() { startNew() } }
        return kept
    }
}

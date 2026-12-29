import SwiftUI
import PhotosUI

// Данные формы объявления и всё, что с ними делается: загрузка для правки, фото,
// проверка шагов, название из характеристик, отправка. Экран (EditorView и шаги) только показывает и вызывает.
// Своего названия нет ни в одном разделе (сайт 1.71.0): его собирает сервер из характеристик, форма показывает вживую.
@MainActor
final class EditorModel: ObservableObject {
    let editId: Int?

    @Published var photos: [EditorPhoto] = []
    @Published var category = ""
    @Published var sub = ""
    @Published var attrs: [String: String] = [:]
    @Published var text = ""
    @Published var price = ""
    @Published var priceUnit = ""
    @Published var condition = ""
    /// Другой город — прежнее место на карте не подходит.
    @Published var city = "" { didSet { if loaded, !oldValue.isEmpty, oldValue != city { place = EditorPlace() } } }
    @Published var place = EditorPlace()
    @Published var delivery = false
    @Published var bargain = true
    @Published var exchange = false
    /// Автопубликация: через 30 дней выйдет снова само (сайт 1.139.0). Выключена, пока продавец не включит.
    @Published var autoRenew = false
    /// Документ на услугу (EditorDocs.swift).
    @Published var doc = DocForm()
    /// Цвета и размеры в одном объявлении (сайт 1.70.0) — EditorVariants.swift.
    @Published var variants = VariantDraft()
    @Published private(set) var busy = false
    @Published private(set) var loaded = false
    /// Объявление для изменения не загрузилось — экран с «Повторить» вместо пустой формы.
    @Published private(set) var loadError: String?
    @Published var done: Int?
    @Published private(set) var step = 0
    @Published var stepError: String?
    @Published var agree = AgreePublic()
    /// После «Изменить» в превью — к какому полю прокрутить.
    @Published var jump: String?
    /// Категория выбрана, но список категорий снова открыт («Изменить»).
    @Published var pickingCat = false
    /// Название из характеристик (с сервера), что из коротких полей вычистили и почему не собралось — EditorTitle.swift.
    @Published private(set) var autoName = ""
    @Published private(set) var autoCut: [String] = []
    @Published private(set) var autoError: String?
    @Published private(set) var autoBusy = false
    var titleTask: Task<Void, Never>?
    private var titleSeq = 0

    /// 21.12 (владелец: «очень удобно и понятно»): пять коротких шагов — раздел, фото, характеристики, цена и описание, проверка.
    static let stepCount = 5
    static let stepNames = ["Раздел", "Фото", "Характеристики", "Цена и описание", "Проверка"]

    struct EditorPhoto: Identifiable, Equatable {
        var id = UUID()
        var image: UIImage?
        var url: URL?
        var file: String?
        var failed = false
        /// Есть ли в снимке данные камеры (марка или модель); nil — неизвестно.
        var camera: Bool?
    }

    init(editId: Int?) { self.editId = editId }

    private var app: AppState { AppState.shared }
    var subs: [Subcategory] { app.config?.subs(category) ?? [] }
    var fields: [FieldDef] { subs.first { $0.id == sub }?.fields ?? [] }
    var stepTitle: String { ["Что продаёте?", "Фото", "Характеристики", "Цена и описание", editId == nil ? "Всё верно?" : "Изменения"][step] }
    /// Фото ещё грузятся — отправлять нельзя.
    var uploading: Bool { photos.contains { $0.file == nil && !$0.failed } }
    /// Видео ещё грузится (EditorVideo.swift).
    var videoUploading: Bool { video.map { $0.file == nil && !$0.failed && $0.server == nil } ?? false }
    /// Копию выбранного ролика храним, пока он в форме: убрали или заменили — удаляем.
    @Published var video: EditorVideo? { didSet { if let old = oldValue?.source, old != video?.source { try? FileManager.default.removeItem(at: old) } } }
    /// Окно обрезки (VideoTrim.swift).
    @Published var trim: TrimAsk?
    /// Видео меняли — только тогда шлём поле video (без поля сервер оставит прежнее видео объявления).
    var videoTouched = false
    var videoTask: Task<Void, Never>?

    // MARK: шаги

    /// Переход между шагами: вперёд — только если на текущем всё обязательное заполнено (как «Далее» на сайте).
    func go(_ to: Int) {
        if to > step, let e = problem(upTo: to) { stepError = e; Haptic.error(); return }
        // К превью — только с собранным названием: спросить сервер свежее и не пускать, если не собралось.
        guard to > step, to >= 3 else { move(to); return }
        Task {
            await loadAutoName()
            if let e = titleProblem { stepError = e; Haptic.error(); return }
            move(to)
        }
    }

    private func move(_ to: Int) {
        stepError = nil
        withAnimation(.easeOut(duration: 0.2)) { step = max(0, min(Self.stepCount - 1, to)) }
    }

    /// Черновик вернули в форму: тот же шаг.
    func jumpTo(step s: Int) {
        step = max(0, min(Self.stepCount - 1, s))
        if step == Self.stepCount - 1 { Task { await loadAutoName() } }
    }

    /// Первое, что мешает уйти дальше шага `to - 1`: проверяем все шаги до него.
    private func problem(upTo to: Int) -> String? {
        for s in 0..<min(to, Self.stepCount - 1) { if let e = check(s) { return e } }
        return nil
    }

    /// Шаг, на котором первая незаполненная обязательная вещь (для «Опубликовать» и списка «Проверка»).
    var firstProblemStep: Int? { (0..<(Self.stepCount - 1)).first { check($0) != nil } }

    /// Что не так на шаге `s` (nil — всё заполнено).
    func check(_ s: Int) -> String? {
        switch s {
        case 0:
            if category.isEmpty { return "Выберите раздел" }
            if !subs.isEmpty && sub.isEmpty { return "Выберите подраздел" }
        case 1:
            if uploading { return "Подождите, фото ещё загружаются" }
            if photos.contains(where: \.failed) { return "Фото не загрузилось — нажмите на него, чтобы повторить, или удалите" }
            if videoUploading { return "Подождите, видео ещё загружается" }
            if video?.failed == true { return "Видео не загрузилось — уберите его или выберите заново" }
            if photos.count > photoLimit { return "Без вариантов — до \(photoLimit) фото: уберите лишние" }
            if let r = rules, !loose, photos.count < r.minPhotos { return "Добавьте хотя бы \(r.minPhotos) фото — свои и качественные: чёткие, светлые, товар целиком и детали" }
        case 2:
            if let f = requiredLeft.first { return "Укажите «\(f.label)» — это главная характеристика раздела" }
            if let e = variantsProblem { return e }
            if rules != nil && condNeed && condition.isEmpty { return "Укажите состояние: новое или б/у" }
        case 3:
            if let r = rules {
                if !loose && !variants.on && price.filter(\.isNumber).isEmpty { return "Укажите цену. Отдаёте бесплатно — поставьте 0 ₽" }
                if descLength < r.minDesc { return "Опишите подробнее — хотя бы \(r.minDesc) символов: состояние, комплектация, почему продаёте" }
            }
            if city.isEmpty { return "Укажите город" }
            if let e = doc.problem { return e }
        default: break
        }
        return nil
    }

    /// Обязательные характеристики, которые ещё не заполнены («Осталось N» над шагом).
    var requiredLeft: [FieldDef] { fields.filter { $0.req == true && !variantKeys.contains($0.key) && (attrs[$0.key] ?? "").isEmpty } }
    /// Длина описания без лишних пробелов — как считает сервер.
    var descLength: Int { text.split(whereSeparator: \.isWhitespace).joined(separator: " ").count }

    /// 1.106.0: требования к объявлению с сервера (как на сайте): цена — кроме «Работы» и «Услуг», описание, сколько фото.
    var rules: AppConfig.ListingRules? { app.config?.listingRules.flatMap { $0.on ? $0 : nil } }
    var loose: Bool { rules?.loose.contains(category) ?? true }
    /// 1.108.0: у товаров состояние обязательно.
    var condNeed: Bool { rules?.condCats?.contains(category) == true }
    /// «Изменить» в превью: фото — шаг 1, цена и описание — шаг 2 сразу у нужного поля.
    func edit(_ f: ListingView.Field) {
        switch f {
        case .photos: go(1)
        case .price: jump = "price"; go(3)
        case .text: jump = "text"; go(3)
        }
    }

    // MARK: категория и характеристики

    func pick(category id: String) {
        if category != id { category = id; sub = ""; attrs = [:]; resetVariants() }
        if subs.isEmpty { pickingCat = false }
    }

    func pick(sub id: String) {
        if sub != id { sub = id; attrs = [:]; resetVariants() }
        pickingCat = false
    }

    /// Варианты для выбора с поиском: длинный список (больше 12) или модели выбранной марки; nil — обычное поле.
    func listOptions(_ f: FieldDef) -> [String]? {
        if f.type == "select", let o = f.options, o.count > 12 { return o }
        if f.type == "text", f.fixed == true, let list = f.suggest?[attrs["brand"] ?? ""], !list.isEmpty { return list }
        return nil
    }

    /// Сменили марку — модель другой марки сбрасываем.
    func setAttr(_ key: String, _ v: String) {
        attrs[key] = v
        guard key == "brand", let m = fields.first(where: { $0.key == "model" && $0.fixed == true }) else { return }
        if let list = m.suggest?[v], !list.contains(attrs["model"] ?? "") { attrs["model"] = nil }
    }

    func attrBinding(_ f: FieldDef) -> Binding<String> {
        Binding(get: { self.attrs[f.key] ?? "" }, set: { self.setAttr(f.key, $0) })
    }

    /// Характеристики для сервера: числа — числами.
    var attrsJSON: [String: JSONValue] {
        var a: [String: JSONValue] = [:]
        for f in fields where !variantKeys.contains(f.key) {
            guard let v = attrs[f.key], !v.isEmpty else { continue }
            if f.type == "number", let n = Double(v.replacingOccurrences(of: ",", with: ".").filter({ !$0.isWhitespace })) { a[f.key] = .number(n) } else { a[f.key] = .string(v) }
        }
        return a
    }

    /// Название из характеристик — его же сервер поставит при сохранении (POST /api/listings/title).
    /// Ответы на устаревшие запросы (печатали дальше) не применяем.
    func loadAutoName() async {
        titleSeq += 1
        let seq = titleSeq
        guard !sub.isEmpty else { autoName = ""; autoCut = []; autoError = nil; return }
        struct R: Decodable { let title: String; let removed: [String]?; let error: String? }
        autoBusy = true
        defer { if seq == titleSeq { autoBusy = false } }
        let r: R? = try? await API.shared.post("/api/listings/title", ["subcategory": JSONValue.string(sub), "attrs": .object(attrsJSON)])
        guard seq == titleSeq, let r else { return }
        autoName = r.title; autoCut = r.removed ?? []; autoError = r.error
    }

    /// Черновик в виде ответа сервера — его рисует ListingView; продавец — вы сами.
    var draftData: ListingResponse {
        let subName = subs.first { $0.id == sub }?.name
        let specs = fields.compactMap { f -> Spec? in
            guard let v = attrs[f.key], !v.isEmpty else { return nil }
            return Spec(label: f.label, value: [v, f.type == "number" ? f.unit : nil].compactMap { $0 }.joined(separator: " "))
        }
        let l = Listing(id: editId ?? 0, title: autoName.isEmpty ? (subName ?? "Ваше объявление") : autoName, description: text, category: category, subcategory: sub,
                        price: Int(price.filter(\.isNumber)), priceUnit: priceUnit, sale: nil, city: city, metro: nil, district: place.text, condition: condition,
                        delivery: delivery, bargain: bargain, exchange: exchange, status: nil, views: nil, favCount: nil,
                        createdAt: Date().timeIntervalSince1970 * 1000, updatedAt: nil, photos: photos.map { $0.url?.absoluteString ?? "" },
                        isFav: nil, isOwner: true, specs: specs, rejectReason: nil, rejectFinal: nil, attrs: nil, demo: nil, publishAt: nil, expiresAt: nil,
                        variants: previewVariants)
        let seller = app.me.map { Seller(id: $0.id, name: $0.name, avatar: $0.avatar, activeCount: nil,
                                         rep: $0.rep, badges: $0.badges, followers: nil, following: nil) }
        return ListingResponse(listing: l, seller: seller, similar: nil)
    }

    // MARK: фото

    func add(_ items: [PhotosPickerItem]) async {
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) else { continue }
            var p = EditorPhoto(image: img)
            p.camera = PhotoMeta.camera(data)   // подсказка модератору «похоже на фото из интернета» (1.106.0)
            photos.append(p)
            await upload(p)
        }
    }

    /// Загрузить фото; не вышло — плитка с «повторить». Без сети — молча: повторится, когда сеть вернётся (retryFailed).
    private func upload(_ p: EditorPhoto) async {
        guard let img = p.image else { return }
        do {
            let r = try await Uploader.uploadPhoto(img, camera: p.camera)
            if let i = photos.firstIndex(where: { $0.id == p.id }) { photos[i].file = r.file; photos[i].url = API.shared.media(r.url) }
        } catch {
            if let i = photos.firstIndex(where: { $0.id == p.id }) { photos[i].failed = true }
            if !error.isOffline { app.fail(error, "Фото не загрузилось") }
        }
    }

    /// Нажали на незагрузившееся фото или вернулась сеть — загрузить ещё раз.
    func retry(_ p: EditorPhoto) {
        guard let i = photos.firstIndex(where: { $0.id == p.id }), photos[i].failed else { return }
        photos[i].failed = false
        Task { await upload(photos[i]) }
    }

    func retryFailed() { for p in photos where p.failed { retry(p) } }

    func makeCover(_ p: EditorPhoto) {
        guard let i = photos.firstIndex(of: p) else { return }
        photos.insert(photos.remove(at: i), at: 0)
    }

    func remove(_ p: EditorPhoto) { photos.removeAll { $0.id == p.id } }

    /// Значение характеристики с сервера — как в поле: «2017», «1,6» → «1.6», да/нет — «1»/пусто.
    static func attrText(_ v: JSONValue) -> String? {
        switch v {
        case .string(let s): return s
        case .number(let n): return n == n.rounded() ? String(Int(n)) : String(n)
        case .bool(let b): return b ? "1" : ""
        default: return nil
        }
    }

    // MARK: загрузка и отправка

    func prefill() async {
        guard !loaded else { return }
        if city.isEmpty { city = app.city }
        if let id = editId {
            loadError = nil
            let l: Listing
            do { l = (try await API.shared.get("/api/listings/\(id)") as ListingResponse).listing } catch is CancellationError { return } catch {
                loadError = error.userMessage()
                return
            }
            category = l.category ?? ""
            sub = l.subcategory ?? ""
            text = l.description ?? ""
            price = (l.variants.map { $0.base } ?? l.price).map(String.init) ?? ""   // с вариантами в поле — общая цена
            variants = Self.variantDraft(l.variants)
            priceUnit = l.priceUnit ?? ""
            condition = l.condition ?? ""
            city = l.city ?? city
            place = EditorPlace(text: l.district ?? "", spot: l.point)
            delivery = l.delivery ?? false
            bargain = l.bargain ?? true
            exchange = l.exchange ?? false
            autoRenew = l.autoRenew ?? false
            for (k, v) in l.attrs ?? [:] { if let x = Self.attrText(v) { attrs[k] = x } }
            photos = (l.photos ?? []).map { EditorPhoto(image: nil, url: API.shared.media($0), file: ($0 as NSString).lastPathComponent) }
            loadVideo(l.video, info: l.videoInfo)
            step = Self.stepCount - 1   // правка — сразу «Проверка»: всё видно, «Изменить» у каждого пункта
            Task { await loadAutoName() }
        }
        loaded = true
    }

    func submit() async {
        if let s = firstProblemStep, let e = check(s) { stepError = e; withAnimation(.easeOut(duration: 0.2)) { step = s }; Haptic.error(); return }
        busy = true
        defer { busy = false }
        await loadAutoName()
        if let e = titleProblem { stepError = e; step = 2; Haptic.error(); return }
        await loadDoc()
        if let e = doc.problem { stepError = e; jump = "doc"; withAnimation(.easeOut(duration: 0.2)) { step = 3 }; Haptic.error(); return }
        if !agree.ok { agree.ask(); return }
        if !waitingNet { sentAt = Date().timeIntervalSince1970 * 1000 }
        var body: [String: JSONValue] = [
            // Своё название не шлём: сервер соберёт его из характеристик (непустое — признак старой версии приложения).
            "title": .string(""), "description": .string(text), "category": .string(category), "subcategory": .string(sub),
            "attrs": .object(attrsJSON), "price": price.filter(\.isNumber).isEmpty ? .null : .string(price.filter(\.isNumber)),
            "priceUnit": .string(priceUnit), "condition": .string(condition), "city": .string(city),
            "delivery": .bool(delivery), "bargain": .bool(bargain), "exchange": .bool(exchange), "autoRenew": .bool(autoRenew),
            "photos": .array(photos.compactMap { $0.file }.map { JSONValue.string($0) })
        ]
        body.merge(place.json) { $1 }
        body.merge(agree.body) { $1 }
        // Варианты — только когда раздел их знает: настройки сервера могли устареть (приложение открыто давно),
        // и тогда пустые варианты стёрли бы настоящие. Без поля сервер оставляет варианты как были.
        if variantAxis != nil { body["variants"] = variantsJSON }
        // Видео: новое объявление — если загружено; правка — только если меняли ('' — убрать).
        if editId == nil { if let f = video?.file { body["video"] = .string(f) } } else if videoTouched { body["video"] = .string(video?.file ?? "") }
        do {
            try await saveDoc()
            if let id = editId {
                _ = try await API.shared.send("PATCH", "/api/listings/\(id)", body: body) as JSONValue
                await finish(id)
            } else {
                // Отправку могло оборвать уже после того, как сервер принял объявление: прежде чем отправлять снова, проверить —
                // иначе вышло бы второе такое же объявление.
                if waitingNet, let id = await alreadyCreated() { await finish(id); return }
                body["draftId"] = .number(Double(await EditorDrafts.publishId()))
                let r: IdResult = try await API.shared.post("/api/listings", body)
                await finish(r.id)
            }
        } catch {
            waitingNet = error.isOffline
            stepError = waitingNet ? "Нет связи — отправим сами, как только появится интернет" : error.userMessage("Не получилось отправить")
            Haptic.error()
        }
    }

    /// Отправка не дошла из-за сети — повторить, когда сеть вернётся.
    @Published private(set) var waitingNet = false
    private var sentAt: Double = 0

    func networkBack() {
        retryFailed()
        if waitingNet && !busy { Task { await submit() } }
    }

    /// Приняли: кнопка показывает галочку, затем — экран «Отправили на проверку».
    @Published private(set) var sentOk = false
    private func finish(_ id: Int?) async {
        waitingNet = false
        if editId == nil { EditorDrafts.clear() }
        if AgreePublic.needed { Task { await AppState.shared.refreshMe() } }   // согласие дано — больше не спрашиваем
        Haptic.success()
        sentOk = true
        try? await Task.sleep(for: .milliseconds(420))
        done = id
        sentOk = false
    }

    /// Своё объявление, созданное только что с тем же названием и обложкой: значит, прошлая отправка дошла.
    private func alreadyCreated() async -> Int? {
        guard let mine: MyListings = try? await API.shared.get("/api/my/listings") else { return nil }
        return Self.match(mine.items, title: autoName.isEmpty ? nil : autoName, cover: photos.first?.file, since: sentAt)
    }

    nonisolated static func match(_ items: [MyListing], title: String?, cover: String?, since: Double) -> Int? {
        items.first { l in
            (l.createdAt ?? 0) >= since - 60_000
                && (title.map { l.title.trimmingCharacters(in: .whitespaces) == $0.trimmingCharacters(in: .whitespaces) } ?? true)
                && (cover.map { c in (l.photo ?? "").contains((c as NSString).deletingPathExtension) } ?? true)
        }?.id
    }

    /// «Подать ещё» и «Мои объявления» после отправки: форма с начала.
    func reset() {
        if editId == nil { EditorDrafts.clear() }
        clearForm()
    }

    func clearForm() {
        waitingNet = false; doc = DocForm()
        photos = []; category = ""; sub = ""; attrs = [:]; variants = VariantDraft(); text = ""; price = ""; priceUnit = ""; condition = ""; place = EditorPlace()
        videoTask?.cancel(); video = nil; videoTouched = false
        autoName = ""; autoCut = []; autoError = nil; autoRenew = false
        delivery = false; bargain = true; exchange = false; done = nil; stepError = nil; agree = AgreePublic(); step = 0
    }

    #if DEBUG
    /// Снимки экрана: «-step 1/2» — открыть шаг с примером объявления.
    func demoStep() {
        if UserDefaults.standard.string(forKey: "sheet") == "sent" { done = 1; return }
        // «/new#sheet-cats» — шаг «Что продаёте» с открытой полкой подразделов «Услуг»
        if UserDefaults.standard.string(forKey: "sheet") == "cats", step == 0, app.config != nil {
            photos = (1...3).map { EditorPhoto(image: nil, url: API.shared.media("/demo/x3-\($0).jpg"), file: "x3-\($0).jpg") }
            category = "services"; sub = ""; pickingCat = true; move(0); return
        }
        // «/new#sheet-doc» — «Цена и описание» услуги, которой нужна лицензия
        let shot = UserDefaults.standard.string(forKey: "sheet") ?? ""
        if ["doc", "guide", "waste"].contains(shot), step == 0, app.config != nil {
            category = "services"; attrs = [:]; city = "Санкт-Петербург"; price = "2500"
            text = ["guide": "Обзорные экскурсии по центру.", "waste": "Вывоз мусора на Газели."][shot] ?? "Делаю лечебный массаж спины и шеи. Опыт 10 лет, принимаю в своём кабинете у метро."; jump = "text"; step = 3; return
        }
        // «/new#sheet-trim» — окно обрезки на ролике демо-сервера (полторы минуты)
        if shot == "trim" || shot == "trimmed", step == 0, app.config != nil, let url = API.shared.media("/demo/long.mp4") {
            category = "electronics"; sub = "phones"; go(1)
            Task {
                guard let (tmp, _) = try? await URLSession.shared.download(from: url) else { return }
                let copy = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mp4")
                try? FileManager.default.moveItem(at: tmp, to: copy)
                if shot == "trim" { picked(copy, total: 90) } else { sendVideo(copy, total: 90, range: VideoRange(from: 20, to: 52)) }
            }
            return
        }
        let n = UserDefaults.standard.integer(forKey: "step")
        guard n > 0, step == 0, app.config != nil else { return }
        category = "electronics"; sub = "phones"; attrs = ["brand": "Apple", "model": "iPhone 15 Pro", "memory": "256 ГБ"]
        price = "89990"; condition = "used"; city = city.isEmpty ? "Москва" : city
        if UserDefaults.standard.bool(forKey: "variants") { demoVariants(); if n == 1 { jump = "variants" } }
        text = "Телефон в идеальном состоянии, носил в чехле и со стеклом с первого дня. Аккумулятор 98%. Полный комплект: коробка, кабель, чек."
        if UserDefaults.standard.bool(forKey: "furniture") { demoFurniture() }
        if UserDefaults.standard.string(forKey: "sheet") == "where" { place = EditorPlace(text: "Тверская улица", spot: Spot(lat: 55.765, lng: 37.605)); jump = "city" }
        go(min(n, Self.stepCount - 1))
    }

    /// «/new#furniture#stepN» — диван: короткая форма, где название из характеристик видно целиком (снимки для App Store).
    private func demoFurniture() {
        photos = (1...3).map { EditorPhoto(image: nil, url: API.shared.media("/demo/x3-\($0).jpg"), file: "x3-\($0).jpg") }
        category = "home"; sub = "furniture"; attrs = ["furnType": "Диван", "what": "Икеа Экторп, трёхместный", "material": "Велюр", "color": "Серый"]
        price = "48000"; condition = "used"
        text = "Диван в отличном состоянии, без пятен и затяжек. Раскладывается, есть ящик для белья. Самовывоз, помогу погрузить."
    }

    /// «/new#variants#stepN» — пальто с тремя цветами и размерами (фото — с демо-сервера).
    private func demoVariants() {
        photos = (0...3).map { EditorPhoto(image: nil, url: API.shared.media("/demo/v\($0).jpg"), file: "v\($0).jpg") }
        category = "personal"; sub = "women"; attrs = ["what": "Пальто из шерсти", "brand": "Другой", "season": "Демисезон"]
        price = "12900"; condition = "new"
        text = "Новая коллекция. Шерсть 70%, подкладка — вискоза. Отправим в день заказа."
        variants = VariantDraft(on: true, items: [
            .init(color: "Чёрный", photos: ["v0.jpg", "v1.jpg"], sizes: [.init(v: "S", qty: "3"), .init(v: "M", out: true), .init(v: "L", qty: "12"), .init(v: "XL", price: "13900")]),
            .init(color: "Бежевый", photos: ["v2.jpg"], sizes: [.init(v: "S"), .init(v: "M")])
        ])
    }
    #endif
}

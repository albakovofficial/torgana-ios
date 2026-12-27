import Foundation

// Варианты в форме объявления (сайт 1.70.0, lib/variants.js): несколько цветов, у каждого свои фото из загруженных
// и значения оси (размер, размер обуви, возраст, память) со своей ценой и наличием. Сервер проверяет то же самое.
// Здесь — данные и правила; вид — EditorVariantsBox.

struct VariantDraft: Codable, Equatable, Sendable {
    struct Size: Codable, Equatable, Identifiable, Sendable {
        var v: String
        /// Своя цена цифрами; пусто — общая из поля «Цена».
        var price = ""
        var out = false
        /// Сколько на складе цифрами; nil или пусто — не считаем (опционально — старые черновики без поля читаются).
        var qty: String? = nil
        var id: String { v }
    }
    struct Item: Codable, Equatable, Identifiable, Sendable {
        var id = UUID()
        var color = ""
        /// Имена файлов — часть фото объявления; у фото не больше одного цвета.
        var photos: [String] = []
        var sizes: [Size] = []
    }
    var on = false
    var items: [Item] = []

    static let maxColors = 8
    static let maxSizes = 12
    static let maxPhotos = 20
    static let plainPhotos = 10
}

extension EditorModel {
    /// Поле-ось раздела или nil — в разделе вариантов нет.
    var variantAxis: FieldDef? { subs.first { $0.id == sub }?.variantAxis }
    var variantsOn: Bool { variants.on && variantAxis != nil }
    /// Ключи характеристик, которые при вариантах задаются в вариантах: в «Характеристиках» их не показываем.
    var variantKeys: Set<String> {
        guard variantsOn, let a = variantAxis else { return [] }
        return [a.key, "color"]
    }
    var photoLimit: Int { variantsOn ? VariantDraft.maxPhotos : VariantDraft.plainPhotos }

    /// Значения оси для плашек: из списка раздела; у размера обуви — 35…46 и уже добавленные свои («38,5»).
    func axisChoices(_ item: VariantDraft.Item) -> [String] {
        guard let a = variantAxis else { return [] }
        if a.type == "select" { return a.options ?? [] }
        let base = a.key == "shoeSize" ? (35...46).map(String.init) : []
        return Array(Set(base + item.sizes.map(\.v))).sorted { Self.axisOrder(a, $0) < Self.axisOrder(a, $1) }
    }

    nonisolated static func axisOrder(_ a: FieldDef, _ v: String) -> Double {
        a.type == "select" ? Double(a.options?.firstIndex(of: v) ?? 0) : Double(v.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    /// Значение как его пишут люди: «38,5», «M», «128 ГБ».
    func axisLabel(_ v: String) -> String { variantAxis?.type == "number" ? v.replacingOccurrences(of: ".", with: ",") : v }

    /// Подпись с единицей оси (если она есть отдельно).
    func axisCaption(_ v: String) -> String {
        [axisLabel(v), variantAxis?.unit].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Свой размер, набранный вручную («38,5») → как хранит сервер («38.5»), или nil — вне пределов или не тот шаг.
    func typedAxisValue(_ raw: String) -> String? {
        guard let a = variantAxis, a.type == "number", let n = Double(raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")) else { return nil }
        let step = a.step ?? 1
        guard n >= (a.min ?? 0), n <= (a.max ?? .infinity), abs(n / step - (n / step).rounded()) < 1e-9 else { return nil }
        return n == n.rounded() ? String(Int(n)) : String(n)
    }

    /// Подсказка к своему размеру: «От 15 до 50, можно с половиной: 38,5».
    var axisRangeHint: String {
        let n = { (x: Double?) in x.map { $0 == $0.rounded() ? String(Int($0)) : String($0) } ?? "" }
        return "От \(n(variantAxis?.min)) до \(n(variantAxis?.max)), можно с половиной: 38,5"
    }

    // MARK: действия

    /// Включили — первый вариант из уже выбранных цвета и размера; выключили — наоборот, чтобы ничего не потерялось.
    func setVariants(_ on: Bool) {
        guard let a = variantAxis else { return }
        if !on && photos.count > VariantDraft.plainPhotos {
            AppState.shared.show("Без вариантов — до \(VariantDraft.plainPhotos) фото. Уберите лишние на шаге «Фото»")
            return
        }
        if on {
            if variants.items.isEmpty {
                // Размер обуви в поле набирали как «38,5» — в варианте он хранится как у сервера («38.5»).
                let typed = attrs[a.key].flatMap { a.type == "number" ? typedAxisValue($0) : ($0.isEmpty ? nil : $0) }
                let first = typed.map { VariantDraft.Size(v: $0) }
                variants.items = [VariantDraft.Item(color: attrs["color"] ?? "", sizes: first.map { [$0] } ?? [])]
            }
            attrs[a.key] = nil; attrs["color"] = nil
        } else if let first = variants.items.first {
            if !first.color.isEmpty { attrs["color"] = first.color }
            if let s = first.sizes.first { attrs[a.key] = s.v }
        }
        variants.on = on
        Haptic.select()
    }

    func toggleSize(_ v: String, in id: UUID) {
        guard let i = variants.items.firstIndex(where: { $0.id == id }), let a = variantAxis else { return }
        if variants.items[i].sizes.contains(where: { $0.v == v }) { variants.items[i].sizes.removeAll { $0.v == v }; return }
        guard variants.items[i].sizes.count < VariantDraft.maxSizes else { AppState.shared.show("Не больше \(VariantDraft.maxSizes) значений у одного цвета"); return }
        variants.items[i].sizes.append(.init(v: v))
        variants.items[i].sizes.sort { Self.axisOrder(a, $0.v) < Self.axisOrder(a, $1.v) }
    }

    /// Фото — одному цвету: отметили у этого — у другого снимается.
    func togglePhoto(_ file: String, in id: UUID) {
        let mine = variants.items.first { $0.id == id }?.photos.contains(file) == true
        for i in variants.items.indices {
            variants.items[i].photos.removeAll { $0 == file }
            if variants.items[i].id == id && !mine { variants.items[i].photos.append(file) }
        }
    }

    // Правки одного цвета — по его id, а не по номеру в списке: цвет могли только что убрать.
    private func update(_ id: UUID, _ change: (inout VariantDraft.Item) -> Void) {
        guard let i = variants.items.firstIndex(where: { $0.id == id }) else { return }
        change(&variants.items[i])
    }

    func setColor(_ c: String, in id: UUID) { update(id) { $0.color = $0.color == c ? "" : c } }

    func price(of v: String, in id: UUID) -> String { variants.items.first { $0.id == id }?.sizes.first { $0.v == v }?.price ?? "" }

    /// Своя цена — только цифры, не длиннее 10.
    func setPrice(_ raw: String, of v: String, in id: UUID) {
        let d = String(raw.filter(\.isNumber).prefix(10))
        update(id) { it in if let k = it.sizes.firstIndex(where: { $0.v == v }) { it.sizes[k].price = d } }
    }

    func setOut(_ out: Bool, of v: String, in id: UUID) {
        update(id) { it in if let k = it.sizes.firstIndex(where: { $0.v == v }) { it.sizes[k].out = out; if out { it.sizes[k].qty = nil } } }
    }

    func qty(of v: String, in id: UUID) -> String { variants.items.first { $0.id == id }?.sizes.first { $0.v == v }?.qty ?? "" }

    /// Остаток — цифры, до 99 999; «0» — нет в наличии.
    func setQty(_ raw: String, of v: String, in id: UUID) {
        let d = String(raw.filter(\.isNumber).prefix(5))
        update(id) { it in
            guard let k = it.sizes.firstIndex(where: { $0.v == v }) else { return }
            if Int(d) == 0 && !d.isEmpty { it.sizes[k].out = true; it.sizes[k].qty = nil } else { it.sizes[k].qty = d.isEmpty ? nil : d }
        }
    }

    func addColor() {
        guard variants.items.count < VariantDraft.maxColors else { return }
        variants.items.append(.init())
    }

    func removeColor(_ id: UUID) { variants.items.removeAll { $0.id == id } }

    /// Сменили раздел: у другого раздела другая ось — прежние варианты не подходят.
    func resetVariants() { variants = VariantDraft() }

    // MARK: проверка и отправка

    /// Что не так — тем же языком, что и сервер; nil — всё в порядке.
    var variantsProblem: String? {
        guard variantsOn, let a = variantAxis else { return nil }
        let what = a.label.lowercased()
        if variants.items.count > 1, variants.items.contains(where: { $0.color.isEmpty }) { return "Выберите цвет у каждого варианта" }
        if let e = variants.items.first(where: { $0.sizes.isEmpty }) { return e.color.isEmpty ? "Укажите \(what)" : "Укажите \(what) для цвета «\(e.color)»" }
        if !variants.items.contains(where: { $0.sizes.contains { !$0.out } }) { return "Отметьте хотя бы один вариант в наличии" }
        return nil
    }

    /// Варианты для сервера; .null — вариантов нет (сервер их уберёт, если были).
    var variantsJSON: JSONValue {
        guard variantsOn else { return .null }
        let files = Set(photos.compactMap(\.file))
        return .object(["items": .array(variants.items.map { it -> JSONValue in
            .object([
                "color": .string(it.color),
                "photos": .array(it.photos.filter { files.contains($0) }.map { JSONValue.string($0) }),
                "sizes": .array(it.sizes.map { s -> JSONValue in
                    var o: [String: JSONValue] = ["v": .string(s.v)]
                    if let p = Int(s.price) { o["price"] = .number(Double(p)) }
                    if s.out { o["out"] = .bool(true) } else if let q = s.qty.flatMap({ Int($0) }) { o["qty"] = .number(Double(q)) }
                    return .object(o)
                })
            ])
        })])
    }

    /// Варианты объявления с сервера → форма. Цена, равная общей, — пусто (общая).
    static func variantDraft(_ v: ListingVariants?) -> VariantDraft {
        guard let v, !v.items.isEmpty else { return VariantDraft() }
        return VariantDraft(on: true, items: v.items.map { it in
            VariantDraft.Item(color: it.color, photos: (it.photos ?? []).map { ($0 as NSString).lastPathComponent },
                              sizes: it.sizes.map { s in .init(v: s.v, price: s.price.flatMap { $0 == v.base ? nil : String($0) } ?? "", out: !s.inStock, qty: s.qty.map { String($0) }) })
        })
    }

    /// Для превью «Всё верно?» — как ответ сервера: цены «как общая» уже подставлены.
    var previewVariants: ListingVariants? {
        guard variantsOn, let a = variantAxis else { return nil }
        let base = Int(price.filter(\.isNumber))
        let urls = Dictionary(photos.compactMap { p in p.file.map { ($0, p.url?.absoluteString ?? "") } }, uniquingKeysWith: { x, _ in x })
        let items = variants.items.map { it in
            VariantItem(color: it.color, photos: it.photos.compactMap { urls[$0] },
                        sizes: it.sizes.map { VariantSize(v: $0.v, label: axisLabel($0.v), price: Int($0.price) ?? base, out: $0.out, qty: $0.qty.flatMap { Int($0) }) })
        }
        let live = items.flatMap { $0.sizes.filter(\.inStock).map { $0.price ?? -1 } }
        return ListingVariants(axis: VariantAxis(key: a.key, label: a.label, unit: a.unit), base: base, priceFrom: Set(live).count > 1, items: items)
    }
}

extension VariantDraft {
    /// Варианты из черновика на сервере (формат variantsJSON); nil — их нет.
    init?(json: JSONValue?) {
        guard case .array(let list)? = json?["items"], !list.isEmpty else { return nil }
        func text(_ v: JSONValue?) -> String { v?.string ?? v?.int.map(String.init) ?? "" }
        func array(_ v: JSONValue?) -> [JSONValue] { if case .array(let a)? = v { return a }; return [] }
        self.init(on: true, items: list.map { it in
            Item(color: text(it["color"]), photos: array(it["photos"]).compactMap(\.string), sizes: array(it["sizes"]).map { s in
                Size(v: text(s["v"]), price: text(s["price"]), out: s["out"]?.bool ?? false, qty: s["qty"].map { text($0) })
            })
        })
    }
}

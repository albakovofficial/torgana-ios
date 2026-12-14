import Foundation

// Варианты объявления (сайт 1.70.0, lib/variants.js): несколько цветов, у каждого свои фото, и значения «оси» —
// размер одежды, размер обуви, возраст или память. Покупатель выбирает цвет и размер в одной карточке.
// Здесь — ответы сервера и чистые правила (цена «от …», диапазон «S–XL»), без интерфейса.

/// Ось раздела: ключ характеристики («size», «shoeSize», «kidsAge», «memory»), подпись и единица.
struct VariantAxis: Codable, Hashable, Sendable {
    let key: String
    let label: String
    let unit: String?
}

/// Значение оси у цвета: v — как хранит сервер («M», «38.5»), label — как показывать («38,5»).
struct VariantSize: Codable, Hashable, Identifiable, Sendable {
    let v: String
    let label: String?
    let price: Int?
    let out: Bool?
    /// Остаток на складе, шт. (по желанию автора).
    var qty: Int? = nil
    /// Цена до скидки магазина (сайт 1.95.0): у размеров price уже со скидкой.
    var was: Int? = nil
    var id: String { v }
    var title: String { label ?? v }
    var inStock: Bool { out != true }
}

struct VariantItem: Codable, Hashable, Sendable {
    let color: String
    let photos: [String]?
    var sizes: [VariantSize]
    var inStock: Bool { sizes.contains(where: \.inStock) }
}

/// Варианты на странице объявления.
struct ListingVariants: Codable, Hashable, Sendable {
    let axis: VariantAxis
    let base: Int?
    let priceFrom: Bool?
    var items: [VariantItem]

    /// Есть ли у вариантов названия цветов (иначе — только ось: «128 ГБ», «256 ГБ»).
    var named: Bool { items.contains { !$0.color.isEmpty } }

    /// Подпись значения с единицей: «M», «38,5», «128 ГБ».
    func caption(_ s: VariantSize) -> String { [s.title, axis.unit].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ") }

    /// Цена для выбора: выбрано значение — его цена; иначе самая низкая в наличии у цвета и «от», если цены разные.
    func price(item: Int, size: String?) -> (value: Int?, from: Bool) {
        guard items.indices.contains(item) else { return (base, false) }
        if let size, let s = items[item].sizes.first(where: { $0.v == size }) { return (s.price ?? base, false) }
        let live = items[item].sizes.filter(\.inStock).map { $0.price ?? base }
        let known = live.compactMap { $0 }
        return (known.min() ?? base, Set(live.map { $0 ?? -1 }).count > 1)
    }
}

/// Варианты в карточке ленты: кружки цветов, строка «S–XL» и «от …».
struct CardVariants: Codable, Hashable, Sendable {
    let colors: [String]?
    let sizes: String?
    let priceFrom: Bool?
}

enum VariantText {
    /// «от 9 900 ₽» у объявления с разными ценами вариантов.
    static func price(_ value: Int?, unit: String?, from: Bool) -> String {
        let p = Fmt.price(value, unit: unit)
        return from && value != nil ? "от \(p)" : p
    }

    /// Диапазон «от–до», как на сервере: общее слово в конце — один раз («128–512 ГБ»); возраст с тире («1–3 года»)
    /// не склеиваем — два через запятую, больше — «первое … последнее».
    static func range(_ values: [String]) -> String {
        guard let a = values.first, let b = values.last else { return "" }
        if values.count == 1 { return a }
        if (a + b).contains("–") { return values.count == 2 ? "\(a), \(b)" : "\(a) … \(b)" }
        let ta = a.split(separator: " "), tb = b.split(separator: " ")
        if ta.count > 1, ta.last == tb.last { return "\(ta.dropLast().joined(separator: " "))–\(b)" }
        return "\(a)–\(b)"
    }
}

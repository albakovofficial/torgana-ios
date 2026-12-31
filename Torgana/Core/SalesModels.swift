import Foundation

// «Продано на Торгане» (сайт 1.159.0, lib/sales.js): счётчик в профиле и шторка «Почему снимаете?». Что идёт в счёт, решает
// сервер: подтверждённые сделки и ответ «Продано на Торгане», прошедший проверку на накрутку.

/// «13 продаж на Торгане, 9 подтвердили покупатели»; у мастера, в работе и аренде — «сделки» и «клиенты» (word).
struct Sales: Codable, Hashable {
    let total: Int
    let confirmed: Int
    var word: String? = nil

    var deals: Bool { word != nil }
    static func noun(_ n: Int, deals: Bool) -> String {
        deals ? Fmt.plural(n, "сделка", "сделки", "сделок") : Fmt.plural(n, "продажа", "продажи", "продаж")
    }
    var title: String { "\(Fmt.number(total)) \(Self.noun(total, deals: deals)) на Торгане" }
    var note: String {
        let one = deals ? "клиент" : "покупатель", many = deals ? "клиенты" : "покупатели"
        if confirmed == 0 { return deals ? "по словам исполнителя" : "по словам продавца" }
        if confirmed == total { return total == 1 ? "подтвердил \(one)" : "все подтвердили \(many)" }
        return "\(Fmt.number(confirmed)) \(Fmt.plural(confirmed, "подтвердил \(one)", "подтвердили \(many)", "подтвердили \(many)"))"
    }
}

/// Идущее продвижение объявления (XL, рамка, метки): нужен только последний день. Непонятный ответ — просто «не идёт».
struct BoostRuns: Codable, Hashable {
    var until: Double? = nil
    private struct Run: Decodable { let status: String?; let endsAt: Double? }

    init(until: Double? = nil) { self.until = until }
    init(from decoder: Decoder) throws {
        until = (try? [Run](from: decoder))?.filter { $0.status == "active" }.compactMap(\.endsAt).max()
    }
}

/// Кто писал по объявлению — «Кому продали?».
struct RemoveBuyer: Decodable, Identifiable, Hashable {
    let conversationId: Int
    let name: String
    let avatar: String?
    let text: String?
    let at: Double?
    var id: Int { conversationId }
}
struct RemoveBuyers: Decodable { let items: [RemoveBuyer] }

struct RemoveResult: Decodable {
    let sales: Sales
    let counted: Bool
    let why: String?
    let asked: Bool?
}

/// Причина снятия — ключ сервера.
enum RemoveReason: String, CaseIterable {
    case here, elsewhere, keep, pause, other

    func title(deal: Bool) -> String {
        switch self {
        case .here: deal ? "Договорились на Торгане" : "Продано на Торгане"
        case .elsewhere: deal ? "Договорились в другом месте" : "Продано в другом месте"
        case .keep: deal ? "Больше не предлагаю" : "Больше не продаю"
        case .pause: "Сниму на время"
        case .other: "Другая причина"
        }
    }
    func note(deal: Bool) -> String {
        switch self {
        case .here: deal ? "+1 к вашим сделкам" : "+1 к вашим продажам"
        case .elsewhere: "В счёт на Торгане не идёт"
        case .keep: deal ? "Объявление уйдёт в Архив" : "Оставлю себе"
        case .pause: "Напомним через неделю"
        case .other: "Напишите пару слов"
        }
    }
}

/// Объявление, которое снимают.
struct RemoveItem: Identifiable, Hashable {
    let id: Int
    let title: String
    let price: String?
    let photo: String?
    /// Услуги, работа и аренда не «продаются» — «договорились».
    let deal: Bool
    /// Товар с цветами или размерами: снять можно и один вариант.
    let variants: Bool
    /// До какого времени идёт продвижение: снятие срок не останавливает.
    let paidUntil: Double?

    static func isDeal(_ category: String?, _ sub: String?) -> Bool {
        ["services", "jobs"].contains(category ?? "") || ["flats_rent", "daily", "rooms", "commercial"].contains(sub ?? "")
    }
    static func paid(_ promo: MyPromo?, _ boost: BoostRuns?, now: Double = Date().timeIntervalSince1970 * 1000) -> Double? {
        [promo?.status == "active" ? promo?.endsAt : nil, boost?.until].compactMap { $0 }.filter { $0 > now }.max()
    }
}

extension MyListing {
    var removal: RemoveItem {
        let deal = RemoveItem.isDeal(category, subcategory)
        return RemoveItem(id: id, title: title, price: price == nil ? nil : priceText, photo: photo, deal: deal, variants: !deal && variants != nil, paidUntil: RemoveItem.paid(promo, boost))
    }
}

extension ListingResponse {
    var removal: RemoveItem {
        let l = listing, deal = RemoveItem.isDeal(l.category, l.subcategory)
        return RemoveItem(id: l.id, title: l.title, price: l.price == nil ? nil : VariantText.price(l.sale?.price ?? l.price, unit: l.priceUnit, from: l.variants?.priceFrom == true),
                          photo: l.photos?.first, deal: deal, variants: !deal && l.variants != nil, paidUntil: RemoveItem.paid(promo, boost))
    }
}

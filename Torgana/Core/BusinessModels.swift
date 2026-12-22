import Foundation

// Ответы раздела «Для бизнеса» (тариф, витрина, проверка ИП, товарный знак, статистика магазина).

// MARK: - Для бизнеса (GET /api/my/business, /api/me/trademark, /api/my/shop/stats)

/// Раздел «Для бизнеса» (GET /api/my/business). Разбор терпимый: необязательные блоки и списки, которые не удалось
/// прочитать, пропускаются — экран показывает остальное, а не «Не загрузилось» (ошибка 7.12: id платежа — строка).
struct BizHub: Decodable {
    let plan: BizPlan?
    let prices: BizPrices?
    let biz: BizCheck?
    let shop: ShopInfo
    let pinned: [PinnedItem]?
    let promotions: [Promotion]?
    let payments: [Payment]?
    // 1.72.0: автопродление, бюджет «Магазина Про», сотрудники и автоответ, приглашения в чужие магазины.
    let auto: BizAuto?
    let budget: BizBudget?
    let tools: BizTools?
    let invites: [StaffInvite]
    /// 1.108.0: витрина на проверке у модератора — черновик, статус, причина возврата.
    let review: ShopReview?

    private enum K: String, CodingKey { case plan, prices, biz, shop, pinned, promotions, payments, auto, budget, tools, invites, review }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        plan = c.lenient(BizPlan.self, forKey: .plan)
        prices = c.lenient(BizPrices.self, forKey: .prices)
        biz = c.lenient(BizCheck.self, forKey: .biz)
        shop = c.lenient(ShopInfo.self, forKey: .shop) ?? ShopInfo()
        pinned = c.lossy(PinnedItem.self, forKey: .pinned)
        promotions = c.lossy(Promotion.self, forKey: .promotions)
        payments = c.lossy(Payment.self, forKey: .payments)
        auto = c.lenient(BizAuto.self, forKey: .auto)
        budget = c.lenient(BizBudget.self, forKey: .budget)
        tools = c.lenient(BizTools.self, forKey: .tools)
        invites = c.lossy(StaffInvite.self, forKey: .invites)
        review = c.lenient(ShopReview.self, forKey: .review)
    }
}
/// Витрина на проверке (сайт 1.108.0, lib/shop-review.js): pending — у модератора, rejected — вернули с причиной.
struct ShopReview: Decodable {
    let status: String
    let note: String?
    let draft: ShopInfo
}
/// Автопродление: сумма со скидкой, способ («Карта *4417»), когда спишем (конец срока).
struct BizAuto: Decodable { let on: Bool; let plan: String?; let months: Int?; let amount: Int?; let method: String?; let next: Double? }
/// Бюджет на продвижение: сколько осталось из total, когда обновится, на что потрачено.
struct BizBudget: Decodable {
    struct Item: Decodable, Identifiable { let id: String; let title: String; let amount: Int; let at: Double? }
    let total: Int
    let spent: Int
    let left: Int
    let renews: Double?
    let items: [Item]
}
struct BizTools: Decodable { let staff: Int; let invited: Int; let staffMax: Int; let autoReply: Bool }
/// Приглашение в чужой магазин (status invited) или магазин, где я уже сотрудник (active).
struct StaffInvite: Decodable, Identifiable { let id: Int; let status: String; let shop: StaffShop }
struct StaffShop: Decodable { let id: Int; let name: String; let avatar: String? }
/// Сотрудники магазина (GET /api/my/staff).
struct StaffList: Decodable {
    struct Item: Decodable, Identifiable { let id: Int; let status: String; let lastAt: Double?; let user: Person }
    struct Person: Decodable { let id: Int; let name: String; let email: String?; let avatar: String? }
    let items: [Item]
    let max: Int
}
/// Автоответ (GET/PUT /api/my/autoreply): часы — 7 дней с понедельника, [с, до] в минутах или null.
struct AutoReply: Codable {
    var on: Bool
    var text: String
    var hours: [[Int]?]
    var tz: String
    var zones: [String: String]?
    var allowed: Bool?
}
/// Шаблоны ответов (GET/PUT /api/my/replies).
/// place — место встречи продавца (сайт 1.119.0): кнопка «Место встречи» над полем ввода вставляет «Встретиться можно здесь: …».
struct ReplyList: Decodable { let items: [String]; let max: Int?; let readOnly: Bool?; var place: String? = nil }
struct BizPlan: Decodable { let id: String; let name: String; let until: Double; let trial: Bool? }
/// Заявка на проверку ИП или компании: status — pending, verified, rejected.
struct BizCheck: Decodable { let status: String; let kind: String?; let name: String?; let inn: String?; let ogrn: String?; let note: String?; let at: Double? }
struct ShopInfo: Decodable {
    var official: Bool?
    var cover: String?
    var about: String?
    var hours: String?
    var address: String?
    var site: String?
    var delivery: String?
}
struct PinnedItem: Decodable, Identifiable { let id: Int; let title: String }
struct Promotion: Decodable, Identifiable {
    let id: Int
    let listingId: Int?
    let title: String
    let status: String
    let endsAt: Double?
    let shows: Int?
    let clicks: Int?
    let note: String?
}
struct Payment: Decodable, Identifiable {
    /// Номер платежа — строка (UUID, как у ЮKassa), не число.
    let id: String
    let title: String
    let amount: Int
    let status: String
    let method: String?
    let refunded: Int?
    let createdAt: Double?
}

struct TrademarkResponse: Decodable {
    let trademark: Trademark?
    let code: String?
    let letter: String?
    let docs: [VerifyDoc]
    let kinds: [String: String]
}
struct Trademark: Decodable { let status: String; let number: String?; let name: String?; let until: Double?; let note: String?; let at: Double?; let live: Bool? }
struct VerifyDoc: Decodable, Identifiable { let id: Int; let kind: String; let kindName: String?; let mime: String?; let size: Int?; let name: String? }

struct ShopStats: Decodable {
    struct Sum: Decodable { let impressions: Int; let views: Int; let favs: Int }
    struct Day: Decodable { let day: String; let views: Int }
    struct Item: Decodable, Identifiable { let id: Int; let title: String; let photo: String?; let views: Int; let favs: Int }
    let totals: Sum
    let prev: Sum
    let daily: [Day]
    let listings: [Item]
    let active: Int?
    /// 1.72.0 («Магазин Про»): путь покупателя — показы → переходы → чаты → сделки.
    let funnel: Funnel?
    struct Funnel: Decodable { let impressions: Int; let views: Int; let chats: Int; let deals: Int }
}

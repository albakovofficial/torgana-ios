import Foundation

// Модерация → «Объявления» (renderListingsAdmin и /admin/l/:id сайта, lib/moderation.js): строки очереди,
// объявление «от и до», вкладки раздела и кнопки решения — те же, что у сайта (modButtons в admin.js).

/// Автопроверка: дубль, фото, цена, контакты; ref — похожее объявление.
struct AdminCheck: Decodable, Hashable {
    let kind: String?
    let text: String
    let ref: Int?
    var icon: String {
        ["duplicate": "arrow.triangle.2.circlepath", "photo": "photo", "price": "tag", "contacts": "bubble.left"][kind ?? ""] ?? "exclamationmark.triangle"
    }
}

/// Строка списка /api/admin/listings.
struct AdminQueueItem: Decodable, Identifiable {
    let id: Int
    let title: String
    let price: Int?
    let priceUnit: String?
    let category: String?
    let city: String?
    let photo: String?
    let status: String?
    let rejectFinal: Bool?
    let rejectReason: String?
    let appealText: String?
    let appealAt: Double?
    let flags: String?
    let checks: [AdminCheck]?
    let reports: Int?
    let updatedAt: Double?
    /// 1.104.0: на проверке после правки — «цена 3 500 ₽ → 2 900 ₽ · фото +2 · описание».
    let edited: String?
    let user: Author

    struct Author: Decodable { let id: Int; let name: String; let email: String?; let blocked: Bool? }
}

struct AdminQueuePage: Decodable { let items: [AdminQueueItem] }

/// Объявление «от и до»: GET /api/admin/listings/:id.
struct AdminListingPage: Decodable {
    let listing: Detail
    let seller: Seller
    let events: [Event]
    let reports: [Report]
    let next: Int?
    /// 1.104.0: что продавец изменил с последнего решения (вкладка «Изменения»); nil — не меняли.
    let edit: AdminEdit?

    struct Detail: Decodable {
        let id: Int
        let title: String
        let description: String?
        let category: String?
        let subcategory: String?
        let price: Int?
        let priceUnit: String?
        let city: String?
        let metro: String?
        let district: String?
        let condition: String?
        let delivery: Bool?
        let status: String?
        let views: Int?
        let createdAt: Double?
        let updatedAt: Double?
        let rejectReason: String?
        let rejectFinal: Bool?
        let appealText: String?
        let appealAt: Double?
        let photos: [String]
        let favCount: Int?
        let chats: Int?
        let matches: [Match]
        let checks: [AdminCheck]
        let needDoc: DocNeed?   // 1.144.0: документ на услугу
        let specs: [Spec]?
        let variants: ListingVariants?
        let video: String?
    }
    /// Совпадение со списком запрещённого: раздел правил и найденные слова (основы для подсветки).
    struct Match: Decodable, Hashable { let title: String; let words: [String] }
    struct Seller: Decodable {
        let id: Int
        let name: String
        let email: String?
        let phone: String?
        let avatar: String?
        let emailVerified: Bool?
        let blocked: Bool?
        let isAdmin: Bool?
        let counts: Counts
        let reportsAgainst: Int?
        struct Counts: Decodable { let total: Int; let active: Int; let pending: Int; let rejected: Int; let declined: Int? }
    }
    struct Person: Decodable { let id: Int; let name: String; let isAdmin: Bool? }
    struct Event: Decodable, Identifiable { let id: Int; let kind: String; let at: Double; let actor: Person?; let data: JSONValue? }
    struct Report: Decodable, Identifiable {
        let id: Int
        let reason: String
        let text: String?
        let at: Double?
        let user: Person?
        let resolvedAt: Double?
        let resolution: String?
    }
}

/// Вкладки раздела «Объявления»: ключ, название, счётчик из /api/admin/stats.
enum AdminListingTab: String, CaseIterable, Identifiable {
    case pending, reports, appeals, active, nodocs, rejected, declined, sold, archived
    var id: String { rawValue }
    var title: String {
        ["На проверке", "Жалобы", "Апелляции", "Опубликованные", "Без документов", "На исправлении", "Отклонённые", "Проданные", "Снятые"][Self.allCases.firstIndex(of: self) ?? 0]
    }
    /// Очереди — со счётчиком на вкладке.
    var counted: Bool { [.pending, .reports, .appeals, .nodocs, .declined].contains(self) }
    var empty: (String, String) {
        self == .pending ? ("Очередь пуста", "Все объявления проверены.") : ("Здесь пусто", "Нет объявлений в этом разделе.")
    }
}

/// Кнопки решения по состоянию объявления — как modButtons сайта. open — добавить «Открыть» ссылкой (в списке).
enum AdminDecision {
    static func actions(id: Int, status: String?, rejectFinal: Bool?, appealAt: Double?, reports: Int, open: Bool = false) -> [InboxAction] {
        var a: [InboxAction] = []
        let restore = { (t: String) in InboxAction(title: t, kind: .accent, post: "/api/admin/listings/\(id)/restore", ok: "Опубликовано") }
        switch status {
        case "pending":
            a += [restore("Опубликовать"), InboxAction(title: "На исправление", kind: .warn, ask: AdminAsk.fix(id)), InboxAction(title: "Отклонить", kind: .dangerLine, ask: AdminAsk.decline(id))]
        case "rejected":
            a.append(restore(appealAt != nil ? "Одобрить апелляцию" : "Опубликовать"))
            a.append(rejectFinal == true ? InboxAction(title: "На исправление", kind: .warn, ask: AdminAsk.fix(id)) : InboxAction(title: "Отклонить насовсем", kind: .dangerLine, ask: AdminAsk.decline(id)))
        case "active", "sold", "archived":
            a += [InboxAction(title: "На исправление", kind: .warn, ask: AdminAsk.fix(id)), InboxAction(title: "Отклонить", kind: .dangerLine, ask: AdminAsk.decline(id))]
        default: break
        }
        if appealAt != nil { a.append(InboxAction(title: "Отказать по апелляции", ask: AdminAsk.appealDeny(id))) }
        if reports > 0 { a.append(InboxAction(title: "Нарушений нет", ask: AdminAsk.dismissReports(id))) }
        if open { a.append(InboxAction(title: "Открыть", kind: .link, path: "/admin/l/\(id)")) }
        return a
    }
}

/// Название раздела и состояния — по справочнику приложения, как catName / CONDITION_LABEL сайта.
@MainActor
enum AdminNames {
    static func category(_ id: String?) -> String { AppState.shared.config?.category(id)?.name ?? (id ?? "") }
    static func sub(_ cat: String?, _ id: String?) -> String? { AppState.shared.config?.subs(cat).first { $0.id == id }?.name }
    static func condition(_ c: String?) -> String { ["new": "Новое", "used": "Б/у"][c ?? ""] ?? "Не указано" }
}

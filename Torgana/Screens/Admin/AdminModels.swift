import Foundation

// Модерация в приложении (1.5, решение владельца 15.12: «всё нативным, дизайн как сейчас»). Ответы тех же запросов,
// что у модерации сайта (admin*.js): /api/admin/stats, /users, /users/:id, очереди для «Ждут решения».


struct AdminBrief: Decodable, Hashable { let id: Int; let name: String; let avatar: String? }

// MARK: - Люди

struct AdminUserRow: Decodable, Identifiable, Hashable {
    let id: Int
    let name: String
    let avatar: String?
    var seen: AdminSeen? = nil   // в Торгане ли сейчас
    let email: String?
    let blocked: Bool?
    let isAdmin: Bool?
    let isOwner: Bool?
    let emailVerified: Bool?
    let listings: Int?
    let active: Int?
    let reports: Int?
    let bizPending: Bool?
    let tmPending: Bool?
    let shopPending: Bool?
    let pending: Int?
    let createdAt: Double?
    let deletedAt: Double?
    let deactivatedAt: Double?
    let off: AccountOff?
}

struct AdminUsersPage: Decodable {
    let total: Int
    let counts: [String: Int]
    let items: [AdminUserRow]
}

/// Начал регистрацию, но не закончил: ещё не человек Торганы — без карточки (сайт 1.141.0, lib/signup.js).
struct AdminSignup: Decodable, Identifiable {
    let id: Int
    let name: String
    let email: String
    let startedAt: Double?
    let remindedAt: Double?
    let expiresAt: Double?
    let letterError: String?
    /// code — не ввёл код, password — почта подтверждена, пароля нет, remind / reminded — напомним или напомнили письмом.
    let stage: String?
}
struct AdminSignupsPage: Decodable { let total: Int; let items: [AdminSignup] }

/// Фильтры списка людей — как USER_TILES и USER_CHIPS сайта (admin-users.js): главные числа — плитками, редкие списки — кнопками.
/// «Бизнес» — вкладка раздела, а не фильтр.
enum AdminUserFilter: String, CaseIterable, Identifiable {
    case all, new, selling, signups, nomail, reported, blocked, modoff, leaving, hidden, admins, deleted, demo, biz
    static let tiles: [AdminUserFilter] = [.all, .new, .selling, .signups]
    static let chips: [AdminUserFilter] = [.nomail, .reported, .blocked, .modoff, .leaving, .hidden, .admins, .deleted, .demo]
    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: "Всего людей"
        case .new: "Новые"
        case .selling: "Продают сейчас"
        case .signups: "Не закончили"
        case .nomail: "Почта не подтверждена"
        case .modoff: "Удалены модератором"
        case .leaving: "Удаляют аккаунт"
        case .hidden: "Скрыли профиль"
        case .deleted: "Стёрты навсегда"
        case .demo: "Примеры"
        case .reported: "С жалобами"
        case .biz: "Заявки бизнеса"
        case .blocked: "Заблокированные"
        case .admins: "Модераторы"
        }
    }
    /// Подпись под числом на плитке.
    var sub: String {
        switch self {
        case .all: "без стёртых"
        case .new: "за 7 дней"
        case .selling: "есть объявления"
        case .signups: "регистрацию"
        default: ""
        }
    }
}

// MARK: - Карточка пользователя

struct AdminUserData: Decodable {
    let user: AdminUser
    let counts: [String: Int]
    let listings: [AdminListing]
    let reports: Reports
    let support: Support?
    let services: Services?
    let log: [AdminLogItem]

    struct Reports: Decodable { let against: [AdminReport]; let by: [AdminReport] }
    struct Support: Decodable { let thread: Int; let messages: Int; let waiting: Bool }
    struct Services: Decodable { let promos: [Service]; let boosts: [Service] }
    struct Service: Decodable { let id: Int }
}

struct AdminUser: Decodable {
    let id: Int
    let name: String
    let avatar: String?
    var seen: AdminSeen? = nil
    let email: String?
    var emailPending: MailPending? = nil   // 1.160.0: администратор меняет почту, ждём кнопки в письме
    let phone: String?
    let emailVerified: Bool?
    let blocked: Bool?
    let blockReason: String?
    let blockedAt: Double?
    let deactivatedAt: Double?
    let deletedAt: Double?
    let off: AccountOff?
    let isAdmin: Bool?
    let isOwner: Bool?
    let rep: SellerFacts?
    /// 21.12: оценка скрыта за накрутку — до когда и за что.
    let fraud: Fraud?
    let business: BizCheck?
    var serviceDocs: [AdminUserDoc]? = nil   // 1.144.0
    let trademark: Trademark?
    let tmReview: TmReview?
    let plan: Plan?
    let shop: Shop?
    /// Пункты проверки бизнеса: без всех отметок сервер не подтвердит (1.108.0).
    let bizChecks: [String: String]?
    let shopReview: ShopReview?
    let company: Company?

    struct MailPending: Decodable { let email: String; let until: Double }
    struct ShopReview: Decodable {
        let status: String; let note: String?; let at: Double?; let diff: [Diff]
        struct Diff: Decodable { let key: String; let label: String; let was: String?; let now: String? }
    }
    /// Подтверждение почты и сайта компании — без него галочку бренда не выдать (1.109.0).
    struct Company: Decodable { let emailOk: Bool?; let domainOk: Bool?; let email: String?; let domain: String? }
    struct Fraud: Decodable { let until: Double; let note: String? }
    struct Trademark: Decodable { let status: String; let number: String; let name: String; let until: Double?; let note: String?; let live: Bool? }
    struct TmReview: Decodable {
        let code: String?
        let docs: [Doc]
        let checks: [String: String]
        let fips: String?
        let sameNumber: [Other]
        let sameInn: [Other]
        struct Doc: Decodable, Identifiable { let id: Int; let kindName: String?; let name: String?; let mime: String?; let at: Double? }
        struct Other: Decodable, Identifiable { let id: Int; let name: String; let email: String? }
    }
    struct Plan: Decodable { let name: String; let until: Double?; let trial: Bool? }
    struct Shop: Decodable { let about: String?; let cover: String?; let site: String? }
}

struct AdminListing: Decodable, Identifiable {
    let id: Int
    let title: String
    let price: Int?
    let priceUnit: String?
    let city: String?
    let photo: String?
    let status: String?
    let rejectFinal: Bool?
    let rejectReason: String?
    let reports: Int?
    let updatedAt: Double?
}

struct AdminReport: Decodable, Identifiable {
    let id: Int
    let reason: String
    let text: String?
    let at: Double?
    let resolvedAt: Double?
    let resolution: String?
    let listing: Ref
    let from: AdminBrief?
    struct Ref: Decodable { let id: Int; let title: String }
}

struct AdminLogItem: Decodable, Identifiable {
    let id: Int
    let at: Double
    let action: String
    let data: JSONValue?
    let admin: AdminBrief?
    let listing: Ref?
    let user: AdminBrief?
    struct Ref: Decodable { let id: Int; let title: String }

    /// Причина или комментарий из записи журнала.
    var reason: String? {
        for k in ["reason", "comment", "text"] { if case .string(let s)? = data?[k], !s.isEmpty { return s } }
        return nil
    }
}

/// Статусы объявлений — как STATUS_LABEL сайта; у отклонённых насовсем — «Отклонено».
enum AdminStatus {
    static func label(_ status: String?, final: Bool?) -> String {
        if status == "rejected" && final == true { return "Отклонено" }
        return ["pending": "На проверке", "scheduled": "Запланировано", "active": "Опубликовано", "rejected": "На исправлении",
                "sold": "Продано", "archived": "Снято", "deleted": "Удалено автором"][status ?? ""] ?? (status ?? "")
    }
}

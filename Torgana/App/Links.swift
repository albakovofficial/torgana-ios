import Foundation

// Адреса сайта → экраны приложения. Один разбор для всего: ссылки в приложении, push, уведомления, Universal Links
// (сайт открывает в приложении любой путь, кроме /api, /.well-known и /uploads — apple-app-site-association),
// ссылки torgana://. Все разделы — экраны приложения; адрес, которого эта версия не знает, — экран .unknown.

/// Экран в стопке вкладки.
enum Route: Hashable {
    case listing(Int)
    case search(SearchQuery)
    case chat(Int)
    /// Поддержка: открытый вопрос или чистый лист; новый вопрос (about — к чему он: l12, u5); чат вопроса; архив.
    case support, supportNew(about: String?), supportQuestion(Int), supportArchive
    case notices
    case edit(Int)
    case user(Int)
    case settings(SettingsSection)
    case business(BizSection)
    /// Статистика своего объявления.
    case listingStats(Int)
    /// Подписки: продавцы и их свежие объявления.
    case following
    /// Свои сделки: засчитаны, на проверке, не засчитаны — и почему (1.77.0).
    case myDeals
    /// Награды, коллекция и «Моё оформление»; примерка вещи; новогодняя коллекция.
    case style(StyleTab)
    case tryOn(StyleKind, String)
    case season
    /// «Город» — объёмная карта с домами, точкой человека и товарами (1.01.2027, пробная сборка).
    case city
    /// Помощь, её темы и документы (/page/help, /page/safety, /page/rules…).
    case page(String)
    case forgot
    /// Новый пароль по ссылке из письма.
    case reset(token: String)
    /// Ссылка из письма: подтверждение почты или отписка.
    case mail(MailLink)
    /// Модерация (1.5, решение владельца 15.12 — нативно): пульт, люди, карточка пользователя.
    case admin(AdminRoute)
    /// Адрес, которого эта версия приложения не знает: экран с кнопкой «Открыть на сайте».
    case unknown(String)
}

/// Экраны модерации в приложении.
enum AdminRoute: Hashable {
    case hub
    /// «Ждут решения» списком (отбор: listings, support, deals, biz) и «Разобрать» — стопкой по одной.
    case tasks(String), stack
    case users(AdminUserFilter)
    case user(Int)
    /// «Объявления»: вкладка раздела (на проверке, жалобы, апелляции, все статусы).
    case listings(AdminListingTab)
    /// Проверка объявления «от и до».
    case listing(Int)
    /// «Люди»: сделки (жалобы и подозрительные), чаты с поддержкой, обращения в поддержку.
    case trades, chats, chat(Int), support, supportThread(Int)
    /// «Статистика»: сводка (dash), «Продажи» (sales), «Посещаемость» (audience), «Откуда приходят» (sources).
    case stats(String)
    /// «Настройки» и их разделы; money — платежи (payments), реклама (ads, «ads:7» — с выбранным пользователем), оплата (billing).
    case settings, money(String), log, notify, mail, apns, seo, backup, demo, news, site
    /// Подтверждение устройства кодом из письма (защита входа в модерацию).
    case device
}

/// Ссылка из письма: /verify?token=… или /unsubscribe?t=…&k=…
struct MailLink: Hashable {
    enum Kind: String { case verify, unsubscribe }
    let kind: Kind
    let params: [String: String]
}

/// Куда ведёт адрес: вкладка и стопка экранов в ней, экран поверх текущей вкладки или окно входа.
enum SiteLink: Equatable {
    /// Вкладка с этими экранами; list — что открыть в профиле: статус своих объявлений или «reviews» («Отзывы и сделки»).
    case tab(Tab, [Route], list: String? = nil)
    /// Экран поверх открытой вкладки.
    case push(Route)
    case login(register: Bool)
    /// Кнопка из письма «Остался один шаг»: сразу ввод кода.
    case confirm(String)

    private static let business: [String: BizSection] = ["": .hub, "shop": .shop, "stats": .stats, "staff": .staff, "replies": .replies]

    /// /style — награды, /style/col, /style/my, /style/season, /style/try/frame/dragon — примерка.
    private static func style(_ p: [String]) -> SiteLink {
        if p.first == "season" { return .tab(.profile, [.season]) }
        if p.count > 2, p[0] == "try", let k = StyleKind(rawValue: p[1]) { return .tab(.profile, [.style(.col), .tryOn(k, p[2])]) }
        return .tab(.profile, [.style(StyleTab(rawValue: p.first ?? "") ?? .win)])
    }

    static func resolve(_ raw: String) -> SiteLink {
        let clean = raw.hasPrefix("/") ? raw : "/" + raw
        guard let comps = URLComponents(string: clean) else { return .push(.unknown(clean)) }
        let path = comps.path.count > 1 && comps.path.hasSuffix("/") ? String(comps.path.dropLast()) : (comps.path.isEmpty ? "/" : comps.path)
        let hash = comps.fragment ?? ""
        let q = Dictionary((comps.queryItems ?? []).compactMap { i in i.value.map { (i.name, $0) } }, uniquingKeysWith: { a, _ in a })
        let parts = path.split(separator: "/").map(String.init)
        let id = parts.count > 1 ? Int(parts[1].split(separator: "-").first ?? "") : nil

        switch parts.first ?? "" {
        case "": return .tab(.home, [], list: q["tab"])
        case "city": return .push(.city)   // адрес приложения: на сайте «Города» нет
        case "favorites": return .tab(.favorites, [])
        case "notices": return .tab(.profile, [.notices])  // уведомления: адрес приложения (у сайта своей страницы нет)
        case "style": return style(Array(parts.dropFirst()))
        case "new": return .tab(.post, [], list: q["draft"])   // черновик, который продолжаем
        case "edit": if let id { return .push(.edit(id)) }
        case "l": if let id { return .push(.listing(id)) }
        case "u": if let id { return .push(.user(id)) }
        case "search": return .push(.search(SearchQuery(params: q)))
        case "c" where parts.count > 1:
            var s = SearchQuery(params: q)
            s.category = parts[1]
            if parts.count > 2 { s.sub = parts[2] }
            return .push(.search(s))
        case "messages":
            if parts.count == 1 { return .tab(.messages, []) }
            if parts[1] == "support" {
                if let t = Int(q["t"] ?? "") { return .tab(.messages, [.supportQuestion(t)]) }
                if q["list"] != nil { return .tab(.messages, [.supportArchive]) }
                return .tab(.messages, [q["new"] != nil || q["about"] != nil ? .supportNew(about: q["about"]) : .support])
            }
            if let id { return .tab(.messages, [.chat(id)]) }
        case "profile": return profile(Array(parts.dropFirst()), hash: hash, status: q["status"])
        case "business": return .tab(.profile, [.business(.hub)])
        case "pay": return .tab(.profile, [.business(.hub), .business(.payments)])
        case "page" where parts.count > 1:
            return parts[1] == "business" ? .tab(.profile, [.business(.hub)]) : .push(.page(parts[1]))
        case "login": return .login(register: false)
        case "register": return .login(register: true)
        case "forgot": return .push(.forgot)
        case "reset": return .push(.reset(token: q["token"] ?? ""))
        case "verify": return .push(.mail(MailLink(kind: .verify, params: q)))
        case "unsubscribe": return .push(.mail(MailLink(kind: .unsubscribe, params: q)))
        case "confirm" where q["k"] != nil: return .confirm(q["k"] ?? "")
        case "confirm": return .tab(.home, [])    // подтверждение почты после регистрации — его ведёт сам экран входа
        case "admin":
            if parts.count > 2, parts[1] == "u", let uid = Int(parts[2]) { return .push(.admin(.user(uid))) }
            if parts.count > 2, parts[1] == "l", let lid = Int(parts[2]) { return .push(.admin(.listing(lid))) }
            if parts.count == 2, parts[1] == "device" { return .push(.admin(.device)) }
            guard parts.count == 1 else { break }
            switch q["status"] ?? (q["f"] == nil ? "home" : "tasks") {
            case "home": return .push(.admin(.hub))
            case "tasks": return .push(.admin(.tasks(InboxFilter.key(q["f"]))))   // и «/admin?f=people» из push об отзыве
            case "do": return .push(.admin(.stack))
            case "users": return .push(.admin(.users(AdminUserFilter(rawValue: q["f"] ?? "") ?? .all)))
            case "biz": return .push(.admin(.users(.biz)))
            case "rep": return .push(.admin(.trades))   // «Сделки и отзывы»: адрес /admin?status=rep — как на сайте
            case "chats": return .push(.admin(Int(q["c"] ?? "").map { .chat($0) } ?? .chats))
            case "support": return .push(.admin(Int(q["t"] ?? "").map { .supportThread($0) } ?? .support))
            case "dash", "sales", "audience", "sources": return .push(.admin(.stats(q["status"] ?? "dash")))
            case "payments", "billing": return .push(.admin(.money(q["status"] ?? "payments")))
            case "ads": return .push(.admin(.money(q["u"].map { "ads:\($0)" } ?? "ads")))
            case "settings": return .push(.admin(.settings))
            case "log": return .push(.admin(.log))
            case "notify": return .push(.admin(.notify))
            case "mail": return .push(.admin(.mail))
            case "apns": return .push(.admin(.apns))
            case "seo": return .push(.admin(.seo))
            case "backup": return .push(.admin(.backup))
            case "demo": return .push(.admin(.demo))
            case "news": return .push(.admin(.news))
            case "site": return .push(.admin(.site))
            case let s: if let t = AdminListingTab(rawValue: s) { return .push(.admin(.listings(t))) }
            }
        default: break
        }
        return .push(.unknown(clean))
    }

    /// /profile/… — всё в вкладке «Профиль».
    private static func profile(_ p: [String], hash: String, status: String?) -> SiteLink {
        switch p.first ?? "" {
        case "", "listings": return .tab(.profile, [], list: status)
        case "reviews", "reputation": return .tab(.profile, [], list: "reviews")   // «Отзывы и сделки»; /profile/reputation — старые ссылки
        case "following": return .tab(.profile, [.following])
        case "deals": return .tab(.profile, [.myDeals]) // экран приложения; на сайте этот список — внизу /profile/reputation
        case "stats":
            if p.count > 1, let id = Int(p[1]) { return .tab(.profile, [.listingStats(id)]) }
            return .tab(.profile, [])
        case "settings":
            // Разделы настроек сайта (#якорь) → родные экраны.
            return .tab(.profile, [.settings(SettingsSection(hash: hash) ?? .profile)])
        case "business":
            let s = business[p.count > 1 ? p[1] : ""] ?? .hub
            return .tab(.profile, s == .hub ? [.business(.hub)] : [.business(.hub), .business(s)])
        default: return .tab(.profile, [])
        }
    }
}

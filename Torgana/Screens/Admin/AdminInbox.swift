import SwiftUI

// «Ждут решения» (admin-inbox.js сайта): все задачи вперемешку по срочности — позвали поддержку, споры, вопросы
// в поддержку, рассылки, жалобы, подозрительные сделки, проверка, апелляции, бизнес. Данные — те же запросы.

struct InboxData: Decodable {
    struct Who: Decodable { let name: String?; var id: Int? = nil }
    struct Chats: Decodable { let cases: [Case] }
    struct Case: Decodable { let id: Int; let kind: String?; let status: String?; let at: Double?; let listing: String?; let author: Who?; let target: Who?; let conversationId: Int?; let reason: String? }
    struct Trades: Decodable { let issues: [Issue]; let deals: [Deal]; let reviews: [Review]?; var sales: [SalesCheck]? = nil }
    /// 31.12 (сайт 1.159.0): счётчик «Продано на Торгане» растёт подозрительно.
    struct SalesCheck: Decodable { let id: Int; let at: Double?; let whyText: String?; let seller: Who?; let total: Int; let confirmed: Int; let month: Int? }
    /// 21.12: отзыв о продавце или ответ продавца на проверке.
    struct Review: Decodable { let id: Int; let part: String; let stars: Int; let tags: [String]; let text: String; let reply: String; let at: Double?; let author: Who?; let seller: Who?; let conversationId: Int? }
    struct Issue: Decodable { let id: Int; let at: Double?; let reason: String?; let author: Who?; let target: Who?; let targetRole: String?; let title: String?; let text: String?; let reply: String?; let conversationId: Int? }
    struct Deal: Decodable { let id: Int; let at: Double?; let title: String?; let seller: Who?; let buyer: Who?; let conversationId: Int?; let flagText: String? }
    struct Support: Decodable { let items: [Thread] }
    struct Thread: Decodable { let id: Int; let updatedAt: Double?; let user: Who?; let pro: Bool?; let lastBody: String?; let waiting: Bool? }
    struct Listings: Decodable { let items: [Listing] }
    struct Listing: Decodable {
        let id: Int; let title: String; let price: Int?; let priceUnit: String?; let city: String?; let user: Who?; let updatedAt: Double?; let photo: String?
        let reports: Int?; let flags: String?; let checks: [Check]?; let appealAt: Double?; let rejectReason: String?; let appealText: String?
        let edited: String?   // 1.104.0: что продавец изменил после решения
        struct Check: Decodable { let text: String? }
    }
}

/// Вид задачи: подпись, значок и его мягкий цвет, группа отбора.
enum InboxKind: Int, CaseIterable {
    case help, issue, support, spam, report, deal, sales, review, pending, appeal, biz

    var title: String {
        ["Позвали поддержку", "Спор по сделке", "Вопрос в поддержку", "Рассылка", "Жалоба", "Проверить сделку", "Подозрительные продажи", "Отзыв", "Проверка", "Апелляция", "Бизнес"][rawValue]
    }
    var icon: String {
        ["headphones", "person.2.fill", "bubble.left.fill", "megaphone.fill", "flag.fill", "person.2.fill", "bag.fill", "star.fill", "tray.full.fill", "arrowshape.turn.up.left.fill", "building.2.fill"][rawValue]
    }
    var soft: Soft {
        switch self {
        case .help, .issue: .rose
        case .support, .biz: .lav
        case .pending: .blue
        default: .sand
        }
    }
    /// Отбор ленты (InboxFilter).
    var group: String {
        switch self {
        case .report, .pending, .appeal: "listings"
        case .help, .support, .spam: "support"
        case .issue, .deal, .sales, .review: "deals"
        case .biz: "biz"
        }
    }
}

/// Кнопка задачи: ссылка, запрос сразу или окно с причиной.
struct InboxAction: Identifiable {
    /// warn — «На исправление», жёлтая; dangerLine — «Отклонить», светло-красная: цвета решений везде одни. danger — красная заливка.
    enum Kind { case accent, soft, warn, danger, dangerLine, link }
    let id = UUID()
    let title: String
    var kind: Kind = .soft
    var path: String? = nil
    var post: String? = nil
    var body: [String: JSONValue] = [:]
    var ok = "Готово"
    var ask: ReasonAsk? = nil
}

struct InboxTask: Identifiable {
    let id = UUID()
    let kind: InboxKind
    let at: Double
    let title: String
    let meta: String
    let actions: [InboxAction]
    var flag: String? = nil
    var warn = false
    var note: String? = nil
    var quote: String? = nil
    /// «На проверке» (вариант B 16.12): строка AdminPendingRow вместо общей карточки.
    var pending: PendingInfo? = nil

    struct PendingInfo { let id: Int; let photo: String?; let price: String; let meta: String; let flags: String?; let checks: [String]; var edited: String? = nil; var uid = 0; var author = "" }
}

extension InboxTask {
    /// Одна и та же задача после перезагрузки: вид и адрес её решения.
    var key: String {
        if let p = pending { return "\(kind.rawValue)|l\(p.id)" }
        guard let a = actions.first else { return "\(kind.rawValue)|\(title)" }
        let to: String = a.post ?? a.ask?.url ?? a.path ?? title
        return "\(kind.rawValue)|\(to)"
    }
    /// Объявление, о котором задача: в стопке показываем его фото и описание.
    var listing: Int? {
        if let p = pending { return p.id }
        let page = "/admin/l/"
        guard let path = actions.compactMap(\.path).first(where: { $0.hasPrefix(page) }) else { return nil }
        return Int(path.dropFirst(page.count))
    }
    /// Решения для стопки «Разобрать»: у «на проверке» — те же три, что в строке очереди; спокойное — первым.
    var decisions: [InboxAction] {
        if let p = pending { return AdminDecision.actions(id: p.id, status: "pending", rejectFinal: nil, appealAt: nil, reports: 0) }
        let list = actions.filter { $0.kind != .link }
        guard list.count > 2 else { return list }
        let rank: [InboxAction.Kind: Int] = [.accent: 0, .soft: 1, .warn: 2, .dangerLine: 3, .danger: 3]
        return list.sorted { (rank[$0.kind] ?? 9) < (rank[$1.kind] ?? 9) }
    }
}

enum InboxBuilder {
    static func tasks(chats: InboxData.Chats, trades: InboxData.Trades, support: InboxData.Support, reports: InboxData.Listings,
                      pending: InboxData.Listings, appeals: InboxData.Listings, biz: AdminUsersPage) -> [InboxTask] {
        var out: [InboxTask] = []
        let chat = { (id: Int?) in "/admin?status=chats&c=\(id ?? 0)" }
        let meta = { (i: InboxData.Listing, extra: String?) in
            [i.price.map { Fmt.price($0, unit: i.priceUnit) }, i.city, i.user?.name, extra].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        }
        for c in chats.cases where c.status == "open" {
            if c.kind == "help" {
                out.append(InboxTask(kind: .help, at: c.at ?? 0, title: c.listing ?? "Объявление удалено",
                                     meta: "\(c.author?.name ?? "Участник") → \(c.target?.name ?? "") · диалог № \(c.conversationId ?? 0)",
                                     actions: [InboxAction(title: "Открыть чат", kind: .accent, path: chat(c.conversationId)),
                                               InboxAction(title: "Решено", post: "/api/admin/chats/\(c.conversationId ?? 0)/close", ok: "Закрыто")]))
            } else {
                out.append(InboxTask(kind: .spam, at: c.at ?? 0, title: c.target?.name ?? "Рассылка", meta: c.reason ?? "",
                                     actions: [InboxAction(title: "Снять запрет", kind: .accent, post: "/api/admin/chats/cases/\(c.id)", body: ["decision": .string("approved")], ok: "Запрет снят"),
                                               InboxAction(title: "Оставить", post: "/api/admin/chats/cases/\(c.id)", body: ["decision": .string("dismissed")], ok: "Запрет истечёт сам"),
                                               InboxAction(title: "Чат", kind: .link, path: chat(c.conversationId))]))
            }
        }
        for r in trades.issues {
            let role = ["seller": "продавца", "buyer": "покупателя"][r.targetRole ?? ""] ?? ""
            out.append(InboxTask(kind: .issue, at: r.at ?? 0, title: "«\(r.reason ?? "")»",
                                 meta: "\(r.author?.name ?? "") → на \(role) \(r.target?.name ?? "") · «\(r.title ?? "")»",
                                 actions: [InboxAction(title: "Жалоба верна", kind: .danger, ask: ReasonAsk(title: "Подтвердить жалобу",
                                                hint: "Коротко — что подтвердилось. Увидят обе стороны; жалоба будет видна в профиле год.", url: "/api/admin/issues/\(r.id)",
                                                ok: "Подтвердить", placeholder: "Что подтвердилось", extra: ["decision": .string("confirm")])),
                                           InboxAction(title: "Не подтвердилась", ask: ReasonAsk(title: "Жалоба не подтвердилась", hint: "Комментарий увидит автор жалобы — можно не писать.",
                                                url: "/api/admin/issues/\(r.id)", ok: "Готово", minText: 0, placeholder: "Комментарий — необязательно", danger: false, extra: ["decision": .string("dismiss")])),
                                           InboxAction(title: "Чат", kind: .link, path: chat(r.conversationId))],
                                 note: r.text.map { $0 + (r.reply == nil ? " — вторая сторона ещё не объяснилась" : "") }, quote: r.reply.map { "Ответ: \($0)" }))
        }
        for t in support.items where t.waiting == true {
            out.append(InboxTask(kind: .support, at: t.updatedAt ?? 0, title: t.user?.name ?? "Пользователь", meta: t.pro == true ? "Магазин Про · ждёт ответа" : "Ждёт ответа",
                                 actions: [InboxAction(title: "Ответить", kind: .accent, path: "/admin?status=support&t=\(t.id)")], note: t.lastBody))
        }
        for i in reports.items {
            let n = i.reports ?? 0
            out.append(InboxTask(kind: .report, at: i.updatedAt ?? 0, title: i.title, meta: meta(i, "\(n) \(Fmt.plural(n, "жалоба", "жалобы", "жалоб"))"),
                                 actions: [InboxAction(title: "На исправление", kind: .warn, ask: AdminAsk.fix(i.id)), InboxAction(title: "Отклонить", kind: .dangerLine, ask: AdminAsk.decline(i.id)),
                                           InboxAction(title: "Нарушений нет", ask: AdminAsk.dismissReports(i.id)), InboxAction(title: "Открыть", kind: .link, path: "/admin/l/\(i.id)")]))
        }
        for x in trades.deals {
            out.append(InboxTask(kind: .deal, at: x.at ?? 0, title: "«\(x.title ?? "")»", meta: "\(x.seller?.name ?? "") ← \(x.buyer?.name ?? "")",
                                 actions: [InboxAction(title: "Засчитать", kind: .accent, post: "/api/admin/deals/\(x.id)", body: ["decision": .string("count")], ok: "Засчитана"),
                                           InboxAction(title: "Не засчитывать", post: "/api/admin/deals/\(x.id)", body: ["decision": .string("drop")], ok: "Не засчитана"),
                                           InboxAction(title: "Чат", kind: .link, path: chat(x.conversationId))], flag: x.flagText, warn: true))
        }
        for x in trades.sales ?? [] {
            out.append(InboxTask(kind: .sales, at: x.at ?? 0, title: x.seller?.name ?? "Продавец",
                                 meta: "\(x.total) \(Sales.noun(x.total, deals: false)) в счёте, подтверждено \(x.confirmed). За 30 дней отметок «Продано»: \(x.month ?? 0)",
                                 actions: [InboxAction(title: "Всё в порядке", kind: .accent, post: "/api/admin/sales/\(x.id)", body: ["decision": .string("ok")], ok: "Продажи остаются"),
                                           InboxAction(title: "Не засчитывать", kind: .dangerLine, post: "/api/admin/sales/\(x.id)", body: ["decision": .string("drop")], ok: "Остались только подтверждённые"),
                                           InboxAction(title: "Открыть", kind: .link, path: "/admin/u/\(x.seller?.id ?? 0)")], flag: x.whyText, warn: true))
        }
        for x in trades.reviews ?? [] {
            let reply = x.part == "reply"
            let stars = String(repeating: "★", count: x.stars) + String(repeating: "☆", count: max(0, 5 - x.stars))
            out.append(InboxTask(kind: .review, at: x.at ?? 0, title: reply ? "Ответ продавца \(x.seller?.name ?? "")" : "\(stars) — о продавце \(x.seller?.name ?? "")",
                                 meta: reply ? "На отзыв \(x.author?.name ?? "")" : (["От \(x.author?.name ?? "")"] + (x.tags.isEmpty ? [] : [x.tags.joined(separator: ", ")])).joined(separator: " · "),
                                 actions: [InboxAction(title: "Опубликовать", kind: .accent, post: "/api/admin/reviews/\(x.id)", body: ["decision": .string("ok")], ok: "Опубликовано"),
                                           InboxAction(title: "Отклонить", ask: ReasonAsk(title: reply ? "Отклонить ответ" : "Отклонить отзыв",
                                                hint: reply ? "Причину увидит продавец — он сможет ответить снова." : "Причину увидит автор — он сможет исправить отзыв.",
                                                url: "/api/admin/reviews/\(x.id)", ok: "Отклонить", reasons: Stars.rejectReasons, placeholder: "Причина", extra: ["decision": .string("reject")])),
                                           InboxAction(title: "Чат", kind: .link, path: chat(x.conversationId))],
                                 quote: "«\(reply ? x.reply : x.text)»"))
        }
        for i in pending.items {
            // Причина и решение — в самой строке (AdminPendingRow); пустые flags («») — не «Похоже на запрещённое:».
            let who = [i.user?.name, i.city, adminAgo(i.updatedAt ?? 0)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            out.append(InboxTask(kind: .pending, at: i.updatedAt ?? 0, title: i.title, meta: who, actions: [],
                                 pending: .init(id: i.id, photo: i.photo, price: i.price.map { Fmt.price($0, unit: i.priceUnit) } ?? "", meta: who,
                                                flags: i.flags, checks: (i.checks ?? []).compactMap(\.text), edited: i.edited, uid: i.user?.id ?? 0, author: i.user?.name ?? "")))
        }
        for i in appeals.items {
            out.append(InboxTask(kind: .appeal, at: i.appealAt ?? 0, title: i.title, meta: "На исправлении: \(i.rejectReason.map { "«\($0)»" } ?? "причина не указана")",
                                 actions: [InboxAction(title: "Одобрить", kind: .accent, post: "/api/admin/listings/\(i.id)/restore", ok: "Опубликовано"),
                                           InboxAction(title: "Отказать", ask: AdminAsk.appealDeny(i.id)), InboxAction(title: "Открыть", kind: .link, path: "/admin/l/\(i.id)")],
                                 quote: i.appealText.map { "«\($0)»" }))
        }
        for u in biz.items {
            let what = [u.bizPending == true ? "Статус продавца" : nil, u.tmPending == true ? "Галочка бренда" : nil, u.shopPending == true ? "Витрина магазина" : nil].compactMap { $0 }.joined(separator: " · ")
            out.append(InboxTask(kind: .biz, at: 0, title: u.name, meta: what, actions: [InboxAction(title: "Проверить", kind: .accent, path: "/admin/u/\(u.id)")]))
        }
        // По срочности — вид задачи, внутри — кто дольше ждёт.
        return out.sorted { $0.kind.rawValue != $1.kind.rawValue ? $0.kind.rawValue < $1.kind.rawValue : $0.at < $1.at }
    }

    private static func listings(_ s: String) async throws -> InboxData.Listings {
        try await API.shared.get("/api/admin/listings", query: ["status": s])
    }

    static func load() async throws -> [InboxTask] {
        let api = API.shared
        async let chats: InboxData.Chats = api.get("/api/admin/chats")
        async let trades: InboxData.Trades = api.get("/api/admin/trades")
        async let support: InboxData.Support = api.get("/api/admin/support")
        async let reports = listings("reports")
        async let pending = listings("pending")
        async let appeals = listings("appeals")
        async let biz: AdminUsersPage = api.get("/api/admin/users", query: ["f": "biz"])
        return try await tasks(chats: chats, trades: trades, support: support, reports: reports, pending: pending, appeals: appeals, biz: biz)
    }
}

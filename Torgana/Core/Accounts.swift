import Foundation

// Несколько аккаунтов на одном iPhone (решение 26.11: шторка из профиля + долгое нажатие на вкладку «Профиль»).
// Сессия каждого вошедшего аккаунта хранится в Связке ключей; переключение — без пароля: его сессия становится
// текущей (родные экраны, страницы сайта). «Добавить аккаунт» не выходит из текущего на сервере — к нему можно
// вернуться. Непрочитанные у остальных — запросом /api/me с их сессией, не трогая текущую.
// Аккаунт, которого больше нет (вышли, удалили профиль навсегда или временно, вход истёк), сразу убирается из списка,
// а приложение переходит в следующий сохранённый — без повторного входа (lost).
@MainActor
final class Accounts: ObservableObject {
    static let shared = Accounts()

    struct Saved: Codable, Identifiable, Hashable {
        let id: Int
        var name: String
        var avatar: String?
        var email: String?
        var verified: Bool?
        var sid: String
        var exp: Double
    }

    @Published private(set) var list: [Saved] = []
    /// Непрочитанные сообщения и уведомления остальных аккаунтов.
    @Published private(set) var unread: [Int: Int] = [:]
    /// Пока добавляют аккаунт — в какой вернуться, если вход закрыли.
    private(set) var addingFrom: Int?

    private init() {
        list = Keychain.read("accounts").flatMap { try? JSONDecoder().decode([Saved].self, from: $0) } ?? []
    }

    private func save() {
        if let d = try? JSONEncoder().encode(list) { Keychain.write("accounts", d) }
    }

    var others: [Saved] { list.filter { $0.id != AppState.shared.me?.id } }

    /// Профиль загрузился — запомнить аккаунт и его текущую (возможно, продлённую) сессию.
    func remember(_ me: Me) {
        guard let c = CookieSync.shared.current else { return }
        let a = Saved(id: me.id, name: me.name, avatar: me.avatar, email: me.email,
                      verified: me.badges?.official == true || me.badges?.shop == true || me.badges?.tm != nil, sid: c.value, exp: c.expires)
        if let i = list.firstIndex(where: { $0.id == me.id }) {
            if list[i] != a { list[i] = a; save() }
        } else {
            list.append(a)
            save()
        }
        addingFrom = nil
    }

    /// Убрать из списка («Убрать из списка» в шторке).
    func forget(_ id: Int) {
        list.removeAll { $0.id == id }
        unread[id] = nil
        save()
    }

    /// Чей это вход: аккаунт с этой сессией (по ней, а не по профилю на экране — при переключении это разные аккаунты).
    func owner(sid: String?) -> Int? { sid.flatMap { s in list.first { $0.sid == s }?.id } }

    /// Аккаунта больше нет — убрать из списка; если сейчас ни в одном аккаунте — сразу в следующий сохранённый.
    func lost(_ id: Int) async {
        forget(id)
        guard AppState.shared.me == nil, let next = list.first else { return }
        await switchTo(next)
    }

    /// Переключиться: сессия аккаунта — текущая. Сервер её не узнал — аккаунт убирается (refreshMe → lost).
    func switchTo(_ a: Saved) async {
        let app = AppState.shared
        guard a.id != app.me?.id else { return }
        // Push — только для того, кто сейчас в приложении: адрес iPhone у сервера один на человека, его заберёт новый
        // аккаунт (если у него уведомления включены). Иначе нажатие на push прежнего открыло бы чужой чат.
        await PushManager.shared.forget()
        // Экран размывается, знак-монета: «Переключаем на «…»… · Открываем ваш профиль» (холст, версия 3).
        await app.withVeil("Переключаем на «\(a.name)»…", "Открываем ваш профиль", minimum: 1.5) { await self.use(a) }
        if app.me?.id == a.id {
            Nav.shared.paths = [:]
            Haptic.success()
        } else {
            app.show("Аккаунта «\(a.name)» больше нет — он убран из списка", bad: true)
        }
        await refreshUnread()
    }

    private func use(_ a: Saved) async {
        await CookieSync.shared.use(a.sid, expires: a.exp)
        AppState.shared.favs = [:]
        await AppState.shared.refreshMe()
    }

    /// «Добавить аккаунт»: текущий остаётся на сервере и в списке, на iPhone — окно входа.
    func startAdding() async {
        let app = AppState.shared
        addingFrom = app.me?.id
        await PushManager.shared.forget()
        await CookieSync.shared.drop()
        app.favs = [:]
        await app.refreshMe()
        app.ask = AppState.LoginAsk(title: "Добавить аккаунт", text: "Войдите в другой профиль — переключаться можно одним касанием")
    }

    /// Окно входа закрыли, не войдя, — вернуться в прежний аккаунт.
    func cancelAdding() async {
        guard let id = addingFrom, let a = list.first(where: { $0.id == id }) else { addingFrom = nil; return }
        addingFrom = nil
        await use(a)
    }

    /// Непрочитанные остальных аккаунтов; продлённую сервером сессию — запомнить, неузнанную — убрать из списка.
    func refreshUnread() async {
        struct R: Decodable { let user: Me?; let unread: Int?; let notices: Int? }
        for a in others {
            var req = URLRequest(url: API.shared.url("/api/me"))
            req.setValue("tg_sid=\(a.sid)", forHTTPHeaderField: "Cookie")
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            req.setValue("TorganaApp/\(WebController.appVersion) (iOS; native)", forHTTPHeaderField: "User-Agent")
            guard let (data, resp) = try? await Self.session.data(for: req), let r = try? JSONDecoder().decode(R.self, from: data) else { continue }
            if r.user == nil { forget(a.id); continue }   // вышли, удалили профиль или вход истёк
            unread[a.id] = (r.unread ?? 0) + (r.notices ?? 0)
            if let h = resp as? HTTPURLResponse, let url = h.url,
               let c = HTTPCookie.cookies(withResponseHeaderFields: h.allHeaderFields as? [String: String] ?? [:], for: url).first(where: { $0.name == "tg_sid" }),
               let i = list.firstIndex(where: { $0.id == a.id }) {
                list[i].sid = c.value
                list[i].exp = c.expiresDate?.timeIntervalSince1970 ?? list[i].exp
                save()
            }
        }
    }

    #if DEBUG
    /// Снимок «/accounts»: ещё два тестовых аккаунта рядом с демо-профилем (только тестовые имена и адреса example.com).
    func seedDemo() {
        guard list.count < 2 else { return }
        if let me = AppState.shared.me, !list.contains(where: { $0.id == me.id }) {
            list.append(Saved(id: me.id, name: me.name, avatar: me.avatar, email: me.email, verified: false, sid: "demo", exp: Date().timeIntervalSince1970 + 86400))
        }
        list += [Saved(id: 90, name: "Тестовый магазин", avatar: nil, email: "shop@example.com", verified: true, sid: "demo", exp: Date().timeIntervalSince1970 + 86400),
                 Saved(id: 91, name: "Мария Тестова", avatar: nil, email: "maria@example.com", verified: false, sid: "demo", exp: Date().timeIntervalSince1970 + 86400)]
        unread[90] = 3
    }
    #endif

    /// Запросы за другие аккаунты — без общих кук, чтобы не задеть текущую сессию.
    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.httpShouldSetCookies = false
        c.httpCookieStorage = nil
        c.timeoutIntervalForRequest = 15
        return URLSession(configuration: c)
    }()
}

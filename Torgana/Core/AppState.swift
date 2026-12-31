import SwiftUI
import UserNotifications

// Общее состояние приложения: кто вошёл, справочники (категории, города), счётчики, избранное.
@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var me: Me? { didSet { if me != nil { UserDefaults.standard.set(true, forKey: Self.knownKey) } } }
    private static let knownKey = "knownHere"   // на этом iPhone уже входили
    /// Сервер уже ответил, кто вошёл: до этого вкладки гостя не закрываем (ссылка при запуске открывается раньше профиля).
    @Published var meKnown = false
    /// Чей сейчас вход — по нему экраны собираются заново (MainView .id). При запуске — аккаунт сохранённой сессии,
    /// чтобы ответ /api/me с тем же человеком не пересобирал уже открытые экраны.
    @Published private(set) var session: Int? = Accounts.shared.owner(sid: SessionStore.shared.savedSid)
    @Published var config: AppConfig?
    @Published var unread = 0
    @Published var notices = 0
    /// Новых объявлений у продавцов из подписок — в плитке «Подписки» меню.
    @Published var freshFollow = 0
    @Published var city: String = UserDefaults.standard.string(forKey: "city") ?? "" {
        didSet { UserDefaults.standard.set(city, forKey: "city") }
    }
    /// Избранное, изменённое на этом экране: id → в избранном ли. Карточки в других списках сразу видят изменение.
    @Published var favs: [Int: Bool] = [:]
    /// Шторка входа для гостя (нажал «Написать», «♡», вкладку «Профиль»…) и полный экран входа или регистрации.
    @Published var loginFull: LoginView.Mode?
    /// Что сделать сразу после входа (открыть вкладку, написать продавцу, добавить в избранное).
    private var pending: (@MainActor () async -> Void)?
    @Published var toast: Toast?
    /// Шторка «Аккаунты» (нажали на своё имя в профиле или долго держали вкладку «Профиль»).
    @Published var accountsOpen = false
    /// Меню из шапки (≡) и карточка «Выйти из профиля?» (решение 27.11, вариант B) — одни на всё приложение.
    @Published var menuOpen = false
    /// Аккаунт только что удалён: окно с точным днём (GoneSheet) — человек уже вышел.
    @Published var goneDay: GoneDay?
    /// Прежний пользователь ещё не принял новое согласие — окно ConsentSheet.
    @Published var consentAsk = false
    /// Новость окном при входе (GreetCard).
    @Published var greet: NewsPopup?
    /// Карты Apple: пока сервер не разрешил, их нет — ни карты в «Рядом», ни поиска улиц (запросы ушли бы в Apple).
    var maps: Bool {
        #if DEBUG   // снимки CI: «/new#street» — «Где товар?» без карты
        if UserDefaults.standard.string(forKey: "sheet") == "street" { return false }
        #endif
        return config?.appleMaps == true
    }
    @Published var ideaOpen = false   // «Что улучшить в Торгане?» (IdeaSheet)
    @Published var askLogout = false
    /// «Входим…» со знаком-монетой поверх размытого экрана (1.83, холст «Торгана — меню и код из письма», версия 3).
    /// Вуаль загрузки (Design/Veil.swift): с какого момента идёт и когда работа закончилась.
    struct Veil: Equatable {
        let id = UUID()
        let title: String?
    }
    @Published var veil: Veil?
    /// Первая страница ленты пришла (или не пришла) — заставка при запуске может таять (Design/LaunchIntro.swift).
    @Published var feedReady = false

    /// undo — кнопка «Вернуть» в плашке (сняли объявление, удалили черновик).
    struct Toast: Equatable {
        let text: String; let bad: Bool; var undo: (@MainActor () async -> Void)?; let id = UUID()
        static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }
    }

    private var started = false
    private var meAsk = 0                  // номер последнего запроса /api/me
    private var lastMe = Date.distantPast  // когда профиль и счётчики последний раз пришли

    func start() {
        guard !started else { return }
        started = true
        RateAsk.launched()
        // Нашёлся вход из первой версии приложения — обновляем профиль.
        SessionStore.shared.onChange = { [weak self] in Task { await self?.refreshMe() } }
        SessionStore.shared.start()
        restore()
        #if DEBUG
        // Снимок вуали загрузки (-veil YES -loaderAt 0.6): вуаль без конца, кадр остановлен.
        if UserDefaults.standard.bool(forKey: "veil") {
            Task {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                veil = Veil(title: nil)
            }
        }
        // Снимки экранов: запуск с -route /l/5 сразу открывает нужный экран (данные он грузит сам).
        if let r = UserDefaults.standard.string(forKey: "route"), !r.isEmpty {
            if r == "/accounts" {
                Task {
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                    Accounts.shared.seedDemo()
                    Nav.shared.tab = .profile
                    accountsOpen = true
                }
            } else if r.hasPrefix("/menu") || r == "/logout" {
                Task {
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                    Nav.shared.tab = .profile
                    if r.hasPrefix("/menu") { menuOpen = true } else { askLogout = true }
                }
            } else if r == "/ideas" || r == "/rate" {
                Task {
                    while !meKnown { try? await Task.sleep(nanoseconds: 300_000_000) }   // загрузка профиля закрывает окна
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                    if r == "/ideas" { ideaOpen = true } else { RateAsk.show() }
                }
            } else if r == "/login" || r == "/register" || r == "/ask" {
                // окно входа — когда профиль уже загружен (иначе его загрузка закроет окно)
                Task {
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                    loginFull = r == "/register" ? .register : .login
                }
            } else { Nav.shared.open(path: r) }
            // Снимок с клавиатурой: курсор — в поле открытого экрана, когда он загрузится.
            if UserDefaults.standard.bool(forKey: "tour") { Task { await ScreenshotAids.tour() } }
            if UserDefaults.standard.string(forKey: "sheet") == "pull" { Task { try? await Task.sleep(for: .seconds(9)); ScreenshotAids.pull() } }
            if UserDefaults.standard.bool(forKey: "kb") {
                Task { try? await Task.sleep(for: .seconds(5)); ScreenshotAids.focusField() }
            }
        }
        #endif
        Task { await loadConfig() }
        Task { await refreshMe() }
        // Счётчики и «кто вошёл» — раз в 30 секунд, как у сайта.
        Task {
            while true {
                try? await Task.sleep(nanoseconds: 30 * 1_000_000_000)
                await refreshMe()
                if !Accounts.shared.others.isEmpty { await Accounts.shared.refreshUnread() }
            }
        }
    }

    /// Вернулись в приложение или вернулась сеть: счётчики, значок и «кто вошёл» — сразу, а не через полминуты.
    /// Справочники, не загрузившиеся при запуске без сети, — тоже.
    func resume() async {
        if config == nil || !townsFresh { await loadConfig() }
        guard Date().timeIntervalSince(lastMe) > 3 else { return }
        await refreshMe()
        if !Accounts.shared.others.isEmpty { await Accounts.shared.refreshUnread() }
    }

    /// Все города России (сайт 1.128.0, /api/cities, большие первыми); пока не пришли — крупные из настроек сайта.
    @Published private var towns: [String] = []
    var cities: [String] { towns.isEmpty ? (config?.cities ?? []) : towns }

    private struct Towns: Decodable { let cities: [String] }

    /// Запуск и возврат в приложение просят одно и то же почти сразу — спрашиваем один раз.
    func loadConfig() async {
        if let t = configTask { return await t.value }
        let t = Task { await askConfig() }
        configTask = t
        await t.value
        configTask = nil
    }
    private var configTask: Task<Void, Never>?

    private func askConfig() async {
        if let c: AppConfig = try? await API.shared.get("/api/config", keep: true) { config = c; VpnCheck.shared.remember(c) }
        if !townsFresh, let r: Towns = try? await API.shared.get("/api/cities", keep: true) { towns = r.cities; townsFresh = true }
    }
    private var townsFresh = false

    /// С прошлого раза (Kept): разделы, города и профиль — с первого кадра, а сервер потом поправит. Профиль — только той
    /// сессии, с которой запустились.
    private func restore() {
        if let c: AppConfig = Kept.read("/api/config") { config = c }
        if let r: Towns = Kept.read("/api/cities") { towns = r.cities }
        guard SessionStore.shared.hasSession, let id = session, let r: MeResponse = Kept.read("/api/me"), let u = r.user, u.id == id else { return }
        me = u
        unread = r.unread ?? 0
        notices = r.notices ?? 0
        freshFollow = r.fresh?.follow ?? 0
    }

    func refreshMe() async {
        // Ответ применяется, только если он последний и сессию за это время не сменили: иначе опрос, ушедший до выхода
        // или переключения аккаунта, вернул бы прежнего человека. «Никто не вошёл» на запрос без сессии, когда сессия
        // уже появилась (вход прямо сейчас), — тоже устарел: иначе он стёр бы только что полученный вход.
        meAsk += 1
        let n = meAsk, epoch = SessionStore.shared.epoch, hadSession = SessionStore.shared.hasSession
        guard let r: MeResponse = try? await API.shared.get("/api/me", keep: true) else { return }   // нет сети — профиль не трогаем
        guard n == meAsk, epoch == SessionStore.shared.epoch else { return }
        if r.user == nil && !hadSession && SessionStore.shared.hasSession { return }
        lastMe = Date()
        var lost: Int?
        if r.user == nil && SessionStore.shared.hasSession {
            // Сервер не узнал сессию (вышли на сайте, удалили профиль навсегда или временно, истёк срок) — только тогда
            // она стирается, а аккаунт уходит из списка (ниже, Accounts.lost).
            lost = Accounts.shared.owner(sid: SessionStore.shared.current?.value) ?? me?.id
            SessionStore.shared.drop()
        } else {
            SessionStore.shared.remember()
        }
        let changed = me?.id != r.user?.id, first = !meKnown
        // Раз в 30 секунд — менять только то, что изменилось: иначе перерисовывались бы все экраны, что следят за профилем
        // (сердечки в каждой карточке ленты, шапка, нижнее меню).
        if me != r.user { me = r.user }
        if !meKnown { meKnown = true }
        if session != r.user?.id { endSession(); session = r.user?.id }
        if let u = r.user { Accounts.shared.remember(u) }
        // вышли — с главной, гостем (кроме «Добавить аккаунт»: окно входа открывается поверх текущего экрана)
        if changed && r.user == nil && Accounts.shared.addingFrom == nil { Nav.shared.reset() }
        if changed && r.user != nil, let then = pending { pending = nil; Task { await then() } }
        if changed || (first && r.user != nil) { Task { await PushManager.shared.sync(); await ConsentAsk.run(); await PushManager.shared.askOnce() } }
        if unread != r.unread ?? 0 { unread = r.unread ?? 0 }
        if notices != r.notices ?? 0 { notices = r.notices ?? 0 }
        if freshFollow != r.fresh?.follow ?? 0 { freshFollow = r.fresh?.follow ?? 0 }
        if r.popup != nil { Task { await Greet.offer(r.popup) } }
        Badge.set(r.badge ?? unread + notices)   // то же число, что приходит с push, иначе приложение стирало бы его
        if let lost { await Accounts.shared.lost(lost) }   // есть другие сохранённые аккаунты — сразу в следующий
    }

    /// Сменился человек (вход, выход, другой аккаунт): забыть всё, что было его, — общие хранилища и метки избранного.
    private func endSession() {
        favs = [:]
        BizStore.shared.reset()
    }

    func show(_ text: String, bad: Bool = false, undo: (@MainActor () async -> Void)? = nil) {
        toast = Toast(text: text, bad: bad, undo: undo)
        if bad { Haptic.error() }
    }

    /// Ошибка действия — плашкой; отмену (ушли с экрана) не показываем.
    func fail(_ error: Error, _ fallback: String = "Не получилось") {
        if Task.isCancelled || error.isCancellation { return }
        show(error.userMessage(fallback), bad: true)
    }

    func isFav(_ id: Int, _ fallback: Bool?) -> Bool { favs[id] ?? fallback ?? false }

    /// Гостю — сразу экран входа (1.3: шторку «Войдите, чтобы…» убрали по решению владельца); после входа выполнится then.
    /// Новый человек нажал «Разместить» (.post) — ему регистрация, а не «С возвращением» (27.12, как на сайте).
    func requireLogin(_ mode: LoginView.Mode = .login, then: (@MainActor () async -> Void)? = nil) {
        pending = then
        loginFull = mode == .post && UserDefaults.standard.bool(forKey: Self.knownKey) ? .login : mode
    }

    /// Экран входа закрыли, не войдя, — начатое действие отменяется.
    func loginClosed() {
        guard me == nil else { return }
        pending = nil
        if Accounts.shared.addingFrom != nil { Task { await Accounts.shared.cancelAdding() } }   // передумали добавлять — обратно
    }

    /// Добавить в избранное или убрать. Гостю — экран входа, после входа — добавить.
    func toggleFav(_ id: Int, current: Bool) async -> Bool {
        guard me != nil else {
            requireLogin { [weak self] in
                _ = await self?.toggleFav(id, current: current)
            }
            return current
        }
        favs[id] = !current
        Haptic.tap()
        do {
            let r: FavResult = try await API.shared.post("/api/favorites/\(id)", [String: String]())
            favs[id] = r.fav
            return r.fav
        } catch {
            favs[id] = current
            fail(error)
            return current
        }
    }

    /// Переписка о объявлении (создаётся или находится) и, если задано, предложение цены; затем — открыть чат.
    /// Гостю — вход. Ошибка — всплывающим сообщением.
    /// draft — первое сообщение в поле ввода (не отправляется само): «Интересует: чёрный, M» со страницы с вариантами.
    func openChat(listingId: Int, offer: Int? = nil, draft: String? = nil) async {
        guard me != nil else {
            requireLogin { [weak self] in
                await self?.openChat(listingId: listingId, offer: offer, draft: draft)
            }
            return
        }
        do {
            let r: IdResult = try await API.shared.post("/api/conversations", ["listingId": listingId])
            if let offer {
                _ = try await API.shared.post("/api/conversations/\(r.id)/offer", ["price": offer], as: JSONValue.self)
                show("Предложение отправлено — ответ придёт в чат")
            }
            if let draft { ChatDrafts.update(.conv(r.id)) { d in if d.text.isEmpty { d.text = draft } } }  // свой набранный текст не трогаем
            Nav.shared.push(.chat(r.id))
        } catch {
            fail(error)
        }
    }

    /// Подписаться на продавца или отписаться. nil — не получилось (сообщение уже показано).
    func follow(_ userId: Int, _ on: Bool) async -> FollowResult? {
        guard me != nil else {
            requireLogin { [weak self] in
                _ = await self?.follow(userId, on)
            }
            return nil
        }
        do {
            let r: FollowResult = try await API.shared.post("/api/users/\(userId)/follow", ["follow": on])
            Haptic.tap()
            return r
        } catch {
            fail(error)
            return nil
        }
    }

    /// Выйти: push на этот iPhone больше не слать, сессию закрыть на сервере и в страницах сайта.
    /// Есть другие сохранённые аккаунты — сразу в следующий.
    func logout() async {
        let id = me?.id
        if let id { ChatDrafts.forget(user: id) }
        await PushManager.shared.forget()
        _ = try? await API.shared.post("/api/auth/logout")
        favs = [:]
        SessionStore.shared.drop()
        await refreshMe()
        if let id { await Accounts.shared.lost(id) }
    }

    /// Нужно войти — открывается экран входа.
}

// Число на значке приложения: непрочитанные сообщения и уведомления (из профиля и от страниц сайта).
// Push приносит число от сервера; /api/me отдаёт то же (badge) — приложение ставит его, только если оно другое.
@MainActor
enum Badge {
    private static var last: Int?
    static func set(_ n: Int) {
        let n = max(0, n)
        guard n != last else { return }
        last = n
        Task { try? await UNUserNotificationCenter.current().setBadgeCount(n) }
    }
    /// Push мог поменять число, пока приложение было в фоне, — при возврате поставить своё ещё раз.
    static func invalidate() { last = nil }
}

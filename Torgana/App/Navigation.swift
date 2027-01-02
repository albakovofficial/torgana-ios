import SwiftUI

enum Tab: Int, CaseIterable {
    case home, favorites, post, messages, profile
}

// Навигация: выбранная вкладка и стопка экранов в каждой.
@MainActor
final class Nav: ObservableObject {
    static let shared = Nav()
    @Published var tab: Tab = .home {
        didSet { if tab == .post && oldValue != .post { beforePost = oldValue } }
    }
    /// Откуда открыли «+» — туда и вернёт «Назад» на первом шаге подачи (видео владельца 16.12: уводило в профиль).
    private(set) var beforePost: Tab = .home
    @Published var paths: [Tab: [Route]] = [:]   // стопка экранов в каждой вкладке
    /// Экраны со своей нижней панелью (объявление) прячут нижнее меню.
    @Published var barHidden = 0
    /// Подача объявления во вкладке «+»: внизу своя панель «Назад / Далее».
    @Published var editorDock = false
    /// Нажали на открытую вкладку, уже стоя в её начале, — прокрутить её экран наверх (как в iPhone).
    @Published var toTop: [Tab: Int] = [:]
    /// Что открыть в профиле по ссылке: статус своих объявлений («/profile?status=sold») или «reviews» — «Отзывы и сделки».
    @Published var profileList: String?
    /// Какой черновик открыть в подаче («Продолжить» в «Черновиках», ссылка /new?draft=5); EditorView забирает его себе.
    @Published var draftId: Int?
    /// Вкладка главной «Для вас / Рядом / …»: здесь, а не в экране — он пересоздаётся при запуске. Ссылка «/?tab=near» — «Рядом».
    @Published var homeTab: HomeTab = .forYou
    /// Вкладка профиля «Объявления» / «Отзывы и сделки» — здесь, а не в экране: он пересобирается при смене аккаунта.
    @Published var profileTab = "ads"
    /// Раздел «Моих объявлений» и статус в нём.
    @Published var my = MyPlace()
    var barVisible: Bool { barHidden <= 0 && !(tab == .post && editorDock) }

    func path(_ tab: Tab) -> Binding<[Route]> {
        Binding(get: { self.paths[tab] ?? [] }, set: { self.paths[tab] = $0 })
    }

    func push(_ route: Route) {
        // Своя страница продавца — это вкладка «Профиль» (витрина), отдельной нет.
        if case .user(let id) = route, id == AppState.shared.me?.id { tab = .profile; paths[.profile] = []; return }
        paths[tab, default: []].append(route)
    }

    /// Сервер просит подтвердить устройство: экраны модерации закрываем, вместо них — код из письма.
    /// Запрос мог прийти и не из модерации (счётчики в профиле) — тогда ничего не трогаем.
    func askDevice() {
        let stack = paths[tab] ?? []
        guard let first = stack.firstIndex(where: { if case .admin = $0 { true } else { false } }), stack.last != .admin(.device) else { return }
        paths[tab] = Array(stack[..<first]) + [.admin(.device)]
    }

    /// «Назад» на первом шаге нового объявления — на экран, с которого нажали «+».
    func leavePost() { tab = beforePost == .post ? .home : beforePost }

    /// С чистого листа: все вкладки — к началу, открыта главная (после выхода из профиля).
    func reset() { paths = [:]; tab = .home; profileTab = "ads"; my = MyPlace(); homeTab = .forYou }

    /// Открыть адрес сайта (ссылка, push, уведомление, Universal Link) — родным экраном (SiteLink, Links.swift).
    func open(path: String) {
        switch SiteLink.resolve(path) {
        case .tab(let t, let stack, let list):
            // Push «Как прошла сделка?» — /messages/5#review: форма отзыва открывается сразу.
            if case .chat(let id) = stack.last, path.hasSuffix("#review") { ReviewAskBanner.openFor = id }
            if t == .profile { profileList = list }
            if t == .post { draftId = list.flatMap { Int($0) } }
            if t == .home, let list { homeTab = HomeTab(rawValue: list) ?? .forYou }
            tab = t
            paths[t] = stack
        case .push(let route):
            // 21.12: «/u/1?tab=reviews» — профиль продавца сразу на вкладке «Отзывы».
            if case .user(let id) = route, path.contains("tab=reviews") || path.contains("tab=rep") { UserView.reviewsFor = id }
            push(route)
        case .login(let register):
            let app = AppState.shared
            if app.me != nil { tab = .profile; paths[.profile] = []; return }
            app.loginFull = register ? .register : .login
        case .confirm(let key):
            if AppState.shared.me == nil { Task { await FigureSteps.resume(key) } } else { tab = .profile; paths[.profile] = [] }
        }
    }

    /// Ссылка снаружи (push, письмо, Universal Link): закрыть то, что открыто поверх экранов (меню, аккаунты, «Выйти?»),
    /// иначе нужный экран откроется под ним и его не будет видно.
    func openExternal(path: String) {
        let app = AppState.shared
        app.menuOpen = false
        app.ideaOpen = false
        app.accountsOpen = false
        app.askLogout = false
        open(path: path)
    }

    /// Этот адрес уже на экране (открыт чат, о котором пришло уведомление).
    func isShowing(path: String) -> Bool {
        let top = paths[tab]?.last
        switch SiteLink.resolve(path) {
        case .tab(let t, let stack, _): return t == tab && stack.last != nil && stack.last == top
        case .push(let r): return r == top
        case .login, .confirm: return false
        }
    }

    func reselect(_ t: Tab) {
        // Гостю вне главной — шторка входа; после входа откроется выбранная вкладка.
        if t != .home && AppState.shared.me == nil {
            AppState.shared.requireLogin(t == .post ? .post : .login) { Nav.shared.tab = t }
            return
        }
        if tab == t {
            if (paths[t] ?? []).isEmpty { toTop[t, default: 0] += 1 } else { paths[t] = [] }
        } else {
            // «Главная» в нижнем меню — всегда сама главная (просьба владельца 16.12): открытое поверх неё
            // (уведомления, объявление, продавец) закрывается, как на сайте. Остальные вкладки помнят свои экраны.
            if t == .home { paths[.home] = [] }
            tab = t
        }
        Haptic.select()
    }
}

// Главный экран: вкладки и нижнее меню как на сайте — «таблетка» с названием у открытого раздела и «+» посередине.
struct MainView: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @ObservedObject private var push = PushManager.shared
    @ObservedObject private var keyboard = Keyboard.shared
    @ObservedObject private var net = Connectivity.shared
    @Environment(\.scenePhase) private var phase
    @Namespace private var zoom

    /// Аккаунт скрыт или удалён: открыт только экран с возвратом. Сервер старше 1.142 не присылал, кто и до какого дня.
    private var off: AccountOff? {
        #if DEBUG
        if let shot = AccountOff.shot { return app.me == nil ? nil : shot }
        #endif
        return app.me?.deactivatedAt == nil ? nil : app.me?.off ?? AccountOff(by: "self", reason: "", deleteAt: nil)
    }

    /// Вкладка гостю недоступна — на главную и шторка входа; после входа — открыть её.
    private func guestGuard() {
        let t = nav.tab
        guard app.meKnown, t != .home, app.me == nil else { return }
        nav.tab = .home
        app.requireLogin(t == .post ? .post : .login) { Nav.shared.tab = t }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ZStack {
                stack(.home) { HomeView() }
                stack(.favorites) { FavoritesView() }
                stack(.post) { EditorView() }
                stack(.messages) { MessagesView() }
                stack(.profile) { ProfileView() }
            }
            // Экраны — свои у каждого аккаунта: вошли, вышли или переключились — всё собирается заново, и ни лента, ни чаты,
            // ни профиль не показывают данные прошлого аккаунта (стопки экранов живут в Nav — открытое по ссылке не теряется).
            .id(app.session)
            // Аккаунт скрыт или удалён — после входа только экран с возвратом (как на сайте).
            .fullScreenCover(isPresented: Binding(get: { off != nil }, set: { _ in })) {
                if let off { DeactivatedView(at: app.me?.deactivatedAt ?? Date().timeIntervalSince1970 * 1000, off: off).environmentObject(app).environmentObject(nav) }
            }
            if nav.barVisible && !keyboard.visible {
                TabBar()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: nav.barVisible)
        .animation(.easeOut(duration: 0.2), value: keyboard.visible)
        .modifier(ToastHost())
        .sheet(isPresented: $app.accountsOpen) { AccountSheet() }
        .sheet(isPresented: $app.menuOpen) { SiteMenu().presentationDetents(SiteMenu.toEnd ? [.large] : [.medium, .large]).presentationDragIndicator(.visible) }
        .sheet(isPresented: $app.ideaOpen) { IdeaSheet() }
        .sheet(item: $app.goneDay) { GoneSheet(at: $0.at) }
        .sheet(isPresented: $app.consentAsk, onDismiss: { ConsentAsk.later() }) { ConsentSheet() }
        .overlay { LogoutCard() }
        .overlay { AwardParty() }
        .overlay { GreetCard() }
        .overlay { VeilOverlay() }
        .fullScreenCover(item: Binding(get: { app.loginFull.map(LoginFull.init) }, set: { app.loginFull = $0?.mode }),
                         onDismiss: { app.loginClosed() }) { f in NavigationStack { LoginView(start: f.mode) } }
        // Ссылка или push открыли раздел, а профиля нет — на главную и шторка входа.
        .onChange(of: nav.tab) { _, _ in guestGuard() }
        .onChange(of: app.meKnown) { _, _ in guestGuard() }
        // Вернулись в приложение или вернулась сеть — профиль, счётчики и значок сразу.
        .onChange(of: phase) { _, p in if p == .active { Badge.invalidate(); Task { await app.resume() } } }
        .onChange(of: net.restored) { _, _ in Task { await app.resume() } }
        // Один раз после входа, как на сайте; потом — системный запрос iPhone.
        .alert("Включить уведомления?", isPresented: $push.ask) {
            Button("Включить") {
                Task {
                    do { try await push.turnOn(); app.show("Уведомления включены") } catch { app.fail(error) }
                }
            }
            Button("Не сейчас", role: .cancel) {}
        } message: {
            Text("Сообщим, когда объявление опубликуют, напишут в чате или подешевеет товар из избранного. Выключить можно в разделе «Уведомления» профиля.")
        }
    }

    private func stack<V: View>(_ tab: Tab, @ViewBuilder _ root: () -> V) -> some View {
        // Нет интернета — полоса сверху каждого экрана (безопасную зону снаружи NavigationStack экраны не видят):
        // шапка экрана опускается под неё, ничего не перекрыто.
        NavigationStack(path: nav.path(tab)) {
            root()
                .safeAreaInset(edge: .top, spacing: 0) { OfflineBanner() }
                .accessibilityHidden(nav.tab != tab).environment(\.tabShown, nav.tab == tab)
                .navigationDestination(for: Route.self) {
                    RouteView(route: $0).safeAreaInset(edge: .top, spacing: 0) { OfflineBanner() }.accessibilityHidden(nav.tab != tab).environment(\.tabShown, nav.tab == tab)
                }
        }
        .environment(\.zoomSpace, zoom)
        .tint(T.accent)
        .toggleStyle(SoftToggle())
        .opacity(nav.tab == tab ? 1 : 0)
        // Открытая вкладка — всегда сверху: экран, открытый поверх другой вкладки (уведомления с главной),
        // не просвечивает в чужой вкладке (видео владельца 16.12).
        .zIndex(nav.tab == tab ? 1 : 0)
        .allowsHitTesting(nav.tab == tab)
        // Остальные вкладки живут (сохраняют прокрутку и стопку), но VoiceOver их не видит: иначе он читал бы
        // поверх открытого экрана содержимое невидимых вкладок (нашёл аудит доступности Xcode). Скрывать нужно и
        // экраны внутри стопки: NavigationStack не передаёт это своим экранам.
        .accessibilityHidden(nav.tab != tab)
    }
}

private struct LoginFull: Identifiable { let mode: LoginView.Mode; var id: String { "\(mode)" } }

struct RouteView: View {
    let route: Route
    var body: some View {
        switch route {
        case .listing(let id): ListingView(id: id).zoomDestination(id)
        case .search(let q): SearchView(query: q)
        case .chat(let id): ChatView(kind: .conv(id))
        case .support: SupportHome()
        case .supportNew(let about): SupportHome(fresh: true, about: about)
        case .supportQuestion(let id): ChatView(kind: .ask(id, about: nil))
        case .supportArchive: SupportArchive()
        case .notices: NoticesView()
        case .edit(let id): EditorView(editId: id).hidesTabBar()
        case .user(let id): UserView(id: id)
        case .settings(let s): SettingsScreen(section: s)
        case .business(let s): BusinessScreen(section: s)
        case .listingStats(let id): ListingStatsView(id: id)
        case .following: FollowingView()
        case .myDeals: MyDealsView()
        case .style(let t): StyleScreen(tab: t)
        case .tryOn(let k, let id): TryOnScreen(kind: k, id: id)
        case .season: SeasonScreen()
        case .city: CityView()
        case .page(let slug): PageView(slug: slug)
        case .forgot: ForgotView()
        case .reset(let token): ResetView(token: token)
        case .mail(let link): MailLinkView(link: link)
        case .admin(let r):
            switch r {
            case .hub: AdminHub()
            case .tasks(let f): AdminTasksView(filter: f)
            case .stack: AdminStackView()
            case .users(let f): AdminUsersView(initial: f)
            case .user(let id): AdminUserView(id: id)
            case .listings(let t): AdminListingsView(initial: t)
            case .listing(let id): AdminListingView(id: id)
            case .trades: AdminTradesView()
            case .chats: AdminChatsView()
            case .chat(let id): AdminChatView(id: id)
            case .support: AdminSupportView()
            case .supportThread(let id): AdminSupportThread(id: id)
            case .stats(let t): AdminStatsView(tab: t)
            case .settings: AdminSettingsHub()
            case .money(let t): AdminMoneyView(tab: t)
            case .log: AdminLogView()
            case .notify: AdminNotifyView()
            case .mail: AdminMailView()
            case .apns: AdminApnsView()
            case .seo: AdminSeoView()
            case .backup: AdminBackupView()
            case .demo: AdminDemoView()
            case .news: AdminNewsView()
            case .site: AdminSiteView()
            case .device: AdminDeviceView()
            }
        case .unknown(let path): UnknownPage(path: path)
        }
    }
}

/// Место под нижнее меню внизу прокрутки.
struct TabBarSpace: View {
    var body: some View { Color.clear.frame(height: 90) } // панель 64 + шарик над ней
}

// Нижнее меню — TabBar.swift (шарик с вырезом, как на сайте).

/// Экран со своей нижней панелью прячет нижнее меню, пока он открыт.
struct HidesTabBar: ViewModifier {
    @EnvironmentObject private var nav: Nav
    func body(content: Content) -> some View {
        content
            .onAppear { nav.barHidden += 1 }
            .onDisappear { nav.barHidden -= 1 }
    }
}

extension View {
    func hidesTabBar() -> some View { modifier(HidesTabBar()) }
}

// Объявление «вырастает» из своей карточки и уходит в неё обратно (iOS 18: переход «зум», как в Фото и App Store).
// На iOS 17 и без карточки на экране (ссылка, push) — обычный переход.
extension EnvironmentValues {
    @Entry var zoomSpace: Namespace.ID? = nil
}

private struct ZoomSource: ViewModifier {
    let id: Int
    @Environment(\.zoomSpace) private var space
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *), let space { content.matchedTransitionSource(id: id, in: space) { $0.clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous)) } }
        else { content }
    }
}

private struct ZoomDestination: ViewModifier {
    let id: Int
    @Environment(\.zoomSpace) private var space
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *), let space { content.navigationTransition(.zoom(sourceID: id, in: space)) }
        else { content }
    }
}

extension View {
    func zoomSource(_ id: Int) -> some View { modifier(ZoomSource(id: id)) }
    func zoomDestination(_ id: Int) -> some View { modifier(ZoomDestination(id: id)) }
}

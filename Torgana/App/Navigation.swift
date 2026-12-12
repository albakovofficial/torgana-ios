import SwiftUI

enum Tab: Int, CaseIterable {
    case home, favorites, post, messages, profile

    /// Шторка входа, когда гость открывает вкладку.
    var loginAsk: AppState.LoginAsk {
        switch self {
        case .favorites: return .init(title: "Войдите, чтобы сохранять", text: "Отмечайте объявления сердечком — сообщим, когда подешевеют")
        case .post: return .init(title: "Войдите, чтобы продать", text: "Бесплатно и без лимитов — через пару минут объявление уйдёт на проверку")
        case .messages: return .init(title: "Войдите, чтобы переписываться", text: "Спрашивайте, торгуйтесь и договаривайтесь о встрече прямо здесь")
        default: return .init(title: "Войдите в Торгану", text: "Объявления, переписка и избранное — в одном профиле")
        }
    }
}

// Навигация: выбранная вкладка и стопка экранов в каждой.
@MainActor
final class Nav: ObservableObject {
    static let shared = Nav()
    @Published var tab: Tab = .home
    @Published var paths: [Tab: [Route]] = [:]   // стопка экранов в каждой вкладке
    /// Экраны со своей нижней панелью (объявление) прячут нижнее меню.
    @Published var barHidden = 0
    /// Подача объявления во вкладке «+»: внизу своя панель «Назад / Далее».
    @Published var editorDock = false
    /// Нажали на открытую вкладку, уже стоя в её начале, — прокрутить её экран наверх (как в iPhone).
    @Published var toTop: [Tab: Int] = [:]
    /// Что открыть в профиле по ссылке: статус своих объявлений («/profile?status=sold») или «rep» — репутацию.
    @Published var profileList: String?
    /// Вкладка профиля «Объявления» / «Репутация» — здесь, а не в экране: он пересобирается при смене аккаунта.
    @Published var profileTab = "ads"
    var barVisible: Bool { barHidden <= 0 && !(tab == .post && editorDock) }

    func path(_ tab: Tab) -> Binding<[Route]> {
        Binding(get: { self.paths[tab] ?? [] }, set: { self.paths[tab] = $0 })
    }

    func push(_ route: Route) {
        // Своя страница продавца — это вкладка «Профиль» (витрина), отдельной нет.
        if case .user(let id) = route, id == AppState.shared.me?.id { tab = .profile; paths[.profile] = []; return }
        paths[tab, default: []].append(route)
    }

    /// С чистого листа: все вкладки — к началу, открыта главная (после выхода из профиля).
    func reset() { paths = [:]; tab = .home; profileTab = "ads" }

    /// Открыть адрес сайта (ссылка, push, уведомление, Universal Link) — родным экраном (SiteLink, Links.swift).
    func open(path: String) {
        switch SiteLink.resolve(path) {
        case .tab(let t, let stack, let list):
            if t == .profile { profileList = list }
            tab = t
            paths[t] = stack
        case .push(let route):
            push(route)
        case .login(let register):
            let app = AppState.shared
            if app.me != nil { tab = .profile; paths[.profile] = []; return }
            app.loginFull = register ? .register : .login
        }
    }

    /// Ссылка снаружи (push, письмо, Universal Link): закрыть то, что открыто поверх экранов (меню, аккаунты, «Выйти?»),
    /// иначе нужный экран откроется под ним и его не будет видно.
    func openExternal(path: String) {
        let app = AppState.shared
        app.menuOpen = false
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
        case .login: return false
        }
    }

    func reselect(_ t: Tab) {
        // Гостю вне главной — шторка входа; после входа откроется выбранная вкладка.
        if t != .home && AppState.shared.me == nil {
            AppState.shared.requireLogin(t.loginAsk) { Nav.shared.tab = t }
            return
        }
        if tab == t {
            if (paths[t] ?? []).isEmpty { toTop[t, default: 0] += 1 } else { paths[t] = [] }
        } else { tab = t }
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

    /// Вкладка гостю недоступна — на главную и шторка входа; после входа — открыть её.
    private func guestGuard() {
        let t = nav.tab
        guard app.meKnown, t != .home, app.me == nil else { return }
        nav.tab = .home
        app.requireLogin(t.loginAsk) { Nav.shared.tab = t }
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
            // Профиль временно удалён — после входа только экран «Восстановить» (как на сайте).
            .fullScreenCover(isPresented: Binding(get: { app.me?.deactivatedAt != nil }, set: { _ in })) {
                if let at = app.me?.deactivatedAt { DeactivatedView(at: at).environmentObject(app).environmentObject(nav) }
            }
            if nav.barVisible && !keyboard.visible {
                TabBar()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: nav.barVisible)
        .animation(.easeOut(duration: 0.2), value: keyboard.visible)
        .modifier(ToastHost())
        .sheet(item: $app.ask, onDismiss: { app.loginClosed() }) { LoginSheet(ask: $0) }
        .sheet(isPresented: $app.accountsOpen) { AccountSheet() }
        .sheet(isPresented: $app.menuOpen) { SiteMenu().presentationDetents([.medium, .large]).presentationDragIndicator(.visible) }
        .overlay { LogoutCard() }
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
                .accessibilityHidden(nav.tab != tab)
                .navigationDestination(for: Route.self) {
                    RouteView(route: $0).safeAreaInset(edge: .top, spacing: 0) { OfflineBanner() }.accessibilityHidden(nav.tab != tab)
                }
        }
        .environment(\.zoomSpace, zoom)
        .tint(T.accent)
        .opacity(nav.tab == tab ? 1 : 0)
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
        case .support: ChatView(kind: .support)
        case .notices: NoticesView()
        case .edit(let id): EditorView(editId: id).hidesTabBar()
        case .user(let id): UserView(id: id)
        case .settings(let s): SettingsScreen(section: s)
        case .business(let s): BusinessScreen(section: s)
        case .listingStats(let id): ListingStatsView(id: id)
        case .following: FollowingView()
        case .myDeals: MyDealsView()
        case .page(let slug): PageView(slug: slug)
        case .forgot: ForgotView()
        case .reset(let token): ResetView(token: token)
        case .mail(let link): MailLinkView(link: link)
        case .web(let path): WebScreen(path: path)
        }
    }
}

/// Место под нижнее меню внизу прокрутки.
struct TabBarSpace: View {
    var body: some View { Color.clear.frame(height: 92) }
}

// Нижнее меню сайта (.bottom-nav): белая «таблетка» 64 с отступом 12, кнопки 46, у открытого раздела — подпись 14/650
// на синем 12 %, «+» — круг с переходом. Число непрочитанных — у «Сообщений» (уведомления — в колокольчике шапки).
struct TabBar: View {
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var app: AppState
    @Namespace private var pill

    var body: some View {
        // Кнопки — своей ширины (открытая — с подписью), между ними поровну свободного места, как justify-content сайта.
        HStack(spacing: 0) {
            item(.home, "house", "Главная")
            Spacer(minLength: 2)
            item(.favorites, "heart", "Избранное")
            Spacer(minLength: 2)
            Button { nav.reselect(.post) } label: {
                Image(systemName: "plus")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(T.grad))
                    .shadow(color: Color(hex: 0x2F6BFF).opacity(0.35), radius: 10, y: 8)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Подать объявление")
            .accessibilityShowsLargeContentViewer { Label("Подать объявление", systemImage: "plus") }
            Spacer(minLength: 2)
            item(.messages, "message", "Сообщения", badge: app.unread)
            Spacer(minLength: 2)
            item(.profile, "person", "Профиль")
                // Долгое нажатие — шторка «Аккаунты» (та же, что по имени в профиле; решение 27.11, вариант A).
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                    guard app.me != nil else { return }
                    Haptic.impact(.medium)
                    app.accountsOpen = true
                })
        }
        .padding(.horizontal, 8)
        .frame(height: 64)
        // Как у панели вкладок iOS: подписи не растут с крупным шрифтом (иначе не помещаются), а при долгом нажатии
        // с включённым крупным шрифтом показывается увеличенная подпись (Large Content Viewer).
        .dynamicTypeSize(...DynamicTypeSize.large)
        .animation(.spring(response: 0.36, dampingFraction: 0.82), value: nav.tab)   // «таблетка» переезжает к выбранной вкладке
        .background(Capsule().fill(T.card))
        .overlay(Capsule().strokeBorder(T.line, lineWidth: 1))
        .shadow(color: Color(hex: 0x101010).opacity(0.12), radius: 18, y: 12)
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
    }

    private func item(_ tab: Tab, _ icon: String, _ label: String, badge: Int = 0) -> some View {
        let on = nav.tab == tab
        return Button { nav.reselect(tab) } label: {
            HStack(spacing: 8) {
                Group {
                    // Вошли — вместо значка своя аватарка (видно, в каком аккаунте вы).
                    if tab == .profile, let me = app.me { Avatar(name: me.name, url: me.avatar, size: 26) }
                    else { Image(systemName: icon).font(.system(size: 20, weight: .regular)) }
                }
                .overlay(alignment: .topTrailing) { CountBadge(n: badge).offset(x: 11, y: -8) }
                if on { Text(label).font(.on(14, .semibold)).lineLimit(1).fixedSize() }
            }
            .foregroundStyle(on ? Color.dyn(0x2F53B5, 0x8EA9F7) : T.text)
            .padding(.leading, on ? 12 : 0).padding(.trailing, on ? 16 : 0)
            .frame(minWidth: 46, minHeight: 46)
            .background {
                if on { Capsule().fill(T.accentFill.opacity(0.12)).matchedGeometryEffect(id: "pill", in: pill) }
            }
            .fixedSize()
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(badge > 0 ? "\(badge) непрочитанных" : "")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityShowsLargeContentViewer { Label(label, systemImage: icon) }
    }
}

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

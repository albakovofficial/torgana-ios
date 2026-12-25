import SwiftUI

// Торгана для iPhone — родное приложение на SwiftUI. Данные — с сервера torgana.ru (те же /api/…, что у сайта).
// Все разделы — родные экраны (адреса сайта → экраны: App/Links.swift). Страница сайта внутри приложения
// (Web/WebController.swift) — модерация и разделы сайта, у которых нет родного экрана.
@main
struct TorganaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var app = AppState.shared
    @StateObject private var nav = Nav.shared
    /// Подтверждение возраста там, где его требует закон (Native/AgeCheck.swift).
    @StateObject private var age = AgeCheck.shared
    /// Вышла новая версия в App Store — экран «Пора обновиться» поверх всего (Native/UpdateCheck.swift).
    @StateObject private var update = UpdateCheck.shared
    /// Включён VPN — экран «Выключите VPN» поверх всего (Native/VpnCheck.swift).
    @StateObject private var vpn = VpnCheck.shared
    @Environment(\.scenePhase) private var phase
    /// Заставка «Сборка и слово» — один раз за запуск с нуля (Design/LaunchIntro.swift).
    @State private var intro = LaunchIntro.plan

    var body: some Scene {
        WindowGroup {
            ZStack {
                MainView().accessibilityHidden(vpn.blocked)
                if age.stage != .hidden {
                    AgeGateView(check: age).transition(.opacity)
                }
                if let r = update.release {
                    UpdateView(release: r).transition(.opacity).zIndex(0.5)
                }
                if vpn.blocked { VpnView(check: vpn).transition(.opacity).zIndex(0.7) }
                if intro.play {
                    LaunchIntro(frozenAt: intro.frozenAt) { intro.play = false }
                        .zIndex(1)
                }
            }
            .environmentObject(app)
            .environmentObject(nav)
            .font(.on(16))
            .tint(T.accent)
            // Крупный шрифт — до второго «крупного» размера Универсального доступа: дальше карточки ленты в две колонки
            // и строки форм перестают помещаться (шапка и нижнее меню ограничены сильнее — как панели iOS).
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .onAppear { vpn.check(); app.start(); LookSettings.apply(); Haptic.warmUp() }
            .task { await age.start() }
            .task { await update.check() }
            .onChange(of: phase) { _, p in if p == .active { vpn.check(); Task { await update.check() } } }
            .animation(.easeOut(duration: 0.25), value: update.release)
            .animation(.easeOut(duration: 0.25), value: vpn.blocked)
            .onOpenURL { Router.shared.open($0) }
            .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                if let url = activity.webpageURL { Router.shared.open(url) }
            }
        }
    }
}

// Куда перейти: ссылка torgana.ru (из письма, мессенджера), нажатие на push, адрес torgana://…
// Только постоянный адрес сайта — можно звать с любого потока (Sendable).
final class Router: Sendable {
    static let shared = Router()

    let baseURL: URL

    private init() {
        var raw = Bundle.main.object(forInfoDictionaryKey: "TorganaBaseURL") as? String ?? "https://torgana.ru"
        #if DEBUG
        // Снимки экранов на GitHub Actions: запуск с -base http://127.0.0.1:8787 (ci/demo-server.js).
        if let b = UserDefaults.standard.string(forKey: "base"), !b.isEmpty { raw = b }
        #endif
        baseURL = URL(string: raw) ?? URL(string: "https://torgana.ru")!
    }

    func open(_ url: URL) {
        if let path = Self.path(of: url, base: baseURL) { open(path: path) }
    }

    /// Адрес → путь сайта со строкой запроса и якорем (#sp — раздел настроек): torgana://l/123 → /l/123,
    /// https://torgana.ru/profile/settings#sn → /profile/settings#sn. Чужой адрес — nil.
    static func path(of url: URL, base: URL) -> String? {
        let tail = (url.query.map { "?" + $0 } ?? "") + (url.fragment.map { "#" + $0 } ?? "")
        if url.scheme == "torgana" {
            return "/" + [url.host, url.path].compactMap { $0 }.joined().trimmingCharacters(in: CharacterSet(charactersIn: "/")) + tail
        }
        guard let host = url.host?.lowercased(), let b = base.host?.lowercased(), host == b || host == "www." + b else { return nil }
        return (url.path.isEmpty ? "/" : url.path) + tail
    }

    func open(path: String) {
        Task { @MainActor in Nav.shared.openExternal(path: path) }
    }

    func isInternal(_ url: URL) -> Bool {
        url.scheme != "torgana" && Self.path(of: url, base: baseURL) != nil
    }
}

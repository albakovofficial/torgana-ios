import SwiftUI

/// Новость окном при входе (сайт 1.158.0, lib/news.js и greet.js): поздравление или важное. Какую показать и до какого
/// времени — решает модератор, новая сборка для этого не нужна. Каждому один раз: у вошедших помнит сервер, у гостя — телефон.
struct NewsPopup: Codable, Identifiable, Hashable {
    let id: Int
    let title: String
    let body: String?
    let image: String?
    let button: String?
}

enum Greet {
    private static let key = "greet.seen"
    static func isNew(_ id: Int, seen: Int) -> Bool { id > seen }

    /// Пришёл ответ /api/me. Открываем, когда человек ничем не занят; занят — попробуем со следующим ответом (раз в 30 секунд).
    @MainActor static func offer(_ p: NewsPopup?) async {
        let app = AppState.shared
        guard let p, app.greet == nil else { return }
        #if DEBUG   // снимки CI — без окон поверх, кроме «/#sheet-greet»
        if UserDefaults.standard.string(forKey: "sheet") == "greet" {
            if !shot { shot = true; try? await Task.sleep(for: .seconds(3)); app.greet = p }
            return
        }
        if UserDefaults.standard.string(forKey: "route") != nil { return }
        #endif
        guard isNew(p.id, seen: UserDefaults.standard.integer(forKey: key)) else { return await tell(p.id) }   // видел гостем, потом вошёл
        try? await Task.sleep(for: .seconds(1.5))   // заставка — сначала
        guard app.greet == nil, isNew(p.id, seen: UserDefaults.standard.integer(forKey: key)), !busy else { return }
        app.greet = p
        UserDefaults.standard.set(p.id, forKey: key)
        await tell(p.id)
    }
    #if DEBUG
    @MainActor private static var shot = false
    #endif

    @MainActor private static var busy: Bool {
        let app = AppState.shared, nav = Nav.shared
        return !app.feedReady || app.loginFull != nil || app.consentAsk || app.accountsOpen || app.menuOpen || app.ideaOpen || app.goneDay != nil || StyleStore.shared.party != nil || !nav.barVisible
    }
    @MainActor private static func tell(_ id: Int) async {
        guard AppState.shared.me != nil else { return }
        _ = try? await API.shared.post("/api/popup/seen", ["id": id], as: JSONValue.self)
    }
}

/// Само окно — карточкой поверх экрана: картинка на всю ширину, слова и одна кнопка.
struct GreetCard: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        ZStack {
            if let g = app.greet {
                Color.black.opacity(0.45).ignoresSafeArea().onTapGesture { close() }.accessibilityHidden(true).transition(.opacity)
                card(g).transition(.scale(scale: 0.92).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.78), value: app.greet)
    }

    private func close() { app.greet = nil }

    private func card(_ g: NewsPopup) -> some View {
        ViewThatFits(in: .vertical) {
            content(g)
            ScrollView { content(g) }.scrollBounceBehavior(.basedOnSize)   // самый крупный шрифт
        }
        .frame(maxWidth: 400)
        .background(T.card)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .shadow(color: .black.opacity(0.22), radius: 30, y: 16)
        .padding(20)
        .onAppear { Haptic.success() }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { close() }
    }

    private func content(_ g: NewsPopup) -> some View {
        VStack(spacing: 0) {
            if let url = API.shared.media(g.image) { NewsPicture(url: url) }
            VStack(spacing: 10) {
                Text(g.title).font(.on(27, .heavy)).foregroundStyle(T.text).accessibilityAddTraits(.isHeader)
                if let b = g.body, !b.isEmpty { Text(b).font(.on(16.5)).foregroundStyle(T.text2).lineSpacing(3) }
                Button(g.button ?? "Понятно") { close() }.buttonStyle(TButton(kind: .dark)).padding(.top, 12).accessibilityIdentifier("greet-ok")
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 22).padding(.top, 22).padding(.bottom, 22)
        }
    }
}

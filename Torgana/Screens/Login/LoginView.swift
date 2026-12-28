import SwiftUI

// Вход и регистрация (26.12, по видео владельца и макету «Торгана: вид в приложении»): карточка с фигурой, одно поле за раз,
// кнопка сжимается в круг, фигура показывает итог. Вход: почта → пароль (→ код, если почта не подтверждена). Регистрация:
// почта → код из письма → имя → пароль с согласием (28.12). Успех — вспышка, «Вы вошли», затем наша загрузка «Открываем Торгану».
// Карточка — FigureCard.swift, шаги — FigureSteps.swift. Шторки «Войдите, чтобы…» нет (1.3): гостю сразу этот экран.
struct LoginView: View {
    /// post — новый человек пришёл разместить объявление: регистрация со своими словами.
    enum Mode { case login, register, post }

    var start: Mode = .login
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @StateObject private var card: FigureModel
    @State private var doc: String?

    init(start: Mode = .login) {
        self.start = start
        _card = StateObject(wrappedValue: FigureSteps.auth(register: start != .login, post: start == .post))
    }

    var body: some View {
        FigureScroll(card: card, seg: [("Вход", "inMail"), ("Регистрация", "upMail")], openDoc: { doc = $0 }) {
            if card.step.seg != nil && !card.focused && !card.over {   // при вводе — только карточка
                VStack(spacing: 10) {
                    Text("или").font(.on(13, .semibold)).foregroundStyle(T.faint)
                    AuthButtons()
                }
                .padding(.horizontal, 18).padding(.top, 22)
                .transition(.opacity)
            }
        }
        .safeAreaInset(edge: .top) { topBar }
        .background(T.bg.ignoresSafeArea())
        // Загрузка «Открываем Торгану» — поверх экрана входа (он открыт поверх приложения, где вуаль своя, та же).
        .overlay { VeilOverlay() }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: Binding(get: { doc.map(DocLink.init) }, set: { doc = $0?.slug })) { d in
            DocView(slug: d.slug, close: { doc = nil }).presentationDragIndicator(.visible)
        }
        .onChange(of: app.me?.id) { _, id in if id != nil { app.loginFull = nil; dismiss() } }
        .task { await AppleSignIn.shared.prefetchNonce() }
        #if DEBUG
        .task { if UserDefaults.standard.bool(forKey: "autoAuth") { await autopilot() } }
        #endif
    }

    private var topBar: some View {
        HStack {
            Button { if !card.busy && !card.over && !card.back() { dismiss() } } label: {
                Image(systemName: card.step.prev != nil && !card.over ? "chevron.left" : "xmark").font(.system(size: 16, weight: .bold)).foregroundStyle(T.text)
                    .frame(width: 42, height: 42).background(Circle().fill(T.raisedSm))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(AuthPressStyle())
            .accessibilityLabel(card.step.prev != nil ? "Назад" : "Закрыть")
            Spacer()
            AuthThemePill()
        }
        .padding(.horizontal, 18).padding(.top, 6).padding(.bottom, 4)
    }

    #if DEBUG
    /// Проверка на CI (-autoAuth YES, demo-server с AUTH_FLOW=1): экран сам проходит вход или регистрацию теми же шагами,
    /// что человек, — без виртуальной клавиатуры, которая на медленном Mac теряет буквы. Итог видно по запросам к серверу.
    private func autopilot() async {
        func fill(_ step: String, _ text: String) async {
            for _ in 0..<60 where card.step.id != step || card.busy { try? await Task.sleep(for: .milliseconds(300)) }
            guard card.step.id == step else { return }
            card.value = text
            try? await Task.sleep(for: .milliseconds(600))
            await card.advance()
        }
        try? await Task.sleep(for: .seconds(1.2))
        if start == .register {
            await fill("upMail", "anna.\(Int(Date().timeIntervalSince1970))@test.local")
            await fill("upCode", "123456")
            await fill("upName", "Анна")
            await fill("upPass", "Password123")             // без согласия дальше не пускает
            guard card.step.id == "upPass", !card.busy else { return }
            card.agreed = true
            await card.advance()
        } else {
            await fill("inMail", "ivan@example.com")
            await fill("inPass", "wrong-pass")
            guard card.fails > 0 else { return }            // неверный пароль — «не подошло», поле снова пустое
            await fill("inPass", "Password123")
        }
    }
    #endif
}

/// Карточка на экране: клавиатура открылась или шаг сменился — низ карточки (кнопка) остаётся на виду.
struct FigureScroll<Below: View>: View {
    @ObservedObject var card: FigureModel
    var seg: [(String, String)] = []
    var openDoc: (String) -> Void = { _ in }
    @ViewBuilder var below: () -> Below

    var body: some View {
        GeometryReader { geo in
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        FigureCard(card: card, seg: seg, openDoc: openDoc).padding(.horizontal, 18).padding(.top, 10)
                            // Поднимаем до кнопки, а не до края карточки: верх не задевает «назад».
                            .overlay(alignment: .bottom) { Color.clear.frame(height: 1).id("card-bottom").padding(.bottom, 26) }
                        Color.clear.frame(height: 8)
                        below()
                        Spacer(minLength: 24)
                    }
                    .frame(minHeight: geo.size.height, alignment: .top)
                }
                .scrollDismissesKeyboard(.interactively)
                .scrollClipDisabled()
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in show(proxy) }
                .onChange(of: card.turn) { _, _ in
                    guard card.focused else { return }
                    Task { try? await Task.sleep(for: .milliseconds(420)); show(proxy) }
                }
            }
        }
    }

    /// Экран высокий — карточка помещается целиком и стоит на месте; низкий (iPhone SE) — приподнимаем до кнопки.
    private func show(_ proxy: ScrollViewProxy) {
        withAnimation(.spring(response: 0.5, dampingFraction: 1)) { proxy.scrollTo("card-bottom", anchor: .bottom) }
    }
}

/// Документ (правила, согласие) — родной экран в окне поверх входа.
private struct DocLink: Identifiable {
    let slug: String
    var id: String { slug }
}

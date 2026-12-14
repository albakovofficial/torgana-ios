import SwiftUI

// Вход и регистрация — отдельные экраны. 14 декабря — дизайн по видео владельца в палитре Торганы (как на сайте,
// 1.89.0): карточка с мягким синим свечением, знак на белой плитке и заголовок в строку, подписи над полями,
// поля-заливки, кнопка-прямоугольник со свечением, «Продолжить с Apple», внизу — ссылка на соседний экран.
// После регистрации (или входа с неподтверждённой почтой) — код из письма.
// Гостю вход предлагается шторкой (LoginSheet в AuthButtons.swift, решение 25.11): во вкладках «Избранное», «+», «Сообщения»,
// «Профиль» и по кнопкам «Написать», «♡», «Подписаться»; «Войти по почте» в шторке открывает этот экран.
struct LoginView: View {
    enum Mode { case login, register, code }

    var start: Mode = .login
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @Environment(\.dismiss) private var dismiss
    @State private var mode: Mode = .login
    @State private var back: Mode = .login     // куда вернуться с экрана кода
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var consent = false
    @State private var error: String?
    @State private var doc: String?
    @State private var pwPhase: PasswordFX.Phase = .idle   // анимация пароля (PasswordFX.swift)
    @State private var pwBad = false
    @State private var pwReason: String?                      // почему пароль не подошёл — под полем
    @State private var cta: CTA = .idle

    var body: some View {
        Group {
            if mode == .code {
                CodeStep(email: email, back: { withAnimation { mode = back } }, done: { await app.withVeil { await AuthButtons.signedIn() } })
            } else {
                form
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: Binding(get: { doc.map(DocLink.init) }, set: { doc = $0?.slug })) { d in
            DocView(slug: d.slug, close: { doc = nil }).presentationDragIndicator(.visible)
        }
        .onChange(of: app.me?.id) { _, id in if id != nil { dismiss() } }
        .onAppear { mode = start }
        .task { await AppleSignIn.shared.prefetchNonce() }
    }

    // MARK: - Вход / регистрация

    private var register: Bool { mode == .register }

    private var form: some View {
        ScrollView {
            VStack(spacing: 0) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(T.text)
                            .frame(width: 40, height: 40).background(Circle().fill(T.card))
                            .overlay(Circle().strokeBorder(T.line, lineWidth: 1))
                    }
                    .accessibilityLabel("Закрыть")
                    Spacer()
                }
                .padding(.horizontal, 18).padding(.top, 8)
                card.padding(.horizontal, 16).padding(.top, 22)
                Button {
                    withAnimation(.easeOut(duration: 0.2)) { mode = register ? .login : .register; error = nil; pwReason = nil }
                } label: {
                    (Text(register ? "Уже есть аккаунт? " : "Нет аккаунта? ").foregroundStyle(T.muted)
                     + Text(register ? "Войти" : "Зарегистрироваться").foregroundStyle(T.text).fontWeight(.bold))
                        .font(.on(15.5))
                }
                .buttonStyle(.plain)
                .padding(.top, 22).padding(.bottom, 30)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(T.bg.ignoresSafeArea())
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                BrandTile(size: 54)
                    .shadow(color: T.accent.opacity(0.45), radius: 12, y: 8)
                    .overlay(RoundedRectangle(cornerRadius: 54 * 0.225, style: .continuous).strokeBorder(Color.black.opacity(0.06), lineWidth: 1))
                VStack(alignment: .leading, spacing: 3) {
                    Text(register ? "Регистрация" : "Вход").font(.on(22, .heavy)).foregroundStyle(T.text)
                    Text(register ? "Объявления бесплатно и без лимитов." : "Рады видеть вас снова — войдите, чтобы писать продавцам.")
                        .font(.on(14.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.bottom, 6)
            if register { labeled("Имя") { AuthField(placeholder: "Как к вам обращаться", text: $name, content: .name) } }
            labeled("Email") { AuthField(placeholder: "name@mail.ru", text: $email, keyboard: .emailAddress, content: .username) }
            labeled("Пароль") {
                VStack(alignment: .leading, spacing: 10) {
                    PasswordFX(placeholder: register ? "Придумайте пароль" : "Ваш пароль", text: $password, phase: pwPhase, bad: pwBad,
                               register: register, content: register ? .newPassword : .password)
                        .onChange(of: password) { _, _ in if pwPhase == .idle { pwBad = false; pwReason = nil } }
                    if register { hint } else {
                        Button("Забыли пароль?") { nav.push(.forgot); dismiss() }
                            .font(.on(14.5, .semibold)).foregroundStyle(T.accent)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
            if register { consentRow }
            if let error { Text(error).font(.on(14)).foregroundStyle(T.danger).fixedSize(horizontal: false, vertical: true) }
            Button { Task { await submit() } } label: { ctaLabel }
                .buttonStyle(AuthCTAStyle())
                .disabled(cta != .idle)
            HStack(spacing: 12) {
                Rectangle().fill(T.line).frame(height: 1)
                Text("или").font(.on(13)).foregroundStyle(T.faint)
                Rectangle().fill(T.line).frame(height: 1)
            }
            AuthButtons()
        }
        .padding(.horizontal, 20).padding(.vertical, 24)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(T.card))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(T.line, lineWidth: 1))
        .background(alignment: .top) {
            Ellipse().fill(T.accent.opacity(0.34)).frame(height: 150).padding(.horizontal, 24).offset(y: -26).blur(radius: 30)
        }
        .shadow(color: T.accent.opacity(0.22), radius: 30, y: 22)
    }

    private func labeled<V: View>(_ title: String, @ViewBuilder _ content: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.on(14, .semibold)).foregroundStyle(T.text2)
            content()
        }
    }

    /// Подсказка под паролем при регистрации — как на сайте; после неудачи — причина.
    private var hint: some View {
        let lv = PasswordFX.level(password)
        let text = pwReason ?? ["Минимум 8 символов, заглавная буква и цифра", PasswordRule.problem(password) ?? "",
                                "Неплохо. Ещё пара символов — будет надёжнее", "Надёжный пароль"][lv]
        let color: Color = pwReason != nil || lv == 1 ? T.danger : lv == 2 ? Color(hex: 0xB45309) : lv == 3 ? T.good : T.muted
        return Text(text).font(.on(13)).foregroundStyle(color)
            .opacity(pwPhase == .idle || pwPhase == .wave || pwPhase == .gather || pwPhase == .dot || pwPhase == .ok ? 1 : 0)
            .animation(.easeOut(duration: 0.2), value: pwPhase)
    }

    private var consentRow: some View {
        Button { consent.toggle(); Haptic.tap() } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "checkmark").font(.system(size: 13, weight: .heavy)).foregroundStyle(.white)
                    .opacity(consent ? 1 : 0)
                    .frame(width: 24, height: 24)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(consent ? T.accentFill : .clear))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(consent ? .clear : T.faint, lineWidth: 1.5))
                Text("Принимаю [правила Торганы](torgana-doc://rules) и даю согласие на [обработку данных](torgana-doc://consent)")
                    .font(.on(13.5)).foregroundStyle(T.muted).tint(T.accent).multilineTextAlignment(.leading)
                    .environment(\.openURL, OpenURLAction { url in doc = url.host; return .handled })
            }
        }
        .buttonStyle(.plain)
    }

    /// Подпись кнопки сменяется: старая уезжает вверх, новая въезжает снизу.
    enum CTA: Equatable { case idle, busy, created }

    private var ctaLabel: some View {
        ZStack {
            switch cta {
            case .idle: Text(register ? "Создать аккаунт" : "Войти").transition(.push(from: .bottom))
            case .busy:
                HStack(spacing: 8) { ProgressView().tint(.white).controlSize(.small); Text(register ? "Создаём аккаунт" : "Входим") }
                    .transition(.push(from: .bottom))
            case .created: Text(register ? "Аккаунт создан" : "Готово").transition(.push(from: .bottom))
            }
        }
        .animation(.timingCurve(0.3, 0.8, 0.3, 1, duration: 0.28), value: cta)
    }

    // MARK: - Запросы

    private struct AuthResult: Decodable { let needCode: Bool?; let email: String? }
    private struct RegisterBody: Encodable { let name: String; let email: String; let password: String; let consent: Bool; let src: String }

    private func submit() async {
        error = nil
        let mail = email.trimmingCharacters(in: .whitespaces)
        if register {
            guard name.trimmingCharacters(in: .whitespaces).count >= 2 else { error = "Укажите имя"; return }
            if let p = PasswordRule.problem(password) { await dropPassword(); pwReason = p; return }
            guard consent else { error = "Отметьте согласие с правилами и обработкой данных"; return }
        }
        cta = .busy
        let started = Date()
        do {
            let r: AuthResult = register
                ? try await API.shared.post("/api/auth/register", RegisterBody(name: name, email: mail, password: password, consent: true, src: "ios"))
                : try await API.shared.post("/api/auth/login", ["email": mail, "password": password])
            let left = (register ? 0.8 : 0) - Date().timeIntervalSince(started)
            if left > 0 { try? await Task.sleep(for: .seconds(left)) }
            if r.needCode == true && !register {
                cta = .idle
                if let e = r.email { email = e }
                back = mode
                withAnimation { mode = .code }
                return
            }
            // Верный пароль: «Аккаунт создан», точки волной зеленеют и слетаются в галочку.
            cta = .created
            await winPassword()
            if r.needCode == true {
                if let e = r.email { email = e }
                back = mode
                withAnimation { mode = .code }
                cta = .idle; pwPhase = .idle
                return
            }
            await app.withVeil { await AuthButtons.signedIn() }
            pwPhase = .idle; cta = .idle
        } catch {
            cta = .idle
            let text = error.userMessage("Нет связи с Торганой — попробуйте ещё раз")
            if !register || text.lowercased().contains("парол") { await dropPassword() }
            self.error = text
        }
    }

    /// Неверный пароль: линия вспыхивает и наклоняется, точки падают, скатываются вправо и тают; поле очищается.
    private func dropPassword() async {
        Haptic.impact(.medium)
        pwPhase = .flash
        try? await Task.sleep(for: .milliseconds(70))
        pwPhase = .tilt
        try? await Task.sleep(for: .milliseconds(150))
        pwPhase = .drop
        try? await Task.sleep(for: .milliseconds(240))
        pwPhase = .roll
        try? await Task.sleep(for: .milliseconds(1330))
        password = ""
        pwPhase = .idle
        pwBad = true
    }

    /// Верный пароль: волна → точки слетаются в одну зелёную → круг с галочкой.
    private func winPassword() async {
        let n = Double(min(password.count, 24))
        pwPhase = .wave
        try? await Task.sleep(for: .seconds(0.16 + n * 0.022))
        pwPhase = .gather
        try? await Task.sleep(for: .seconds(0.38 + n * 0.016))
        pwPhase = .dot
        try? await Task.sleep(for: .milliseconds(260))
        Haptic.success()
        pwPhase = .ok
        try? await Task.sleep(for: .milliseconds(750))
    }
}

/// Главная кнопка входа: прямоугольник со скруглением, синий градиент и свечение (по видео владельца).
private struct AuthCTAStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.on(16.5, .bold)).foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x4A77FF), Color(hex: 0x2A55F0)], startPoint: .top, endPoint: .bottom)))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(.white.opacity(0.18), lineWidth: 1))
            .shadow(color: Color(hex: 0x2F5BFF).opacity(0.5), radius: 12, y: 8)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Документ (соглашение, согласие) — родной экран в окне поверх входа.
private struct DocLink: Identifiable {
    let slug: String
    var id: String { slug }
}

// MARK: - Поле с значком: подсветка при вводе, «глазок» у пароля

struct AuthField: View {
    var icon: String?
    let placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    var secure = false
    var content: UITextContentType? = nil
    @State private var shown = false
    @FocusState private var focused: Bool

    init(icon: String? = nil, placeholder: String, text: Binding<String>, keyboard: UIKeyboardType = .default, secure: Bool = false,
         content: UITextContentType? = nil) {
        self.icon = icon
        self.placeholder = placeholder
        _text = text
        self.keyboard = keyboard
        self.secure = secure
        self.content = content
    }

    var body: some View {
        HStack(spacing: 12) {
            if let icon { Image(systemName: icon).font(.system(size: 17)).foregroundStyle(focused ? T.accent : T.faint).frame(width: 22) }
            Group {
                if secure && !shown { SecureField(placeholder, text: $text) } else { TextField(placeholder, text: $text) }
            }
            .focused($focused)
            .keyboardType(keyboard)
            .textContentType(content)
            .textInputAutocapitalization(keyboard == .emailAddress || secure ? .never : .words)
            .autocorrectionDisabled()
            .font(.on(16.5)).foregroundStyle(T.text)
            if secure {
                Button { shown.toggle() } label: {
                    Image(systemName: shown ? "eye.slash" : "eye").font(.system(size: 16)).foregroundStyle(T.faint)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(shown ? "Скрыть пароль" : "Показать пароль")
            }
        }
        .padding(.horizontal, 16).frame(height: icon == nil ? 50 : 56)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(T.surface))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(focused ? T.accent.opacity(0.55) : .clear, lineWidth: 1.5))
        .shadow(color: focused ? T.accent.opacity(0.14) : .clear, radius: 6)
        .animation(.easeOut(duration: 0.15), value: focused)
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }
}

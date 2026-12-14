import SwiftUI

// Вход и регистрация — отдельные экраны (решение 25.11, макет «A+C, вариант 2»): градиентная шапка со «стеклянными»
// плашками категорий, поля на белой карточке поверх шапки, «Продолжить с Apple», внизу — ссылка
// на соседний экран. После регистрации (или входа с неподтверждённой почтой) — код из письма.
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
    @State private var busy = false
    @State private var error: String?
    @State private var doc: String?
    @State private var pwPhase: PasswordFX.Phase = .idle   // анимация пароля (PasswordFX.swift)
    @State private var pwBad = false

    var body: some View {
        Group {
            if mode == .code {
                CodeStep(email: email, back: { withAnimation { mode = back } }, done: { await app.withVeil("Почта подтверждена") { await AuthButtons.signedIn() } })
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
                header
                card.padding(.horizontal, 14).padding(.top, -64)
                Button {
                    withAnimation(.easeOut(duration: 0.2)) { mode = register ? .login : .register; error = nil }
                } label: {
                    (Text(register ? "Уже есть профиль? " : "Нет профиля? ").foregroundStyle(T.muted)
                     + Text(register ? "Войти" : "Зарегистрироваться").foregroundStyle(T.accent).fontWeight(.bold))
                        .font(.on(15.5))
                }
                .buttonStyle(.plain)
                .padding(.top, 24).padding(.bottom, 30)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.dyn(0xF5F7FC, 0x0F121B).ignoresSafeArea())
    }

    private var header: some View {
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 40, height: 40).background(Circle().fill(.white.opacity(0.18)))
                }
                .accessibilityLabel("Закрыть")
                Spacer()
                BrandTile(size: 40)
            }
            .padding(.horizontal, 22).padding(.top, 8)
            CategoryChips().padding(.horizontal, 10).padding(.top, 14)
            Text(register ? "Создайте профиль" : "С возвращением!")
                .font(.on(30, .heavy)).foregroundStyle(.white).padding(.top, 18)
                .lineLimit(1).minimumScaleFactor(0.45).padding(.horizontal, 16)   // крупный шрифт: меньше, но целым словом
            Text(register ? "Бесплатно — объявления, избранное и чаты" : "Войдите, чтобы писать продавцам")
                .font(.on(15)).foregroundStyle(.white.opacity(0.85)).padding(.top, 5)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 92)
        .background {
            AuthGradient()
                .overlay(alignment: .topTrailing) { Circle().fill(.white.opacity(0.08)).frame(width: 260, height: 260).offset(x: 80, y: -60) }
                .clipped()
                .padding(.top, -600)          // при оттягивании вниз сверху тоже градиент
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 12) {
            if register { AuthField(icon: "person", placeholder: "Имя", text: $name, content: .name) }
            AuthField(icon: "envelope", placeholder: "Почта", text: $email, keyboard: .emailAddress, content: .username)
            PasswordFX(placeholder: register ? "Придумайте пароль" : "Пароль", text: $password, phase: pwPhase, bad: pwBad,
                       content: register ? .newPassword : .password)
                .onChange(of: password) { _, _ in if pwPhase == .idle { pwBad = false } }
            if register {
                if !password.isEmpty { Strength(password: password) }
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
                .buttonStyle(.plain).padding(.top, 4)
            } else {
                HStack {
                    Spacer()
                    Button("Забыли пароль?") { nav.push(.forgot); dismiss() }
                        .font(.on(14.5, .semibold)).foregroundStyle(T.accent)
                }
            }
            if let error { Text(error).font(.on(14)).foregroundStyle(T.danger).fixedSize(horizontal: false, vertical: true) }
            Button { Task { busy = true; await submit(); busy = false } } label: {
                if busy { ProgressView().tint(.white) } else { Text(register ? "Создать профиль" : "Войти") }
            }
            .buttonStyle(TButton(kind: .accent, height: 54))
            .disabled(busy)
            .padding(.top, 2)
            HStack(spacing: 12) {
                Rectangle().fill(T.line).frame(height: 1)
                Text("или").font(.on(13)).foregroundStyle(T.faint)
                Rectangle().fill(T.line).frame(height: 1)
            }
            .padding(.vertical, 4)
            AuthButtons()
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(T.card))
        .shadow(color: Color(hex: 0x161A2B).opacity(0.12), radius: 25, y: 14)
    }

    // MARK: - Запросы    // MARK: - Запросы

    private struct AuthResult: Decodable { let needCode: Bool?; let email: String? }
    private struct RegisterBody: Encodable { let name: String; let email: String; let password: String; let consent: Bool; let src: String }

    private func submit() async {
        error = nil
        let mail = email.trimmingCharacters(in: .whitespaces)
        do {
            let r: AuthResult
            if register {
                guard name.trimmingCharacters(in: .whitespaces).count >= 2 else { error = "Укажите имя"; return }
                if let p = PasswordRule.problem(password) { await dropPassword(); error = p; return }
                guard consent else { error = "Отметьте согласие с правилами и обработкой данных"; return }
                r = try await API.shared.post("/api/auth/register", RegisterBody(name: name, email: mail, password: password, consent: true, src: "ios"))
            } else {
                r = try await API.shared.post("/api/auth/login", ["email": mail, "password": password])
            }
            if r.needCode == true {
                if let e = r.email { email = e }
                back = mode
                withAnimation { mode = .code }
                return
            }
            // Верный пароль: точки в зелёную галочку, затем «Входим…» со знаком-монетой поверх размытого экрана.
            withAnimation { pwPhase = .won }
            try? await Task.sleep(for: .milliseconds(560))
            pwPhase = .ok
            try? await Task.sleep(for: .milliseconds(450))
            await app.withVeil { await AuthButtons.signedIn() }
            pwPhase = .idle
        } catch {
            let text = error.userMessage("Нет связи с Торганой — попробуйте ещё раз")
            if !register || text.lowercased().contains("парол") { await dropPassword() }
            self.error = text
        }
    }

    /// Неверный пароль: линия наклоняется, точки скатываются, поле очищается, линия остаётся красной.
    private func dropPassword() async {
        Haptic.impact(.medium)
        pwPhase = .drop
        try? await Task.sleep(for: .milliseconds(270))
        pwPhase = .slide
        try? await Task.sleep(for: .milliseconds(1000))
        password = ""
        pwPhase = .idle
        pwBad = true
    }

}

/// Документ (соглашение, согласие) — родной экран в окне поверх входа.
private struct DocLink: Identifiable {
    let slug: String
    var id: String { slug }
}

// MARK: - Поле с значком: подсветка при вводе, «глазок» у пароля

struct AuthField: View {
    let icon: String
    let placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    var secure = false
    var content: UITextContentType? = nil
    @State private var shown = false
    @FocusState private var focused: Bool

    init(icon: String, placeholder: String, text: Binding<String>, keyboard: UIKeyboardType = .default, secure: Bool = false,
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
            Image(systemName: icon).font(.system(size: 17)).foregroundStyle(focused ? T.accent : T.faint).frame(width: 22)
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
        .padding(.horizontal, 16).frame(height: 56)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(focused ? T.card : T.surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(focused ? T.accent : .clear, lineWidth: 1.5))
        .shadow(color: focused ? T.accent.opacity(0.15) : .clear, radius: 6)
        .animation(.easeOut(duration: 0.15), value: focused)
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }
}

// MARK: - Надёжность пароля

private struct Strength: View {
    let password: String

    private var score: Int {
        var s = 0
        if password.count >= 8 { s += 1 }
        if password.count >= 12 { s += 1 }
        if password.rangeOfCharacter(from: .decimalDigits) != nil && password.rangeOfCharacter(from: .letters) != nil { s += 1 }
        if password.rangeOfCharacter(from: .uppercaseLetters) != nil && password.rangeOfCharacter(from: .lowercaseLetters) != nil
            || password.rangeOfCharacter(from: CharacterSet.alphanumerics.inverted) != nil { s += 1 }
        return PasswordRule.problem(password) != nil ? 0 : max(s, 1)
    }

    var body: some View {
        let (label, color): (String, Color) = switch score {
        case 0: (password.count < 8 ? "Нужно ещё \(8 - password.count) \(Fmt.plural(8 - password.count, "символ", "символа", "символов")), заглавная буква и цифра" : PasswordRule.problem(password) ?? "", T.danger)
        case 1: ("Слабый пароль", Color(hex: 0xE9A23B))
        case 2: ("Неплохой пароль", Color(hex: 0xE9A23B))
        case 3: ("Хороший пароль", T.good)
        default: ("Надёжный пароль", T.good)
        }
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ForEach(0..<4, id: \.self) { i in Capsule().fill(i < max(score, 1) ? color : T.line).frame(height: 4) }
            }
            Text(label).font(.on(12.5, .semibold)).foregroundStyle(color)
        }
        .padding(.horizontal, 4)
    }
}

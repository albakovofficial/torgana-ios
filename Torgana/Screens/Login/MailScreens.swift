import SwiftUI

// Восстановление пароля и ссылки из писем (auth.js сайта: viewForgot, viewReset, viewMailLink) — родными экранами.
// Ссылки из писем (torgana.ru/reset, /verify, /unsubscribe) открывают приложение (Universal Links) сразу здесь.

/// Каркас таких экранов: «‹», значок, заголовок, пояснение и содержимое.
private struct MailPage<Content: View>: View {
    let icon: String
    let title: String
    let text: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageHeader()
                Image(systemName: icon).font(.system(size: 26, weight: .medium)).foregroundStyle(T.accent)
                    .frame(width: 64, height: 64).background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.accentSoft))
                    .padding(.top, 24)
                Text(title).font(.on(28, .heavy)).foregroundStyle(T.text).padding(.top, 18)
                Text(text).font(.on(15.5)).foregroundStyle(T.muted).lineSpacing(3).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                VStack(alignment: .leading, spacing: 12) { content() }.padding(.top, 24)
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .scrollDismissesKeyboard(.interactively)
        .sitePage()
    }
}

/// «Забыли пароль?» — письмо со ссылкой на новый пароль. Ответ одинаковый, есть такой профиль или нет.
struct ForgotView: View {
    @EnvironmentObject private var app: AppState
    @State private var email = ""
    @State private var busy = false
    @State private var error: String?
    @State private var sent = false

    var body: some View {
        if sent {
            MailPage(icon: "envelope.open", title: "Проверьте почту",
                     text: "Если такой аккаунт есть, мы отправили письмо со ссылкой для нового пароля.") {
                EnvelopeFX().frame(maxWidth: .infinity)
                VStack(spacing: 0) {
                    Label("Ссылка действует 1 час", systemImage: "clock").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    Divider()
                    Label("Не видно письма? Загляните в «Спам»", systemImage: "folder").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .font(.on(14.5)).foregroundStyle(T.text)
                .padding(.horizontal, 16).padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.surface))
                Button("Вернуться ко входу") { app.loginFull = .login }.buttonStyle(TButton(kind: .soft, height: 54))
            }
        } else {
            MailPage(icon: "key", title: "Забыли пароль?", text: "Пришлём на почту ссылку, по которой можно задать новый пароль.") {
                AuthField(icon: "envelope", placeholder: "Почта аккаунта", text: $email, keyboard: .emailAddress, content: .username)
                if let error { Text(error).font(.on(14)).foregroundStyle(T.danger).fixedSize(horizontal: false, vertical: true) }
                Button { Task { await send() } } label: { if busy { ProgressView().tint(T.onInk) } else { Text("Отправить ссылку") } }
                    .buttonStyle(TButton(kind: .dark, height: 54))
                    .disabled(busy || !email.contains("@"))
                Button { app.loginFull = .login } label: {
                    (Text("Вспомнили? ").foregroundStyle(T.muted) + Text("Войти").foregroundStyle(T.accent).fontWeight(.bold)).font(.on(15))
                }
                .buttonStyle(.plain).frame(maxWidth: .infinity).padding(.top, 6)
            }
            .onAppear { if email.isEmpty { email = app.me?.email ?? "" } }
        }
    }

    private func send() async {
        busy = true
        defer { busy = false }
        do {
            _ = try await API.shared.post("/api/auth/forgot", ["email": email.trimmingCharacters(in: .whitespaces)], as: JSONValue.self)
            Haptic.success()
            withAnimation(.easeInOut(duration: 0.4)) { sent = true }
        } catch { self.error = error.userMessage() }
    }
}

/// Новый пароль по ссылке из письма: ссылка действует час и один раз; после смены — вход и выход на других устройствах.
struct ResetView: View {
    let token: String
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @State private var valid: Bool?
    @State private var password = ""
    @State private var again = ""
    @State private var busy = false
    @State private var error: String?
    @State private var changed = false

    var body: some View {
        Group {
            if changed {
                VStack(spacing: 0) {
                    Image(systemName: "checkmark").font(.system(size: 48, weight: .heavy)).foregroundStyle(.white)
                        .frame(width: 112, height: 112).background(Circle().fill(T.good))
                        .background(Circle().fill(T.good.opacity(0.16)).frame(width: 136, height: 136))
                        .shadow(color: T.good.opacity(0.3), radius: 18, y: 12)
                        .transition(.scale(scale: 0.2).combined(with: .opacity))
                    Text("Пароль изменён").font(.on(28, .heavy)).foregroundStyle(T.text).padding(.top, 34)
                    Text("Сейчас войдём. На других устройствах мы вышли из аккаунта — там войдите с новым паролем.")
                        .font(.on(15.5)).foregroundStyle(T.muted).multilineTextAlignment(.center).padding(.top, 8).padding(.horizontal, 24)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .sitePage()
            } else {
            switch valid {
            case .none:
                MailPage(icon: "key", title: "Новый пароль", text: "Проверяем ссылку…") { LoadingView() }
            case .some(false):
                MailPage(icon: "clock.badge.exclamationmark", title: "Ссылка устарела",
                         text: "Она действует 1 час и срабатывает один раз. Запросите новую — это займёт минуту.") {
                    Button("Получить новую ссылку") { nav.push(.forgot) }.buttonStyle(TButton(kind: .dark, height: 54))
                }
            case .some(true):
                MailPage(icon: "key", title: "Новый пароль", text: "Придумайте пароль — после смены мы выйдем из аккаунта на других устройствах.") {
                    AuthField(icon: "lock", placeholder: "Новый пароль", text: $password, secure: true, content: .newPassword)
                    PasswordRules(password: password)
                    AuthField(icon: "lock", placeholder: "Ещё раз", text: $again, secure: true, content: .newPassword)
                    if !again.isEmpty && (again == password || again.count >= password.count) {
                        Text(again == password ? "Пароли совпадают" : "Пароли не совпадают").font(.on(13)).foregroundStyle(again == password ? T.good : T.danger)
                    }
                    if let error { Text(error).font(.on(14)).foregroundStyle(T.danger).fixedSize(horizontal: false, vertical: true) }
                    Button { Task { await save() } } label: { if busy { ProgressView().tint(T.onInk) } else { Text("Сохранить и войти") } }
                        .buttonStyle(TButton(kind: .dark, height: 54))
                        .disabled(busy || PasswordRule.problem(password) != nil || again.isEmpty)
                }
            }
            }
        }
        .task {
            guard valid == nil else { return }
            let r: JSONValue? = try? await API.shared.get("/api/auth/reset", query: ["token": token])
            if case .bool(let ok) = r?["valid"] ?? .null { valid = ok } else { valid = false }
        }
    }

    private func save() async {
        guard password == again else { error = "Пароли не совпадают"; return }
        busy = true
        defer { busy = false }
        do {
            _ = try await API.shared.post("/api/auth/reset", ["token": token, "password": password], as: JSONValue.self)
            // «Пароль изменён» с большой галочкой, затем «Входим…» с монетой и профиль.
            withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) { changed = true }
            Haptic.success()
            try? await Task.sleep(for: .seconds(1.5))
            await app.withVeil { await AuthButtons.signedIn() }
            nav.open(path: "/profile")
        } catch { self.error = error.userMessage() }
    }
}

/// Ссылка из письма: подтверждение почты (сразу) или отписка (по кнопке — почтовики иногда сами открывают ссылки).
struct MailLinkView: View {
    let link: MailLink
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @State private var state: Result<String, APIError>?
    @State private var busy = false

    private var isFollow: Bool { (link.params["k"] ?? "").firstMatch(of: #/^follow-\d+$/#) != nil }
    private var what: String {
        if isFollow { return "о новых объявлениях этого продавца" }
        return ["messages": "о новых сообщениях", "moderation": "о решениях модерации", "digest": "с подборкой за день", "all": "с уведомлениями"][link.params["k"] ?? ""] ?? "с уведомлениями"
    }

    var body: some View {
        Group {
            switch state {
            case .some(.failure(let e)):
                MailPage(icon: "exclamationmark.triangle", title: "Не получилось", text: e.message) { home }
            case .some(.success(let text)):
                MailPage(icon: "checkmark.circle", title: link.kind == .verify ? "Email подтверждён" : "Готово", text: text) { home }
            case .none where link.kind == .verify:
                MailPage(icon: "envelope", title: "Подтверждение email", text: "Подтверждаем почту…") { LoadingView() }
            case .none:
                MailPage(icon: "envelope.badge", title: isFollow ? "Отписаться от продавца?" : "Отписаться?",
                         text: isFollow ? "Подписка на продавца будет отменена: не будем присылать его новые объявления. Подписаться снова можно в его профиле."
                                        : "Больше не будем присылать письма \(what). Включить их снова можно в профиле, в разделе «Уведомления».") {
                    Button { Task { await run() } } label: { if busy { ProgressView().tint(T.onInk) } else { Text("Отписаться") } }
                        .buttonStyle(TButton(kind: .dark, height: 54)).disabled(busy)
                }
            }
        }
        .task { if link.kind == .verify && state == nil { await run() } }
    }

    private var home: some View {
        Button(app.me != nil ? "В профиль" : "На главную") { nav.open(path: app.me != nil ? "/profile" : "/") }
            .buttonStyle(TButton(kind: .dark, height: 54))
    }

    private func run() async {
        busy = true
        defer { busy = false }
        do {
            if link.kind == .verify {
                _ = try await API.shared.post("/api/auth/verify", ["token": link.params["token"] ?? ""], as: JSONValue.self)
                await app.refreshMe()
                state = .success("Спасибо! Теперь мы будем сообщать о новых сообщениях и сможем помочь восстановить доступ к аккаунту.")
            } else {
                _ = try await API.shared.post("/api/unsubscribe", ["t": link.params["t"] ?? "", "k": link.params["k"] ?? ""], as: JSONValue.self)
                state = .success("Письма \(what) больше не придут.")
            }
        } catch {
            state = .failure((error as? APIError) ?? APIError(status: 0, message: error.userMessage()))
        }
    }
}

/// Новый пароль: полоска из четырёх частей и условия с галочками (спецсимвол — желательно), как на сайте (pwRules).
struct PasswordRules: View {
    let password: String

    private var rules: [(String, Bool)] {
        [("Не меньше 8 символов", password.count >= 8),
         ("Заглавная буква", password.rangeOfCharacter(from: .uppercaseLetters) != nil),
         ("Цифра", password.rangeOfCharacter(from: .decimalDigits) != nil),
         ("Спецсимвол — желательно: ! ? # -", password.rangeOfCharacter(from: CharacterSet.alphanumerics.inverted) != nil)]
    }

    var body: some View {
        let met = rules.filter(\.1).count
        let color: Color = met <= 1 ? T.danger : met == 2 ? Color(hex: 0xD97706) : T.good
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ForEach(0..<4, id: \.self) { i in Capsule().fill(i < met ? color : T.line).frame(height: 5) }
            }
            ForEach(rules, id: \.0) { rule in
                HStack(spacing: 8) {
                    Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(.white)
                        .frame(width: 18, height: 18).background(Circle().fill(rule.1 ? T.good : T.line))
                        .scaleEffect(rule.1 ? 1 : 0.75)
                    Text(rule.0).font(.on(13.5)).foregroundStyle(rule.1 ? T.text : T.muted)
                }
                .animation(.spring(response: 0.35, dampingFraction: 0.55), value: rule.1)
            }
        }
        .animation(.easeOut(duration: 0.25), value: met)
        .accessibilityElement(children: .combine)
    }
}

/// Конверт, из которого выезжает письмо (экран «Проверьте почту»).
struct EnvelopeFX: View {
    @State private var out = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: 0x2F5BFF))
                .frame(width: 120, height: 82).offset(y: 52)
            Path { p in p.move(to: CGPoint(x: 15, y: 66)); p.addLine(to: CGPoint(x: 75, y: 22)); p.addLine(to: CGPoint(x: 135, y: 66)); p.closeSubpath() }
                .fill(Color(hex: 0x2449D8))
            VStack(alignment: .leading, spacing: 7) {
                Capsule().fill(Color(hex: 0x101318)).frame(width: 40, height: 5)
                Capsule().fill(Color(hex: 0xC9CFDA)).frame(width: 62, height: 4)
                Capsule().fill(Color(hex: 0xC9CFDA)).frame(width: 50, height: 4)
                Capsule().fill(Color(hex: 0xFF8A3D)).frame(width: 34, height: 9)
            }
            .padding(12)
            .frame(width: 86, height: 70, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white))
            .offset(y: out ? 14 : 62)
            Path { p in
                p.move(to: CGPoint(x: 15, y: 72)); p.addLine(to: CGPoint(x: 75, y: 108)); p.addLine(to: CGPoint(x: 135, y: 72))
                p.addLine(to: CGPoint(x: 135, y: 120)); p.addQuadCurve(to: CGPoint(x: 121, y: 134), control: CGPoint(x: 135, y: 134))
                p.addLine(to: CGPoint(x: 29, y: 134)); p.addQuadCurve(to: CGPoint(x: 15, y: 120), control: CGPoint(x: 15, y: 134)); p.closeSubpath()
            }
            .fill(Color(hex: 0x4C80FF))
        }
        .frame(width: 150, height: 140)
        .accessibilityHidden(true)
        .onAppear {
            if reduceMotion { out = true } else { withAnimation(.timingCurve(0.2, 0.9, 0.25, 1, duration: 0.9).delay(0.35)) { out = true } }
        }
    }
}

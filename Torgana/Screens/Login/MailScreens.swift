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
                     text: "Если такой аккаунт есть, мы отправили письмо со ссылкой. Она действует 1 час. Письма нет — загляните в «Спам».") {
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
            withAnimation { sent = true }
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

    var body: some View {
        Group {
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
                    AuthField(icon: "lock", placeholder: "Ещё раз", text: $again, secure: true, content: .newPassword)
                    Text(PasswordRule.problem(password).map { _ in PasswordRule.hint } ?? "Пароль подходит").font(.on(12.5)).foregroundStyle(PasswordRule.problem(password) == nil && !password.isEmpty ? T.good : T.muted)
                    if let error { Text(error).font(.on(14)).foregroundStyle(T.danger).fixedSize(horizontal: false, vertical: true) }
                    Button { Task { await save() } } label: { if busy { ProgressView().tint(T.onInk) } else { Text("Сохранить и войти") } }
                        .buttonStyle(TButton(kind: .dark, height: 54))
                        .disabled(busy || PasswordRule.problem(password) != nil || again.isEmpty)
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
            await AuthButtons.signedIn()
            app.show("Пароль изменён")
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

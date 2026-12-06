import SwiftUI
import AuthenticationServices

// «Пароль и вход» (#sp сайта): Apple ID — системным окном Apple, Яндекс ID и VK ID — окном входа сервиса
// (единственное место настроек, где нужна страница: сервис входа живёт у Яндекса и VK), смена пароля.
// Отвязать можно всегда: пароль у профиля есть всегда.
struct PasswordSettings: View {
    @EnvironmentObject private var app: AppState
    @State private var current = ""
    @State private var fresh = ""
    @State private var saving = false
    @State private var busy: String?
    @State private var oauthURL: OAuthLink?
    @State private var oauthResult = ""
    @FocusState private var focus: Field?

    private enum Field { case current, fresh }

    /// Сервисы входа: включённые на сайте и уже привязанные (отвязать можно, даже если вход выключили) — как myOauth сайта.
    static func services(_ app: AppState) -> [(key: String, name: String)] {
        [("yandex", "Яндекс ID"), ("vk", "VK ID")].filter { app.config?.oauth?[$0.0] == true || app.me?.oauth?.contains($0.0) == true }
            .map { (key: $0.0, name: $0.1) }
    }

    /// Подпись раздела: чем можно войти — «Пароль, Apple, Яндекс ID».
    @MainActor static func summary(_ me: Me) -> String {
        let names = ["apple": "Apple", "yandex": "Яндекс ID", "vk": "VK ID"]
        return (["Пароль"] + ["apple", "yandex", "vk"].filter { me.oauth?.contains($0) == true }.compactMap { names[$0] }).joined(separator: ", ")
    }

    private func linked(_ key: String) -> Bool { app.me?.oauth?.contains(key) == true }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SettingsGroup(title: "Apple ID") {
                row(key: "apple", name: "Войти с Apple", last: true) {
                    Image(systemName: "apple.logo").font(.system(size: 17, weight: .medium)).foregroundStyle(Color.dyn(0xFFFFFF, 0x000000))
                        .frame(width: 32, height: 32).background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.dyn(0x000000, 0xFFFFFF)))
                }
            }
            let list = Self.services(app)
            if !list.isEmpty {
                SettingsGroup(title: "Быстрый вход") {
                    ForEach(Array(list.enumerated()), id: \.element.key) { i, s in
                        row(key: s.key, name: s.name, last: i == list.count - 1) { mark(s.key) }
                    }
                }
            }
            passwordForm
        }
        .sheet(item: $oauthURL, onDismiss: oauthDone) { link in
            NavigationStack {
                WebScreen(path: link.url.absoluteString, title: "Привязка") { path in
                    guard path.hasPrefix("/profile/settings") || path.hasPrefix("/login") else { return false }
                    oauthResult = path
                    return true
                }
            }
        }
    }

    // Строка сервиса: значок, название, «Привязан · телефон подтверждён» и кнопка справа.
    private func row<Icon: View>(key: String, name: String, last: Bool, @ViewBuilder icon: () -> Icon) -> some View {
        let on = linked(key)
        return HStack(spacing: 12) {
            icon()
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.on(15.5, .medium)).foregroundStyle(T.text)
                Text(on ? (app.me?.phoneVia == key ? "Привязан · телефон подтверждён" : "Привязан") : "Не привязан")
                    .font(.on(12.5)).foregroundStyle(on ? T.good : T.muted)
            }
            Spacer(minLength: 8)
            Button {
                Task { if on { await unlink(key) } else { await link(key) } }
            } label: {
                Group { if busy == key { ProgressView() } else { Text(on ? "Отвязать" : "Привязать") } }
                    .font(.on(14, .semibold)).foregroundStyle(on ? T.text : T.accent)
                    .padding(.horizontal, 14).frame(minWidth: 96, minHeight: 36)
                    .background(Capsule().fill(on ? Color.clear : T.accentSoft))
                    .overlay(Capsule().strokeBorder(on ? T.line : .clear, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(busy != nil)
            .accessibilityLabel(on ? "Отвязать \(name)" : "Привязать \(name)")
        }
        .padding(.horizontal, 14).frame(minHeight: 62)
        .overlay(alignment: .bottom) { if !last { T.line.opacity(0.6).frame(height: 1).padding(.leading, 58) } }
    }

    // Знак сервиса — как на экране входа.
    @ViewBuilder private func mark(_ key: String) -> some View {
        if key == "vk" {
            Text("VK").font(.system(size: 12, weight: .black)).foregroundStyle(.white)
                .frame(width: 32, height: 32).background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(hex: 0x0077FF)))
        } else {
            Text("Я").font(.system(size: 17, weight: .heavy)).foregroundStyle(.white)
                .frame(width: 32, height: 32).background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(hex: 0xFC3F1D)))
        }
    }

    // Смена пароля: текущий и новый; «Связка ключей» предложит сохранить новый.
    private var passwordForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("СМЕНИТЬ ПАРОЛЬ").font(.on(12, .semibold)).kerning(0.5).foregroundStyle(T.muted).padding(.horizontal, 4)
            VStack(alignment: .leading, spacing: 12) {
                SecureField("Текущий пароль", text: $current)
                    .textContentType(.password).focused($focus, equals: .current).submitLabel(.next)
                    .onSubmit { focus = .fresh }
                    .modifier(InputBox())
                    // Логин рядом с паролем — чтобы «Связка ключей» знала, для какого аккаунта пароль.
                    .background(TextField("", text: .constant(app.me?.email ?? "")).textContentType(.username)
                        .opacity(0).allowsHitTesting(false).accessibilityHidden(true))
                SecureField("Новый пароль", text: $fresh)
                    .textContentType(.newPassword).focused($focus, equals: .fresh).submitLabel(.done)
                    .onSubmit { Task { await change() } }
                    .modifier(InputBox())
                Text("Минимум 8 символов. На других устройствах потребуется войти заново.").font(.on(12.5)).foregroundStyle(T.muted)
                Button { Task { await change() } } label: { if saving { ProgressView().tint(.white) } else { Text("Сменить пароль") } }
                    .buttonStyle(TButton(kind: .accent, height: 50))
                    .disabled(saving || current.isEmpty || fresh.count < 8)
            }
            .panel(radius: 20, padding: 14)
        }
    }

    private func change() async {
        guard !current.isEmpty, fresh.count >= 8, !saving else { return }
        saving = true
        defer { saving = false }
        do {
            let r: JSONValue = try await API.shared.post("/api/me/password", ["current": current, "password": fresh])
            current = ""; fresh = ""; focus = nil
            Haptics.play("success")
            if case .number(let n) = r["signedOut"] ?? .null, n > 0 {
                app.show("Пароль изменён. Вышли на других устройствах: \(Int(n))")
            } else { app.show("Пароль изменён") }
        } catch { app.fail(error, "Не получилось сменить пароль") }
    }

    private func link(_ key: String) async {
        busy = key
        defer { busy = nil }
        if key == "apple" {
            do {
                let body = try await AppleSignIn.shared.link()
                _ = try await API.shared.post("/api/auth/apple", body, as: JSONValue.self)
                await app.refreshMe()
                Haptics.play("success")
                app.show("Готово — Apple ID привязан")
            } catch {
                if (error as? ASAuthorizationError)?.code != .canceled { app.fail(error, "Apple не подтвердил вход — попробуйте ещё раз") }
            }
            return
        }
        struct Start: Encodable { let link = true; let next = "/profile/settings#sp"; let src = "ios" }
        do {
            let r: JSONValue = try await API.shared.post("/api/auth/oauth/\(key)/start", Start())
            guard let s = r["url"]?.string, let u = URL(string: s) else { return }
            await CookieSync.shared.share("tg_oauth")
            oauthResult = ""
            oauthURL = OAuthLink(url: u)
        } catch { app.fail(error) }
    }

    private func unlink(_ key: String) async {
        busy = key
        defer { busy = nil }
        do {
            _ = try await API.shared.post("/api/auth/oauth/\(key)/unlink")
            await app.refreshMe()
            app.show("Отвязано")
        } catch { app.fail(error) }
    }

    /// Окно сервиса закрылось: сайт вернул ?oauth=linked, ?oauth=taken или /login?oauth_error=…
    private func oauthDone() {
        let r = oauthResult
        oauthResult = ""
        Task { await app.refreshMe() }
        guard !r.isEmpty else { return }
        let q = URLComponents(string: r)?.queryItems ?? []
        if let e = q.first(where: { $0.name == "oauth_error" })?.value { app.show(e, bad: true) }
        else if q.first(where: { $0.name == "oauth" })?.value == "linked" { Haptics.play("success"); app.show("Готово — сервис привязан") }
        else { app.show("Этот аккаунт сервиса уже привязан к другому пользователю", bad: true) }
    }
}

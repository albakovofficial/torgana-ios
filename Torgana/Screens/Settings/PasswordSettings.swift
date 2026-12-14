import SwiftUI
import AuthenticationServices

// «Пароль и вход» (#sp сайта): Apple ID — системным окном Apple, смена пароля. Отвязать можно всегда: пароль у профиля
// есть всегда. 1.2: вход через Яндекс ID и VK ID убран (решение владельца 13 декабря).
struct PasswordSettings: View {
    @EnvironmentObject private var app: AppState
    @State private var current = ""
    @State private var fresh = ""
    @State private var saving = false
    @State private var busy: String?
    @FocusState private var focus: Field?

    private enum Field { case current, fresh }

    /// Подпись раздела: чем можно войти — «Пароль, Apple».
    @MainActor static func summary(_ me: Me) -> String { me.oauth?.contains("apple") == true ? "Пароль, Apple" : "Пароль" }

    private func linked(_ key: String) -> Bool { app.me?.oauth?.contains(key) == true }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SettingsGroup(title: "Apple ID") {
                row(key: "apple", name: "Войти с Apple", last: true) {
                    Image(systemName: "apple.logo").font(.system(size: 17, weight: .medium)).foregroundStyle(Color.dyn(0xFFFFFF, 0x000000))
                        .frame(width: 32, height: 32).background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.dyn(0x000000, 0xFFFFFF)))
                }
            }
            passwordForm
        }
    }

    // Строка Apple ID: значок, название, «Привязан» и кнопка справа.
    private func row<Icon: View>(key: String, name: String, last: Bool, @ViewBuilder icon: () -> Icon) -> some View {
        let on = linked(key)
        return HStack(spacing: 12) {
            icon()
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.on(15.5, .medium)).foregroundStyle(T.text)
                Text(on ? "Привязан" : "Не привязан")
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
                Text(PasswordRule.hint + ". На других устройствах потребуется войти заново.").font(.on(12.5)).foregroundStyle(T.muted)
                Button { Task { await change() } } label: { if saving { ProgressView().tint(.white) } else { Text("Сменить пароль") } }
                    .buttonStyle(TButton(kind: .accent, height: 50))
                    .disabled(saving || current.isEmpty || PasswordRule.problem(fresh) != nil)
            }
            .panel(radius: 20, padding: 14)
        }
    }

    private func change() async {
        guard !current.isEmpty, PasswordRule.problem(fresh) == nil, !saving else { return }
        saving = true
        defer { saving = false }
        do {
            let r: JSONValue = try await API.shared.post("/api/me/password", ["current": current, "password": fresh])
            current = ""; fresh = ""; focus = nil
            Haptic.success()
            if case .number(let n) = r["signedOut"] ?? .null, n > 0 {
                app.show("Пароль изменён. Вышли на других устройствах: \(Int(n))")
            } else { app.show("Пароль изменён") }
        } catch { app.fail(error, "Не получилось сменить пароль") }
    }

    private func link(_ key: String) async {
        busy = key
        defer { busy = nil }
        do {
            let body = try await AppleSignIn.shared.link()
            _ = try await API.shared.post("/api/auth/apple", body, as: JSONValue.self)
            await app.refreshMe()
            Haptic.success()
            app.show("Готово — Apple ID привязан")
        } catch {
            if (error as? ASAuthorizationError)?.code != .canceled { app.fail(error, "Apple не подтвердил вход — попробуйте ещё раз") }
        }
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
}

import SwiftUI
import AuthenticationServices

// «Пароль и вход» (#sp сайта): Apple ID — системным окном Apple, смена пароля — карточкой с фигурой (FigureSteps.passwordCard). Отвязать можно всегда: пароль у профиля
// есть всегда. 1.2: вход через Яндекс ID и VK ID убран (решение владельца 13 декабря).
struct PasswordSettings: View {
    @EnvironmentObject private var app: AppState
    @State private var busy: String?
    @State private var change: PasswordChange?

    private struct PasswordChange: Identifiable { let id = UUID() }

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
            SettingsGroup(title: "Пароль") {
                SettingsRow(icon: "lock.fill", color: Tint.sky, title: "Сменить пароль", sub: "На других устройствах потребуется войти заново", last: true) { figureOpen { change = PasswordChange() } }
            }
        }
        .figureSheet(item: $change) { _, close in FigureSteps.passwordCard(close: close) }
        #if DEBUG
        .task { if UserDefaults.standard.string(forKey: "sheet") == "pass" { try? await Task.sleep(for: .seconds(1)); figureOpen { change = PasswordChange() } } }   // снимки CI: «#sheet-pass»
        #endif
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

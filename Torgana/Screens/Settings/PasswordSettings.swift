import SwiftUI

// «Пароль и вход» (#sp сайта): смена пароля — карточкой с фигурой (FigureSteps.passwordCard). Вход через Яндекс ID и VK ID
// убран 13 декабря, через Apple — 29 декабря (решения владельца). Кто входил через Apple, своего пароля мог не задавать:
// ему — «Задайте пароль», код придёт на почту. Задал — сайт забывает привязку Apple.
struct PasswordSettings: View {
    @EnvironmentObject private var app: AppState
    @State private var change: PasswordChange?

    private struct PasswordChange: Identifiable { let id = UUID() }

    /// Входил через Apple и свой пароль ещё не задал.
    @MainActor private static func noPassword(_ me: Me?) -> Bool { me?.oauth?.contains("apple") == true }

    /// Подпись раздела в настройках.
    @MainActor static func summary(_ me: Me) -> String { noPassword(me) ? "Задайте пароль" : "Пароль" }

    var body: some View {
        SettingsGroup(title: "Пароль") {
            if Self.noPassword(app.me) {
                SettingsRow(icon: "key.fill", color: Tint.sky, title: "Задать пароль", sub: "Входа через Apple больше нет. Код придёт на \(app.me?.email ?? "вашу почту")", last: true) { Nav.shared.push(.forgot) }
            } else {
                SettingsRow(icon: "lock.fill", color: Tint.sky, title: "Сменить пароль", sub: "Другие устройства выйдут из аккаунта", last: true) { figureOpen { change = PasswordChange() } }
            }
        }
        .figureSheet(item: $change) { _, close in FigureSteps.passwordCard(close: close) }
        #if DEBUG
        .task { if UserDefaults.standard.string(forKey: "sheet") == "pass" { try? await Task.sleep(for: .seconds(1)); figureOpen { change = PasswordChange() } } }   // снимки CI: «#sheet-pass»
        #endif
    }
}

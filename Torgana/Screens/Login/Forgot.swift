import SwiftUI

// «Забыли пароль?» и новый пароль — та же карточка с фигурой, что у входа (26.12; на сайте — forgot.js): почта → код из
// письма → новый пароль. Готово — замок защёлкивается, «Пароль изменён» и «Открываем Торгану» (человек уже вошёл).

/// Каркас: «‹» и карточка, снизу место под меню.
private struct FigurePage: View {
    @StateObject var card: FigureModel

    var body: some View {
        FigureScroll(card: card) { TabBarSpace() }
            .safeAreaInset(edge: .top) { PageHeader(back: card.step.prev == nil ? nil : { _ = card.back() }).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.bottom, 6) }
            .sitePage()
    }
}

struct ForgotView: View {
    var body: some View { FigurePage(card: FigureSteps.forgotCard()) }
}

/// Запасная ссылка из письма (torgana.ru/reset?token=…): действует час и один раз — сразу новый пароль.
struct ResetView: View {
    let token: String
    @EnvironmentObject private var nav: Nav
    @State private var valid: Bool?

    var body: some View {
        Group {
            switch valid {
            case .some(true): FigurePage(card: FigureSteps.resetCard(token: token))
            case .some(false):
                NoticePage(fig: .key, look: .no, title: "Ссылка устарела", text: "Она действует час и только один раз. Запросите новый код — это займёт минуту.") {
                    Button("Получить новый код") { nav.push(.forgot) }.buttonStyle(TButton(kind: .accent, height: 52))
                }
            case .none: NoticePage(fig: .key, title: "Новый пароль", text: "Проверяем ссылку…") { LoadingView() }
            }
        }
        .task {
            guard valid == nil else { return }
            let r: JSONValue? = try? await API.shared.get("/api/auth/reset", query: ["token": token])
            if case .bool(let ok) = r?["valid"] ?? .null { valid = ok } else { valid = false }
        }
    }
}

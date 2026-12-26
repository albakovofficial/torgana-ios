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
            if valid == true { FigurePage(card: FigureSteps.resetCard(token: token)) } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        PageHeader()
                        AuthCard {
                            if valid == nil {
                                AuthHead(title: "Новый пароль", sub: "Проверяем ссылку…")
                                LoadingView()
                            } else {
                                AuthHead(title: "Ссылка устарела", sub: "Она действует 1 час и срабатывает один раз. Запросите новый код — это займёт минуту.")
                                Button("Получить новый код") { nav.push(.forgot) }.buttonStyle(TButton(kind: .accent))
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .sitePage()
            }
        }
        .task {
            guard valid == nil else { return }
            let r: JSONValue? = try? await API.shared.get("/api/auth/reset", query: ["token": token])
            if case .bool(let ok) = r?["valid"] ?? .null { valid = ok } else { valid = false }
        }
    }
}

import SwiftUI

// Ссылки из писем (auth.js сайта: viewMailLink) — родными экранами; «Забыли пароль?» и новый пароль — Forgot.swift.
// Ссылки из писем (torgana.ru/reset, /verify, /unsubscribe) открывают приложение (Universal Links) сразу здесь.

/// Что вышло: карточка с фигурой, как у входа, — зелёная с галочкой, красная с крестиком или синяя (ждём или спрашиваем).
struct FigureNotice<Content: View>: View {
    enum Look: Equatable { case plain, ok, no }
    let fig: Fig
    var look = Look.plain
    let title: String
    let text: String
    @ViewBuilder var content: () -> Content
    @State private var line: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                Ellipse().fill((look == .ok ? FigFX.green : look == .no ? FigFX.crimson : Color(hex: 0x2A47C9)).opacity(0.5)).frame(width: 62, height: 15).blur(radius: 8).padding(.top, 94)
                FigureView(fig: fig, tint: look == .ok ? .green : look == .no ? .red : .blue, glyph: look == .plain,
                           check: look == .ok ? line : 0, cross: look == .no ? line : 0, mark: look != .plain)
            }
            .frame(height: 112, alignment: .top).accessibilityHidden(true)
            Text(title).font(.on(25, .heavy)).kerning(-0.75).foregroundStyle(T.text).multilineTextAlignment(.center).padding(.top, 14).accessibilityAddTraits(.isHeader)
            Text(text).font(.on(14.5, .medium)).foregroundStyle(T.muted).lineSpacing(3).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            VStack(spacing: 12) { content() }.padding(.top, 24)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 22).padding(.top, 34).padding(.bottom, 26)
        .background(RoundedRectangle(cornerRadius: 38, style: .continuous).fill(FigFX.plate).overlay(RoundedRectangle(cornerRadius: 38, style: .continuous).strokeBorder(T.edge, lineWidth: 1)))
        .animation(.easeInOut(duration: 0.24), value: look)
        .task(id: look) {
            line = 0
            guard look != .plain else { return }
            try? await Task.sleep(for: .milliseconds(420))
            withAnimation(.timingCurve(0.3, 0.7, 0.3, 1, duration: 0.3)) { line = 1 }
        }
    }
}

/// Такая карточка отдельным экраном: «‹» сверху, снизу место под меню.
struct NoticePage<Content: View>: View {
    let fig: Fig
    var look = FigureNotice<Content>.Look.plain
    let title: String
    let text: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeader()
                FigureNotice(fig: fig, look: look, title: title, text: text, content: content)
            }
            .padding(.horizontal, 18)
            TabBarSpace()
        }
        .scrollClipDisabled()
        .sitePage()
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
                NoticePage(fig: .mail, look: .no, title: "Не получилось", text: e.message) { home }
            case .some(.success(let text)):
                NoticePage(fig: .mail, look: .ok, title: link.kind == .verify ? "Почта подтверждена" : "Готово", text: text) { home }
            case .none where link.kind == .verify:
                NoticePage(fig: .mail, title: "Подтверждение почты", text: "Подтверждаем почту…") { LoadingView() }
            case .none:
                NoticePage(fig: .mail, title: isFollow ? "Отписаться от продавца?" : "Отписаться?",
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
                state = .success("Сообщим о новых сообщениях и поможем вернуть доступ к аккаунту.")
            } else {
                _ = try await API.shared.post("/api/unsubscribe", ["t": link.params["t"] ?? "", "k": link.params["k"] ?? ""], as: JSONValue.self)
                state = .success("Письма \(what) больше не придут.")
            }
        } catch {
            state = .failure((error as? APIError) ?? APIError(status: 0, message: error.userMessage()))
        }
    }
}

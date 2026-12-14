import SwiftUI

// Ссылки из писем (auth.js сайта: viewMailLink) — родными экранами; «Забыли пароль?» и новый пароль — Forgot.swift.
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

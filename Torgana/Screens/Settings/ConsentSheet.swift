import SwiftUI

/// «Мы обновили согласие» — для тех, кто регистрировался раньше: в прежнем тексте Apple прямо не названа (как reconsent.js сайта).
/// «Позже» или закрыли — напомним через три дня. Пока не принято, сервер не отправляет этому человеку уведомления через Apple.
struct ConsentSheet: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var doc: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Мы обновили согласие").font(.on(24, .heavy)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
            Text("Дописали про это приложение: уведомления и карта в нём работают через компанию Apple (США).")
                .font(.on(15.5)).foregroundStyle(T.text2).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            CheckSteps(list: [("Что получает Apple", "Адрес устройства, номер чата или объявления, участок карты и запрос адреса"),
                              ("Чего не получает", "Имени, фото и текста сообщений")], dot: Seal.doc.dot)
            Text("Полный текст: [согласие на обработку данных](torgana-doc://consent) и [политика](torgana-doc://privacy). Можно отложить: всё будет работать как раньше, только уведомления не придут.")
                .font(.on(14)).foregroundStyle(T.muted).tint(T.accent).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4)
                .environment(\.openURL, OpenURLAction { url in doc = url.host; return .handled })
            VStack(spacing: 8) {
                Button { Task { await accept() } } label: { if busy { ProgressView().tint(.white) } else { Text("Принимаю") } }
                    .buttonStyle(TButton(kind: .dark)).disabled(busy).accessibilityIdentifier("consent-accept")
                Button("Позже") { dismiss() }.buttonStyle(TButton(kind: .soft))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(FitSheet())
        .sheet(item: Binding(get: { doc.map(DocLink.init) }, set: { doc = $0?.slug })) { d in
            DocView(slug: d.slug, close: { doc = nil }).presentationDragIndicator(.visible)
        }
    }

    private struct Answer: Decodable { let user: Me }
    private func accept() async {
        busy = true
        defer { busy = false }
        do {
            let r: Answer = try await API.shared.post("/api/me/consent", ["consent": true])
            app.me = r.user
            app.show("Спасибо, приняли")
            dismiss()
            await PushManager.shared.askOnce()   // запрос уведомлений ждал согласия
        } catch { app.fail(error) }
    }
}

/// Когда показывать: один раз после входа, потом не чаще раза в три дня — у каждого аккаунта свой счёт.
enum ConsentAsk {
    static let wait: TimeInterval = 3 * 86400
    private static func key(_ id: Int) -> String { "consent.later.\(id)" }

    static func due(ask: Bool?, later: Date?, now: Date = Date()) -> Bool {
        ask == true && (later.map { now.timeIntervalSince($0) >= wait } ?? true)
    }

    @MainActor static func later() {
        guard let me = AppState.shared.me, me.askConsent == true else { return }
        UserDefaults.standard.set(Date(), forKey: key(me.id))
    }

    @MainActor static func run() async {
        #if DEBUG   // снимки CI — без окон поверх, кроме «/#sheet-consent»
        if UserDefaults.standard.string(forKey: "sheet") == "consent" { try? await Task.sleep(for: .seconds(1)); AppState.shared.consentAsk = true; return }
        if UserDefaults.standard.string(forKey: "route") != nil { return }
        #endif
        guard let me = AppState.shared.me, me.off == nil, due(ask: me.askConsent, later: UserDefaults.standard.object(forKey: key(me.id)) as? Date) else { return }
        try? await Task.sleep(for: .seconds(2.5))   // заставка и окно входа — сначала
        guard AppState.shared.me?.id == me.id, AppState.shared.me?.askConsent == true, AppState.shared.loginFull == nil else { return }
        AppState.shared.consentAsk = true
    }
}

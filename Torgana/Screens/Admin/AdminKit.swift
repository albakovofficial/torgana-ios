import SwiftUI

// Общее для модерации: окно с причиной (reasonModal сайта), запрос модератора, тексты журнала.

/// Окно «с причиной»: заголовок, пояснение, готовые причины плашками, поле, кнопка. Тело запроса — как у сайта:
/// { ...extra, reason: текст }.
struct ReasonAsk: Identifiable {
    let id = UUID()
    var title: String
    var hint: String
    var url: String
    var ok: String
    var reasons: [String] = []
    var minText = 5
    var placeholder = "Объяснение для автора"
    var danger = true
    var extra: [String: JSONValue] = [:]
    var done = "Готово"
    /// Текст, с которым окно открывается, и готовые официальные тексты (lib/reason-texts.js).
    var value = ""
    var texts: [Ready] = []
    /// Взять официальные тексты «На исправление» с сервера.
    var official = false

    struct Ready { let label: String; let text: String; var extra: [String: JSONValue] = [:] }
}

struct ReasonSheet: View {
    let ask: ReasonAsk
    var after: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var app: AppState
    @State private var text = ""
    @State private var picked = ""
    @State private var busy = false
    @State private var texts: [ReasonAsk.Ready] = []
    @State private var more: [String: JSONValue] = [:]   // поля готового текста (вид документа)
    /// Как на сервере (REASON_MAX).
    private static let limit = 2000
    @FocusState private var focused: Bool

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(ask.title).font(.on(22, .heavy)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                Text(ask.hint).font(.on(14.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
                if !texts.isEmpty {
                    Text("Официальный текст").font(.on(13, .semibold)).foregroundStyle(T.muted).padding(.top, 14)
                    row(texts.map { t in (t.label, { text = t.text; more = t.extra }) })
                }
                if !ask.reasons.isEmpty { row(ask.reasons.map { r in (r, { text = r; more = [:] }) }).padding(.top, texts.isEmpty ? 6 : 0) }
                TextField(ask.placeholder, text: $text, axis: .vertical)
                    .lineLimit(4...12).focused($focused)
                    .modifier(InputBox(multiline: true)).padding(.top, 14)
                    .onChange(of: text) { _, v in if v.count > Self.limit { text = String(v.prefix(Self.limit)) } }
                if text.count > 200 {
                    Text("\(text.count) из \(Self.limit)").font(.on(13, .semibold)).foregroundStyle(text.count >= Self.limit ? T.danger : T.muted).monospacedDigit()
                        .frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 6)
                }
                Button { Task { await send() } } label: {
                    if busy { ProgressView().tint(.white) } else { Text(ask.ok) }
                }
                .buttonStyle(TButton(kind: ask.danger ? .red : .dark)).disabled(busy).padding(.top, 18)
                Button("Отмена") { dismiss() }.buttonStyle(TButton(kind: .soft)).padding(.top, 8)
            }
            .padding(20)
        }
        .background(T.bg.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        .task {
            texts = ask.texts
            if text.isEmpty { text = ask.value }
            if ask.official, let t = try? await AdminReasonTexts.load() { texts = t.fix.map { .init(label: $0.label, text: $0.text) } }
        }
    }

    /// Готовые варианты — одной строкой, листаются вбок: поле с текстом видно сразу.
    private func row(_ items: [(String, () -> Void)]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(items.indices, id: \.self) { i in
                    let on = picked == items[i].0
                    Button { picked = items[i].0; items[i].1(); Haptic.select() } label: {
                        Text(items[i].0).font(.on(14, .semibold)).foregroundStyle(on ? .white : T.text)
                            .padding(.horizontal, 14).frame(height: 40)
                            .background(Capsule().fill(on ? T.accentFill : T.card))
                            .overlay(Capsule().strokeBorder(on ? .clear : T.line, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 8).padding(.horizontal, 20)
        }
        .padding(.horizontal, -20)
    }

    private func send() async {
        guard trimmed.count >= ask.minText else { app.show("Напишите объяснение — его увидит автор", bad: true); return }
        busy = true; defer { busy = false }
        var body = ask.extra
        body.merge(more) { $1 }
        body["reason"] = .string(trimmed)
        do {
            _ = try await API.shared.post(ask.url, body, as: JSONValue.self)
            Haptic.success(); app.show(ask.done); dismiss()
            await after()
        } catch { if !error.isCancellation { app.show(error.userMessage(), bad: true) } }
    }
}

/// Запрос модератора без окна: показать итог или ошибку, после успеха — перерисовать.
@MainActor
enum AdminAct {
    static func post(_ url: String, _ body: [String: JSONValue] = [:], ok: String, after: () async -> Void) async {
        do {
            _ = try await API.shared.post(url, body, as: JSONValue.self)
            Haptic.success(); AppState.shared.show(ok)
            await after()
        } catch { if !error.isCancellation { AppState.shared.show(error.userMessage(), bad: true) } }
    }
}

/// Кнопки задачи или объявления: по две в ряд (одна — во всю ширину), ссылки — отдельной строкой по центру.
/// Окно с причиной открывает экран (ask), запрос сразу — здесь, после успеха — reload.
struct AdminActionsView: View {
    let list: [InboxAction]
    @Binding var ask: ReasonAsk?
    var reload: @MainActor () async -> Void
    @EnvironmentObject private var nav: Nav
    @State private var busy: UUID?

    var body: some View {
        let buttons = list.filter { $0.kind != .link }
        let links = list.filter { $0.kind == .link }
        let rows = stride(from: 0, to: buttons.count, by: 2).map { Array(buttons[$0..<min($0 + 2, buttons.count)]) }
        VStack(spacing: 8) {
            ForEach(rows.indices, id: \.self) { r in
                HStack(spacing: 8) { ForEach(rows[r]) { a in button(a) } }
            }
            ForEach(links) { a in button(a) }
        }
    }

    @ViewBuilder private func button(_ a: InboxAction) -> some View {
        if a.kind == .link {
            Button { if let p = a.path { nav.open(path: p) } } label: {
                Text(a.title).font(.on(14, .bold)).foregroundStyle(T.accent).frame(maxWidth: .infinity).frame(height: 30)
            }
            .buttonStyle(.plain)
        } else {
            let kind: TButton.Kind = switch a.kind { case .accent: .accent; case .warn: .warn; case .danger: .red; case .dangerLine: .danger; default: .soft }
            Button { run(a) } label: { if busy == a.id { ProgressView() } else { Text(a.title).lineLimit(1).minimumScaleFactor(0.7) } }
                .buttonStyle(TButton(kind: kind, height: 42)).disabled(busy != nil)
        }
    }

    private func run(_ a: InboxAction) {
        if let r = a.ask { ask = r; return }
        if let p = a.path { nav.open(path: p); return }
        guard let url = a.post else { return }
        busy = a.id
        Task { await AdminAct.post(url, a.body, ok: a.ok) { await reload() }; busy = nil }
    }
}

/// Подтверждение без причины (confirmModal сайта): заголовок, пояснение, кнопка и что сделать.
@MainActor
struct AdminConfirm: Identifiable {
    let id = UUID()
    let title: String
    let text: String
    let button: String
    var destructive = false
    let run: @MainActor () async -> Void

    static func removePhoto(_ uid: Int, after: @escaping @MainActor () async -> Void) -> AdminConfirm {
        AdminConfirm(title: "Убрать фото профиля?", text: "Фото удалится, вместо него будет буква имени. Пользователь сможет загрузить другое.", button: "Убрать", destructive: true) {
            await AdminAct.post("/api/admin/users/\(uid)/avatar/remove", ok: "Фото убрано", after: after)
        }
    }
    static func unblock(_ uid: Int, after: @escaping @MainActor () async -> Void) -> AdminConfirm {
        AdminConfirm(title: "Разблокировать?", text: "Объявления снова будут видны, войти можно будет как обычно. Пользователь получит письмо.", button: "Разблокировать") {
            await AdminAct.post("/api/admin/users/\(uid)/block", ["blocked": .bool(false)], ok: "Разблокирован", after: after)
        }
    }
}

extension View {
    func adminConfirm(_ item: Binding<AdminConfirm?>) -> some View {
        alert(item.wrappedValue?.title ?? "", isPresented: Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } }), presenting: item.wrappedValue) { c in
            Button(c.button, role: c.destructive ? .destructive : nil) { Task { await c.run() } }
            Button("Отмена", role: .cancel) {}
        } message: { c in Text(c.text) }
    }
}

/// Готовые окна модерации — те же тексты и причины, что у сайта (admin.js).
enum AdminAsk {
    static let fixReasons = ["Нужны свои фото товара, не из интернета", "Нужны качественные фото: чёткие и светлые", "Укажите цену", "Контакты или QR-код на фото", "Контакты или ссылки в тексте", "Фото не соответствует описанию", "Неверный раздел",
                             "Неполное описание", "Неверная цена", "Повторное объявление", "Запрещённый товар или услуга"]
    static let declineReasons = ["Запрещённый товар или услуга", "Мошенничество", "Чужие фото или подделка", "Повторное объявление", "Не товар и не услуга"]
    static let blockReasons = ["Мошенничество", "Продажа запрещённого", "Спам и повторные объявления", "Чужие фото и подделки", "Оскорбления"]

    static func fix(_ id: Int) -> ReasonAsk {
        ReasonAsk(title: "Отправить на исправление", hint: "Объявление скроется с показа. Автор получит уведомление с причиной и кнопку «Исправить», после правки оно снова придёт на проверку.",
                  url: "/api/admin/listings/\(id)/reject", ok: "Отправить", reasons: fixReasons, minText: 3, placeholder: "Что исправить — увидит автор", danger: false, official: true)
    }
    static func decline(_ id: Int) -> ReasonAsk {
        ReasonAsk(title: "Отклонить объявление", hint: "Объявление снимется насовсем: автор не сможет его исправить или снова опубликовать — только удалить. Причину он увидит в уведомлении.",
                  url: "/api/admin/listings/\(id)/reject", ok: "Отклонить", reasons: declineReasons, minText: 3, placeholder: "Причина — увидит автор", extra: ["final": .bool(true)])
    }
    /// 1.106.0: пачка от одного автора — все его объявления на проверке одним решением.
    static func batchFix(_ uid: Int, _ n: Int) -> ReasonAsk {
        ReasonAsk(title: "На исправление — все \(n)", hint: "Все объявления автора на проверке скроются с показа. Он получит уведомление с причиной и сможет исправить каждое.",
                  url: "/api/admin/users/\(uid)/pending", ok: "Отправить все", reasons: fixReasons, minText: 3, placeholder: "Что исправить — увидит автор", danger: false, extra: ["final": .bool(false)], official: true)
    }
    static func batchDecline(_ uid: Int, _ n: Int) -> ReasonAsk {
        ReasonAsk(title: "Отклонить все \(n)", hint: "Все объявления автора на проверке снимутся насовсем: исправить или снова опубликовать их будет нельзя.",
                  url: "/api/admin/users/\(uid)/pending", ok: "Отклонить все", reasons: declineReasons, minText: 3, placeholder: "Причина — увидит автор", extra: ["final": .bool(true)])
    }
    static func dismissReports(_ id: Int) -> ReasonAsk {
        ReasonAsk(title: "Закрыть жалобы", hint: "Объявление останется опубликованным. Комментарий видят только модераторы.", url: "/api/admin/listings/\(id)/reports/dismiss",
                  ok: "Закрыть жалобы", minText: 0, placeholder: "Например: проверили — нарушений нет", danger: false)
    }
    static func appealDeny(_ id: Int) -> ReasonAsk {
        ReasonAsk(title: "Отказать по апелляции", hint: "Ответ увидит автор.", url: "/api/admin/listings/\(id)/appeal-deny", ok: "Отказать")
    }
    static func block(_ uid: Int) -> ReasonAsk {
        ReasonAsk(title: "Заблокировать пользователя", hint: "Объявления скроются из поиска, войти он не сможет. Причину увидит пользователь и получит письмом.",
                  url: "/api/admin/users/\(uid)/block", ok: "Заблокировать", reasons: blockReasons, placeholder: "Причина для пользователя", extra: ["blocked": .bool(true)], done: "Заблокирован")
    }
}

/// Журнал действий — тексты и цвет точки, как LOG_TEXT / LOG_TONE сайта.
enum AdminLogText {
    static func text(_ e: AdminLogItem) -> String {
        if e.action == "rejected" {
            if case .string(let from)? = e.data?["from"], from != "active" { return from == "declined" ? "Вернул из отклонённых на исправление" : from == "pending" ? "Отправил на исправление" : "Снял с публикации на исправление" }
            return "Снял с публикации на исправление"
        }
        return texts[e.action] ?? e.action
    }
    static func tone(_ action: String) -> Color? {
        let ok: Set = ["promo-erid", "user-restored", "biz-verified", "tm-verified", "approved", "restored", "appeal-approved", "user-unblocked"]
        let bad: Set = ["promo-stopped", "plan-stopped", "boost-stopped", "user-deactivated", "user-erased", "shop-cleared", "biz-rejected", "tm-rejected",
                        "rejected", "appeal-denied", "user-blocked"]
        return ok.contains(action) ? T.good : bad.contains(action) ? T.danger : nil
    }
    private static let texts: [String: String] = [
        "approved": "Опубликовал объявление", "restored": "Восстановил объявление", "appeal-approved": "Одобрил апелляцию", "appeal-denied": "Отказал по апелляции",
        "photos-edited": "Поправил фото объявления", "reports-dismissed": "Закрыл жалобы на объявление", "plan-gift": "Подарил тариф", "push-text": "Изменил текст уведомления",
        "promo-gift": "Подарил рекламу над поиском", "boost-gift": "Подарил продвижение в ленте", "avatar-removed": "Убрал фото профиля",
        "user-blocked": "Заблокировал пользователя", "user-unblocked": "Разблокировал пользователя", "biz-verified": "Подтвердил бизнес",
        "biz-rejected": "Отказал в подтверждении бизнеса", "support-reply": "Ответил в поддержке", "support-close": "Закрыл обращение", "support-reopen": "Снова открыл обращение", "support-msg-remove": "Удалил сообщение в поддержке", "support-msg-restore": "Вернул сообщение в поддержке", "billing-settings": "Изменил настройки оплаты",
        "billing-prices": "Изменил цены", "payment-refund": "Оформил возврат", "promo-erid": "Указал erid и запустил рекламу", "promo-stopped": "Отключил рекламу над поиском",
        "plan-stopped": "Отключил тариф", "boost-stopped": "Отключил продвижение", "user-deactivated": "Удалил аккаунт", "user-restored": "Восстановил аккаунт",
        "user-email": "Запросил изменение почты", "user-email-cancel": "Отменил изменение почты", "user-email-done": "Почта изменена, новый адрес подтверждён",
        "user-erased": "Стёр аккаунт навсегда", "seo-settings": "Изменил настройки поиска и Метрики", "ads-settings": "Изменил настройки рекламы",
        "shop-cleared": "Очистил витрину магазина", "starter-settings": "Изменил бесплатный старт", "issue-confirmed": "Подтвердил жалобу по сделке",
        "issue-dismissed": "Закрыл жалобу по сделке", "deal-counted": "Засчитал подозрительную сделку", "deal-dropped": "Не засчитал подозрительную сделку",
        "tm-verified": "Выдал галочку бренда", "tm-rejected": "Вернул заявку на галочку на исправление", "tm-doc-viewed": "Открыл документ заявки на галочку",
        "sales-ok": "Проверил продажи: всё в порядке", "sales-dropped": "Снял неподтверждённые продажи", "fraud-hide": "Скрыл оценку за накрутку", "fraud-undo": "Вернул оценку", "review-approved": "Опубликовал отзыв", "review-rejected": "Отклонил отзыв",
        "reply-approved": "Опубликовал ответ на отзыв", "reply-rejected": "Отклонил ответ на отзыв", "chat-joined": "Подключился к чату", "chat-closed": "Завершил разговор в чате",
        "chat-spam-approved": "Снял запрет на новые диалоги", "chat-spam-dismissed": "Закрыл дело о рассылке"
    ]
}

/// «40 мин», «3 ч», «2 д» назад — как ago() пульта сайта.
func adminAgo(_ ms: Double) -> String {
    let m = max(1, Int((Date().timeIntervalSince1970 * 1000 - ms) / 60000))
    if m < 60 { return "\(m) мин" }
    if m < 1440 { return "\(m / 60) ч" }
    return "\(m / 1440) д"
}

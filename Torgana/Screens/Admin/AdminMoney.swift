import SwiftUI

// Модерация → «Деньги» (renderPaymentsAdmin, renderAdsAdmin, renderBillingAdmin сайта): вкладки «Платежи», «Реклама»,
// «Настройки оплаты». Здесь — платежи с возвратом и подключение ЮKassa; реклама — AdminAds.swift.
struct AdminMoneyView: View {
    var tab = "payments"
    @EnvironmentObject private var nav: Nav

    private var key: String { String(tab.split(separator: ":").first ?? "payments") }

    var body: some View {
        switch key {
        case "ads": AdminAdsView(user: Int(tab.split(separator: ":").last ?? "") ?? 0)
        case "billing": AdminBillingView()
        default: AdminPaymentsView()
        }
    }
}

/// Вкладки «Деньги».
struct AdminMoneyTabs: View {
    let current: String
    @EnvironmentObject private var nav: Nav
    var body: some View {
        AdminTabRows(items: [("payments", "Платежи", 0), ("ads", "Реклама", 0), ("billing", "Настройки оплаты", 0)], current: current) { nav.replaceTop(.admin(.money($0))) }
    }
}

enum AdminPay {
    static let status = ["succeeded": ("Оплачен", T.good), "pending": ("Ждёт оплаты", T.warn), "canceled": ("Не оплачен", T.muted), "error": ("Ошибка", T.danger)]
    static let cancel = ["expired_on_confirmation": "Время на оплату истекло", "insufficient_funds": "Недостаточно средств", "card_expired": "Истёк срок действия карты",
                         "canceled_by_merchant": "Платёж отменён", "3d_secure_failed": "Банк не подтвердил оплату", "permission_revoked": "Оплата отменена",
                         "payment_method_limit_exceeded": "Превышен лимит платежей", "payment_method_restricted": "Способ оплаты недоступен",
                         "fraud_suspected": "Банк заподозрил мошенничество", "country_forbidden": "Оплата из этой страны недоступна"]
}

struct AdminPaymentsView: View {
    @EnvironmentObject private var nav: Nav
    @State private var filter = ""
    @State private var key = 0
    @State private var refund: JSONValue?

    var body: some View {
        AdminPage(title: "Деньги", icon: "creditcard.fill", tone: .gray, load: {
            try await API.shared.get("/api/admin/payments", query: filter.isEmpty ? [:] : ["f": filter])
        }) { d, ctx in
            AdminMoneyTabs(current: "payments")
            let t = d["totals"]
            AdminTiles(items: [("today", "за сутки"), ("month", "за 30 дней"), ("all", "всего")].map { k, label in
                let x = t?[k]
                return (AdminText.rub(x?["s"].n ?? 0), "\(label) · \(x?["n"].n ?? 0) \(Fmt.plural(x?["n"].n ?? 0, "платёж", "платежа", "платежей"))")
            })
            Text("Выручка — оплаченное за вычетом возвратов, без платежей тестового магазина ЮKassa.").font(.on(12.5)).foregroundStyle(T.muted)
            AdminChips(items: [("", "Все"), ("succeeded", "Оплачены"), ("pending", "Ждут оплаты"), ("canceled", "Не оплачены"), ("refunded", "С возвратом")], value: $filter) { key += 1 }
            if d["items"].arr.isEmpty {
                EmptyState(icon: "creditcard", title: "Платежей нет", text: filter.isEmpty ? "Здесь появятся оплаты тарифов и продвижения." : "В этом разделе пусто.")
            } else {
                ForEach(d["items"].arr.indices, id: \.self) { i in row(d["items"].arr[i], ctx) }
            }
            Color.clear.frame(height: 0).sheet(item: Binding(get: { refund.map { RefundItem(p: $0) } }, set: { refund = $0?.p })) { r in
                AdminRefundSheet(p: r.p) { await ctx.reload() }
            }
        }
        .id(key)
    }

    private struct RefundItem: Identifiable { let p: JSONValue; var id: Int { p["id"].n } }

    private func row(_ p: JSONValue, _ ctx: AdminPageCtx) -> some View {
        let st = AdminPay.status[p["status"].s] ?? AdminPay.status["error"]!
        let sub = [p["kind"].s == "plan" ? "Тариф" : "Продвижение", Fmt.dayTime(p["createdAt"].double), p["method"].s, p["test"].b ? "тестовый" : "",
                   p["error"].s.isEmpty ? "" : (AdminPay.cancel[p["error"].s] ?? p["error"].s)].filter { !$0.isEmpty }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 8) {
            Button { nav.push(.admin(.user(p["user"]?["id"].n ?? 0))) } label: {
                HStack(spacing: 10) {
                    Avatar(name: p["user"]?["name"].s ?? "", url: p["user"]?["avatar"]?.string, size: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(p["user"]?["name"].s ?? "").font(.on(14.5, .bold)).foregroundStyle(T.text)
                        Text(p["user"]?["email"].s ?? "").font(.on(12.5)).foregroundStyle(T.muted)
                    }
                    Spacer()
                    Text(AdminText.rub(p["amount"].n)).font(.on(17, .heavy)).foregroundStyle(T.text)
                }
            }
            .buttonStyle(.plain)
            Text(p["title"].s).font(.on(15, .semibold)).foregroundStyle(T.text)
            Text(sub).font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            ForEach(p["refunds"].arr.indices, id: \.self) { j in
                let r = p["refunds"].arr[j]
                Text("Возврат \(AdminText.rub(r["amount"].n)) · \(Fmt.dayTime(r["at"].double)) · \(r["reason"].s)").font(.on(12.5)).foregroundStyle(T.danger)
            }
            HStack(spacing: 8) {
                Label(st.0, systemImage: "circle.fill").labelStyle(TightLabel()).font(.on(12, .bold)).foregroundStyle(st.1)
                    .padding(.horizontal, 9).frame(height: 24).background(Capsule().fill(st.1.opacity(0.12)))
                Spacer()
                if p["status"].s == "succeeded", p["refunded"].n < p["amount"].n {
                    Button("Вернуть") { refund = p }.buttonStyle(TButton(kind: .line, height: 34, full: false)).font(.on(13, .semibold))
                }
                if p["status"].s == "pending" {
                    Button("Проверить") { Task { await ctx.act("/api/admin/payments/\(p["id"].s)/sync", ok: "Проверили в ЮKassa") } }
                        .buttonStyle(TButton(kind: .soft, height: 34, full: false)).font(.on(13, .semibold))
                }
            }
        }
        .panel(radius: 20, padding: 14)
    }
}

/// Возврат: сумма (не больше оставшегося), причина плашками или своими словами, «Завершить услугу».
struct AdminRefundSheet: View {
    let p: JSONValue
    var done: @MainActor () async -> Void
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var app: AppState
    @State private var amount: String
    @State private var reason = ""
    @State private var stop = true
    @State private var busy = false
    private var left: Int { p["amount"].n - p["refunded"].n }

    init(p: JSONValue, done: @escaping @MainActor () async -> Void) {
        self.p = p; self.done = done
        _amount = State(initialValue: String(p["amount"].n - p["refunded"].n))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Возврат").font(.on(22, .heavy)).foregroundStyle(T.text)
                Text("\(p["title"].s) · \(p["user"]?["name"].s ?? "") · оплачено \(AdminText.rub(p["amount"].n))\(p["refunded"].n > 0 ? ", уже возвращено \(AdminText.rub(p["refunded"].n))" : "")")
                    .font(.on(14)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                AdminField(label: "Сумма, ₽", text: $amount, help: "До \(AdminText.rub(left)). За неиспользованные дни: стоимость ÷ дни × оставшиеся полные дни.", keyboard: .numberPad)
                FlowLayout(spacing: 8) {
                    ForEach(["Неиспользованные дни", "Продвижение остановлено модератором", "Ошибочная оплата", "Технический сбой"], id: \.self) { r in
                        Button(r) { reason = r }.font(.on(14, .semibold)).foregroundStyle(reason == r ? .white : T.text)
                            .padding(.horizontal, 14).frame(height: 38).background(Capsule().fill(reason == r ? T.accentFill : T.surface)).buttonStyle(.plain)
                    }
                }
                AdminField(label: "Причина — её увидит покупатель в письме", text: $reason, lines: 3)
                AdminToggle(title: "Завершить услугу", sub: p["kind"].s == "plan" ? "Тариф закончится сейчас" : "Продвижение остановится", on: $stop)
                Button { Task { await send() } } label: { if busy { ProgressView().tint(.white) } else { Text("Вернуть деньги") } }
                    .buttonStyle(TButton(kind: .red)).disabled(busy)
                Button("Отмена") { dismiss() }.buttonStyle(TButton(kind: .soft))
            }
            .padding(20)
        }
        .background(T.bg.ignoresSafeArea())
        .presentationDetents([.large])
    }

    private func send() async {
        busy = true; defer { busy = false }
        do {
            _ = try await API.shared.post("/api/admin/payments/\(p["id"].s)/refund",
                                          ["amount": JSONValue.number(Double(Int(amount.filter(\.isNumber)) ?? 0)), "reason": .string(reason.trimmingCharacters(in: .whitespaces)), "stop": .bool(stop)],
                                          as: JSONValue.self)
            Haptic.success(); app.show("Возврат оформлен"); dismiss()
            await done()
        } catch { if !error.isCancellation { app.show(error.userMessage(), bad: true) } }
    }
}

/// Настройки оплаты: ЮKassa (shopId, ключ, уведомления, чеки).
struct AdminBillingView: View {
    var body: some View {
        AdminPage(title: "Деньги", icon: "creditcard.fill", tone: .gray, load: { try await API.shared.get("/api/admin/billing") }) { d, ctx in
            AdminMoneyTabs(current: "billing")
            BillingForm(d: d, ctx: ctx)
        }
    }
}

private struct BillingForm: View {
    let d: JSONValue
    let ctx: AdminPageCtx
    @State private var shopId: String
    @State private var secret = ""
    @State private var receipts: Bool
    @State private var vat: String
    @State private var mode: String
    @State private var tax: String

    init(d: JSONValue, ctx: AdminPageCtx) {
        self.d = d; self.ctx = ctx
        let c = d["config"] ?? .null
        _shopId = State(initialValue: c["shopId"].s); _receipts = State(initialValue: c["receipts"].b)
        _vat = State(initialValue: c["vat"].s); _mode = State(initialValue: c["mode"].s); _tax = State(initialValue: c["tax"].s)
    }

    private func opts(_ m: JSONValue?) -> [(String, String)] { (m?.keys ?? []).map { ($0, m?[$0].s ?? $0) } }

    var body: some View {
        let c = d["config"] ?? .null
        AdminPanel(title: "ЮKassa", sub: "Отдельный магазин для torgana.ru в вашем кабинете ЮKassa (можно в том же договоре, что и у ALBAKOV). Ключи — в «Интеграция → Ключи API».",
                   badge: (c["ready"].b ? (c["test"].b ? "тестовый магазин" : "подключена") : "не подключена", c["ready"].b)) {
            AdminField(label: "shopId", text: $shopId, keyboard: .numberPad)
            AdminField(label: "Секретный ключ", text: $secret, placeholder: c["hasSecret"].b ? "сохранён — оставьте пустым, чтобы не менять" : "live_… или test_…", secure: true)
            Text("Адрес для HTTP-уведомлений").font(.on(13.5, .semibold)).foregroundStyle(T.text2)
            AdminCopyRow(text: c["webhook"].s)
            Text("В ЮKassa: «Интеграция → HTTP-уведомления», события payment.succeeded и payment.canceled. Без уведомлений тоже работает — сайт проверяет платёж, когда человек возвращается с оплаты.")
                .font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            AdminToggle(title: "Отправлять чеки через ЮKassa", sub: "«Чеки от ЮKassa» или ваша онлайн-касса, подключённая к магазину (54-ФЗ)", on: $receipts)
            AdminPick(label: "НДС в чеке", options: opts(d["vat"]), value: $vat)
            AdminPick(label: "Признак расчёта", options: opts(d["modes"]), value: $mode)
            AdminPick(label: "Система налогообложения в чеке", options: opts(d["tax"]), value: $tax)
            Text("Нужна, только если у кассы несколько систем. Ставку НДС и систему налогообложения уточните у бухгалтера.").font(.on(12.5)).foregroundStyle(T.muted)
            AdminSave {
                await ctx.act("PUT", "/api/admin/billing", ["config": .object(["shopId": .string(shopId), "secret": .string(secret), "receipts": .bool(receipts),
                                                                              "vat": .string(vat), "mode": .string(mode), "tax": .string(tax)])],
                              ok: "Сохранено. Проверьте оплату тестовым магазином или на 1 ₽.")
                secret = ""
            }
            if c["ready"].b {
                Button("Отключить") {
                    ctx.confirm.wrappedValue = AdminConfirm(title: "Отключить оплату?", text: "Кнопки оплаты пропадут с сайта. Уже оплаченные тарифы и продвижение продолжат работать.", button: "Отключить", destructive: true) {
                        await ctx.act("PUT", "/api/admin/billing", ["config": .object(["clear": .bool(true)])], ok: "Оплата отключена")
                    }
                }
                .buttonStyle(TButton(kind: .line, height: 46))
            }
        }
    }
}

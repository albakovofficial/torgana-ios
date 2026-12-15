import SwiftUI

// «Деньги» → «Реклама» (renderAdsAdmin сайта): что идёт сейчас, подарки пользователю (тариф, реклама над поиском,
// продвижение в ленте), отключение идущего, бесплатный старт, цены.
struct AdminAdsView: View {
    var user = 0
    @EnvironmentObject private var nav: Nav
    @State private var tab = "promos"
    @State private var gift: Gift?

    enum Gift: String, Identifiable { case plan, promo, boost; var id: String { rawValue } }
    private static let svcReasons = ["Нарушение правил площадки", "Запрещённый товар или услуга", "Жалобы покупателей", "По просьбе продавца"]
    private static let svcHint = "Причину увидит продавец. Деньги не возвращаются автоматически — возврат оформляется в «Платежах»."

    var body: some View {
        AdminPage(title: "Деньги", icon: "creditcard.fill", tone: .gray, load: {
            async let ads: JSONValue = API.shared.get("/api/admin/ads")
            async let starter: JSONValue = API.shared.get("/api/admin/starter")
            async let bill: JSONValue = API.shared.get("/api/admin/billing")
            async let cfg: JSONValue = API.shared.get("/api/config")
            var o: [String: JSONValue] = try await ["ads": ads, "starter": starter, "bill": bill, "tags": cfg["billing"]?["boostTags"] ?? .array([])]
            if user > 0 { o["target"] = (try? await API.shared.get("/api/admin/users/\(user)", as: JSONValue.self)) ?? .null }
            return .object(o)
        }) { d, ctx in
            AdminMoneyTabs(current: "ads")
            let ads = d["ads"] ?? .null, st = d["starter"] ?? .null
            AdminTiles(items: [(Fmt.number(ads["promos"].arr.count), "Реклама над поиском · идёт сейчас"), (Fmt.number(ads["boosts"].arr.count), "Продвижение в ленте · идёт сейчас"),
                               (Fmt.number(ads["plans"].arr.count), "Тарифы · идёт сейчас"),
                               (st["on"].b ? "\(st["used"].n) / \(st["limit"].n)" : "выкл.", st["on"].b ? "Бесплатный старт · осталось мест: \(max(0, st["limit"].n - st["used"].n))" : "Бесплатный старт выключен")])
            giftPanel(d["target"], ctx)
            AdminPanel(title: "Идёт сейчас") {
                AdminChips(items: [("promos", "Реклама над поиском · \(ads["promos"].arr.count)"), ("boosts", "Продвижение · \(ads["boosts"].arr.count)"), ("plans", "Тарифы · \(ads["plans"].arr.count)")], value: $tab)
                let list = ads[tab].arr
                if list.isEmpty { Text("Сейчас ничего не идёт.").font(.on(14)).foregroundStyle(T.muted) }
                ForEach(list.indices, id: \.self) { i in svcRow(list[i], ctx) }
                Text("Отключение не возвращает деньги — возврат оформляется в «Платежах».").font(.on(12.5)).foregroundStyle(T.muted)
            }
            StarterForm(st: st, ctx: ctx)
            PricesForm(bill: d["bill"] ?? .null, ctx: ctx)
            Color.clear.frame(height: 0).sheet(item: $gift) { g in
                AdminGiftSheet(kind: g, target: d["target"] ?? .null, tags: d["tags"].arr.map(\.s)) { await ctx.reload() }
            }
        }
    }

    // MARK: подарки

    @ViewBuilder private func giftPanel(_ target: JSONValue?, _ ctx: AdminPageCtx) -> some View {
        AdminPanel(title: "Подарить") {
            AdminGiftFind(current: user) { id in nav.replaceTop(.admin(.money("ads:\(id)"))) }
            if let t = target, !t.isNull, let u = t["user"] {
                HStack(spacing: 10) {
                    Avatar(name: u["name"].s, url: u["avatar"]?.string, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(u["name"].s).font(.on(15.5, .bold)).foregroundStyle(T.text)
                        Text(Self.who(u))
                            .font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Button("Карточка") { nav.push(.admin(.user(u["id"].n))) }.buttonStyle(TButton(kind: .soft, height: 34, full: false)).font(.on(13, .semibold))
                }
                if u["blocked"].b {
                    AdminBanner(text: "Пользователь заблокирован — дарить нельзя.", danger: true)
                } else {
                    let ls = t["listings"].arr
                    Button { gift = .plan } label: { Label("Подарить тариф", systemImage: "storefront") }.buttonStyle(TButton(kind: .dark, height: 44))
                    Button { gift = .promo } label: { Label("Подарить рекламу", systemImage: "megaphone") }.buttonStyle(TButton(kind: .soft, height: 44))
                        .disabled(!ls.contains { $0["status"].s == "active" })
                    Button { gift = .boost } label: { Label("Подарить продвижение", systemImage: "bolt") }.buttonStyle(TButton(kind: .soft, height: 44))
                        .disabled(!ls.contains { ["active", "pending", "scheduled", "rejected"].contains($0["status"].s) })
                }
                if u["plan"].present {
                    let pl = u["plan"]
                    stopRow("storefront", (pl["trial"].b ? "Бесплатный тариф" : "Тариф") + " «\(pl["name"].s)»", "до " + Fmt.day(pl["until"].double), planStop(u["id"].n, u["name"].s), ctx)
                }
                let promos = t["services"]["promos"].arr, boosts = t["services"]["boosts"].arr
                ForEach(promos.indices, id: \.self) { i in
                    let p = promos[i]
                    stopRow("megaphone", "Реклама над поиском", "«\(p["title"].s)» · до " + Fmt.day(p["endsAt"].double), promoStop(p["id"].n), ctx)
                }
                ForEach(boosts.indices, id: \.self) { i in
                    let b = boosts[i]
                    stopRow("bolt", "Продвижение" + Self.kinds(b, ": "), "«\(b["title"].s)» · " + Self.until(b), boostStop(b["id"].n), ctx)
                }
            } else {
                Text(user > 0 ? "Пользователь № \(user) не найден." : "Найдите пользователя — подарите тариф любому, а рекламу и продвижение — его объявлениям. Всё бесплатно, пользователь получит уведомление.")
                    .font(.on(13.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: идущее

    private func svcRow(_ x: JSONValue, _ ctx: AdminPageCtx) -> some View {
        let name: String = x["user"]["name"].s
        let gift: String = x["gift"].b ? " · подарок" : ""
        switch tab {
        case "boosts":
            return stopRow("bolt", x["title"].s + Self.kinds(x, " — "), name + " · " + Self.until(x) + gift, boostStop(x["id"].n), ctx)
        case "plans":
            let pl = x["plan"]
            return stopRow("storefront", "«\(pl["name"].s)»" + (pl["trial"].b ? " · бесплатный" : ""), name + " · до " + Fmt.day(pl["until"].double), planStop(x["user"]["id"].n, name), ctx)
        default:
            let stats: String = " · показы \(Fmt.number(x["shows"].n)), переходы \(Fmt.number(x["clicks"].n))"
            return stopRow("megaphone", x["title"].s, name + " · до " + Fmt.day(x["endsAt"].double) + stats + gift, promoStop(x["id"].n), ctx)
        }
    }

    private static func kinds(_ b: JSONValue, _ sep: String) -> String {
        let k = b["kinds"].arr.map(\.s)
        return k.isEmpty ? "" : sep + k.joined(separator: ", ")
    }
    private static func until(_ b: JSONValue) -> String { b["status"].s == "active" ? "до " + Fmt.day(b["endsAt"].double) : "начнётся после проверки" }
    private static func who(_ u: JSONValue) -> String {
        let pl = u["plan"]
        let plan: String = pl.present ? " · " + (pl["trial"].b ? "бесплатный " : "") + "«\(pl["name"].s)» до " + Fmt.day(pl["until"].double) : " · без тарифа"
        return "\(u["email"].s) · № \(u["id"].n)" + plan
    }

    private func stopRow(_ icon: String, _ t: String, _ sub: String, _ ask: ReasonAsk, _ ctx: AdminPageCtx) -> some View {
        HStack(spacing: 10) {
            ToneTile(icon: icon, tone: .blue, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(t).font(.on(14.5, .bold)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                Text(sub).font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button("Отключить") { ctx.ask.wrappedValue = ask }.buttonStyle(TButton(kind: .line, height: 34, full: false)).font(.on(13, .semibold))
        }
    }

    private func stop(_ title: String, _ url: String, _ ok: String) -> ReasonAsk {
        ReasonAsk(title: title, hint: Self.svcHint, url: url, ok: ok, reasons: Self.svcReasons, placeholder: "Почему отключаем — для продавца", done: "Отключено")
    }
    private func planStop(_ uid: Int, _ name: String) -> ReasonAsk { stop("Отключить тариф — \(name)", "/api/admin/users/\(uid)/plan/stop", "Отключить тариф") }
    private func promoStop(_ id: Int) -> ReasonAsk { stop("Отключить рекламу над поиском", "/api/admin/ads/\(id)/stop", "Отключить рекламу") }
    private func boostStop(_ id: Int) -> ReasonAsk { stop("Отключить продвижение", "/api/admin/boosts/\(id)/stop", "Отключить продвижение") }
}

/// Поиск пользователя для подарка: один найден — сразу он, несколько — список.
private struct AdminGiftFind: View {
    let current: Int
    let pick: (Int) -> Void
    @State private var q = ""
    @State private var found: [AdminUserRow]?
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(T.muted)
                TextField("Email, имя или № пользователя", text: $q).font(.on(16)).submitLabel(.search)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().onSubmit { Task { await find() } }
            }
            .padding(.horizontal, 16).frame(height: 50).background(Capsule().fill(T.surface))
            if let found {
                if found.isEmpty { Text("Никого не нашли.").font(.on(14)).foregroundStyle(T.muted) }
                ForEach(found.prefix(8)) { u in
                    Button { pick(u.id) } label: { AdminUserRowView(u: u) }.buttonStyle(.plain)
                }
            }
        }
    }
    private func find() async {
        let v = q.trimmingCharacters(in: .whitespaces)
        guard !v.isEmpty else { found = nil; return }
        guard let r: AdminUsersPage = try? await API.shared.get("/api/admin/users", query: ["q": v]) else { return }
        if r.items.count == 1 { found = nil; pick(r.items[0].id) } else { found = r.items }
    }
}

/// Окно подарка: тариф (какой и на сколько дней), реклама над поиском (объявление, дни), продвижение (объявление, что включить).
struct AdminGiftSheet: View {
    let kind: AdminAdsView.Gift
    let target: JSONValue
    let tags: [String]
    var done: @MainActor () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var plan = "pro"
    @State private var days: String
    @State private var listing = ""
    @State private var xl = true
    @State private var ring = true
    @State private var picked: Set<String> = []
    @State private var busy = false

    init(kind: AdminAdsView.Gift, target: JSONValue, tags: [String], done: @escaping @MainActor () async -> Void) {
        self.kind = kind; self.target = target; self.tags = tags; self.done = done
        _days = State(initialValue: kind == .plan ? "90" : "7")
        let ok: Set<String> = kind == .promo ? ["active"] : ["active", "pending", "scheduled", "rejected"]
        _listing = State(initialValue: target["listings"].arr.first { ok.contains($0["status"].s) }?["id"].s ?? "")
    }

    private var options: [(String, String)] {
        let ok: Set<String> = kind == .promo ? ["active"] : ["active", "pending", "scheduled", "rejected"]
        return target["listings"].arr.filter { ok.contains($0["status"].s) }.map { ($0["id"].s, "\($0["title"].s) · \(AdminStatus.label($0["status"].string, final: $0["rejectFinal"].bool).lowercased())") }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(kind == .plan ? "Подарить тариф — \(target["user"]?["name"].s ?? "")" : kind == .promo ? "Подарить рекламу над поиском" : "Подарить продвижение в ленте")
                    .font(.on(22, .heavy)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                Text(kind == .plan ? "Бесплатно, без оплаты. Если такой тариф уже есть — продлим на эти дни."
                     : kind == .promo ? "Бесплатно: объявление появится в блоке «Реклама» над выдачей. Если реклама уже идёт — продлим." : "Бесплатно, на 7 дней. Объявление на проверке — начнётся с публикацией.")
                    .font(.on(14)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                switch kind {
                case .plan:
                    AdminPick(label: "Тариф", options: [("pro", "«Магазин Про»"), ("shop", "«Магазин»")], value: $plan)
                    AdminField(label: "Дней", text: $days, keyboard: .numberPad)
                case .promo:
                    AdminPick(label: "Объявление", options: options, value: $listing)
                    AdminField(label: "Дней (1–90)", text: $days, keyboard: .numberPad)
                case .boost:
                    AdminPick(label: "Объявление", options: options, value: $listing)
                    AdminToggle(title: "XL-карточка", on: $xl)
                    AdminToggle(title: "Яркая рамка", on: $ring)
                    Text("Метки на фото — до двух").font(.on(13.5, .semibold)).foregroundStyle(T.text2)
                    FlowLayout(spacing: 8) {
                        ForEach(tags, id: \.self) { t in
                            let on = picked.contains(t)
                            Button(t) { if on { picked.remove(t) } else if picked.count < 2 { picked.insert(t) } }
                                .font(.on(14, .semibold)).foregroundStyle(on ? T.onInk : T.text)
                                .padding(.horizontal, 14).frame(height: 38).background(Capsule().fill(on ? T.ink : T.surface)).buttonStyle(.plain)
                        }
                    }
                }
                Button { Task { await send() } } label: { if busy { ProgressView().tint(.white) } else { Text("Подарить") } }
                    .buttonStyle(TButton(kind: .dark)).disabled(busy || (kind != .plan && listing.isEmpty))
                Button("Отмена") { dismiss() }.buttonStyle(TButton(kind: .soft))
            }
            .padding(20)
        }
        .background(T.bg.ignoresSafeArea())
        .presentationDetents([.large])
    }

    private func send() async {
        busy = true; defer { busy = false }
        let uid = target["user"]?["id"].n ?? 0
        do {
            switch kind {
            case .plan: _ = try await API.shared.post("/api/admin/users/\(uid)/plan", ["plan": plan, "days": days], as: JSONValue.self)
            case .promo: _ = try await API.shared.post("/api/admin/listings/\(listing)/promo", ["days": days], as: JSONValue.self)
            case .boost:
                _ = try await API.shared.post("/api/admin/listings/\(listing)/boost", ["xl": JSONValue.bool(xl), "frame": .bool(ring), "tags": .array(picked.sorted().map { .string($0) })], as: JSONValue.self)
            }
            let what: String = kind == .plan ? "Тариф подарен" : kind == .promo ? "Реклама подарена" : "Продвижение подарено"
            Haptic.success(); AppState.shared.show(what + " — продавец получил уведомление")
            dismiss(); await done()
        } catch { if !error.isCancellation { AppState.shared.show(error.userMessage(), bad: true) } }
    }
}

private struct StarterForm: View {
    let ctx: AdminPageCtx
    let used: Int
    let limitNow: Int
    @State private var on: Bool
    @State private var days: String
    @State private var limit: String
    init(st: JSONValue, ctx: AdminPageCtx) {
        self.ctx = ctx; used = st["used"].n; limitNow = st["limit"].n
        _on = State(initialValue: st["on"].b); _days = State(initialValue: st["days"].s); _limit = State(initialValue: st["limit"].s)
    }
    var body: some View {
        AdminPanel(title: "Бесплатный старт", sub: "Первые бизнес-аккаунты сами выбирают «Магазин» или «Магазин Про» за 0 ₽ на странице «Для бизнеса»; дальше — по обычной цене, если продлят. Один раз на аккаунт и на ИНН.",
                   badge: (on ? "занято \(used) из \(limitNow)" : "выключено", on)) {
            AdminToggle(title: "Бесплатный старт включён", sub: "Выключите — новые подключения прекратятся, выданные продолжат действовать", on: $on)
            AdminField(label: "Дней бесплатно", text: $days, keyboard: .numberPad)
            AdminField(label: "Мест", text: $limit, keyboard: .numberPad)
            AdminSave { await ctx.act("PUT", "/api/admin/starter", ["on": .bool(on), "days": .string(days), "limit": .string(limit)], ok: "Сохранено") }
        }
    }
}

/// Цены: «Магазин», «Магазин Про», продвижение, реклама над поиском, скидки и бюджет Про.
private struct PricesForm: View {
    let bill: JSONValue
    let ctx: AdminPageCtx
    @State private var v: [String: String]
    private static let groups: [(String, String, String, [(String, String)])] = [
        ("shop", "«Магазин»", "storefront", [("1", "1 мес."), ("3", "3 мес."), ("12", "12 мес.")]),
        ("pro", "«Магазин Про»", "storefront", [("1", "1 мес."), ("3", "3 мес."), ("12", "12 мес.")]),
        ("boost", "Продвижение в ленте · 7 дней", "bolt", [("xl", "XL"), ("frame", "Рамка"), ("tags", "Метки"), ("all", "Всё в одном")]),
        ("promo", "Реклама над поиском", "megaphone", [("3", "3 дня"), ("7", "7 дней"), ("30", "30 дней")])]
    private static let singles = [("proDiscount", "Скидка на рекламу над поиском для «Магазин Про», %"), ("proBudget", "Бюджет на продвижение в «Магазин Про» на 30 дней, ₽ (0 — нет)"),
                                  ("autoDiscount", "Скидка при автопродлении тарифа, % (0 — без скидки)")]

    init(bill: JSONValue, ctx: AdminPageCtx) {
        self.bill = bill; self.ctx = ctx
        _v = State(initialValue: Self.values(bill["prices"] ?? .null))
    }

    private static func values(_ p: JSONValue) -> [String: String] {
        var out: [String: String] = [:]
        for (g, _, _, items) in groups { for (k, _) in items { out["\(g).\(k)"] = p[g]?[k].s ?? "" } }
        for (k, _) in singles { out[k] = p[k].s }
        return out
    }

    private func bind(_ k: String) -> Binding<String> { Binding(get: { v[k] ?? "" }, set: { v[k] = $0 }) }

    var body: some View {
        AdminPanel(title: "Цены", sub: "Новые цены сразу видны на сайте; уже оплаченное не меняется.") {
            ForEach(Self.groups, id: \.0) { g, title, icon, items in
                Label(title, systemImage: icon).font(.on(15, .bold)).foregroundStyle(T.text)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(items, id: \.0) { k, label in AdminField(label: "\(label), ₽", text: bind("\(g).\(k)"), keyboard: .numberPad) }
                }
            }
            ForEach(Self.singles, id: \.0) { k, label in AdminField(label: label, text: bind(k), keyboard: .numberPad) }
            AdminSave(title: "Сохранить цены") { await ctx.act("PUT", "/api/admin/billing", ["prices": payload(v)], ok: "Цены сохранены") }
            AdminSave(title: "Цены по умолчанию", kind: .soft) {
                await ctx.act("PUT", "/api/admin/billing", ["prices": bill["defaults"] ?? .null], ok: "Вернули цены по умолчанию")
                v = Self.values(bill["defaults"] ?? .null)
            }
        }
    }

    private func payload(_ v: [String: String]) -> JSONValue {
        var o: [String: JSONValue] = [:]
        for (g, _, _, items) in Self.groups {
            o[g] = .object(Dictionary(uniqueKeysWithValues: items.map { k, _ in (k, JSONValue.string(v["\(g).\(k)"] ?? "")) }))
        }
        for (k, _) in Self.singles { o[k] = .number(Double(Int(v[k] ?? "") ?? 0)) }
        return .object(o)
    }
}

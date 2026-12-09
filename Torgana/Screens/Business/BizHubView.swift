import SwiftUI

// Главный экран: тарифы (карточки — TariffCards.swift), чек-лист запуска, доверие, платежи; у официального аккаунта —
// витрина, статистика и продвижение без тарифа.
struct BizHubView: View {
    let h: BizHub
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var app: AppState

    private var official: Bool { h.shop.official == true }
    private var open: Bool { official || h.plan != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if official {
                planCard
                SettingsGroup {
                    row(.shop, sub: "заполнено \(shopFilled) из 6 · обложка, описание, адрес", last: true) { nav.push(.business(.shop)) }
                }
                HStack(spacing: 10) {
                    tile(.stats, "просмотры и избранное")
                    tile(.promo, promoSub)
                }
            } else {
                // Тарифы — для информации (TariffCards.swift). Подключённый — первым, над чек-листом запуска: это главное
                // в разделе. Ничего у тарифа не ведёт к оплате: только строка под карточками, без ссылки, тарифа и цены.
                if h.plan == nil { intro }
                if !h.invites.isEmpty { invites }
                TariffCarousel(hub: h)
                if open && !launched { checklist }
                if let b = h.budget { budgetCard(b) }
                if open { toolTiles }
                siteNote
            }
            trust
            if open || !(h.payments ?? []).isEmpty {
                SettingsGroup {
                    row(.payments, sub: paySub, last: true) { nav.push(.business(.payments)) }
                }
            }
        }
    }

    // 1.1: бюджет «Магазина Про» — сколько осталось, когда обновится. Потратить — на сайте (здесь ничего не продаётся).
    private func budgetCard(_ b: BizBudget) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "wallet.bifold.fill").font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 40, height: 40).background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Tone.yellow.gradient))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Бюджет на продвижение").font(.on(15.5, .bold)).foregroundStyle(T.text)
                    Text(b.renews.map { "обновится \(Fmt.day($0)) · не копится" } ?? "не копится").font(.on(12.5)).foregroundStyle(T.muted)
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 1) {
                    Text("\(Fmt.number(b.left)) ₽").font(.on(19, .heavy)).foregroundStyle(T.text)
                    Text("из \(Fmt.number(b.total)) ₽").font(.on(12)).foregroundStyle(T.muted)
                }
            }
            GeometryReader { g in
                Capsule().fill(T.surface).overlay(alignment: .leading) {
                    Capsule().fill(Tone.yellow.gradient).frame(width: g.size.width * CGFloat(b.left) / CGFloat(max(1, b.total)))
                }
            }
            .frame(height: 8)
            ForEach(b.items.prefix(3)) { x in
                HStack {
                    Text(x.title).font(.on(13.5)).foregroundStyle(T.text2).lineLimit(1)
                    Spacer(minLength: 8)
                    Text("−\(Fmt.number(x.amount)) ₽").font(.on(13.5, .semibold)).foregroundStyle(T.text)
                }
            }
            Text("Потратить бюджет можно на сайте torgana.ru, когда продвигаете объявление").font(.on(12)).foregroundStyle(T.muted)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.card))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(T.line, lineWidth: 1))
    }

    // 1.1: сотрудники и быстрые ответы — плитками.
    private var toolTiles: some View {
        HStack(spacing: 10) {
            tile(.staff, h.tools.map { "\($0.staff) из \($0.staffMax)" + ($0.invited > 0 ? " · ждём \($0.invited)" : "") } ?? "до 3 в чатах")
            tile(.replies, h.tools?.autoReply == true ? "автоответ включён" : "шаблоны и автоответ")
        }
    }

    // 1.1: приглашения стать сотрудником чужого магазина и магазины, где я уже сотрудник.
    private var invites: some View {
        SettingsGroup(title: "Вы в команде магазина") {
            ForEach(Array(h.invites.enumerated()), id: \.element.id) { i, v in
                HStack(spacing: 12) {
                    Avatar(name: v.shop.name, url: v.shop.avatar, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("«\(v.shop.name)»").font(.on(15.5, .semibold)).foregroundStyle(T.text).lineLimit(1)
                        Text(v.status == "active" ? "Чаты магазина — в «Сообщениях»" : "Зовёт отвечать покупателям").font(.on(12.5)).foregroundStyle(T.muted)
                    }
                    Spacer(minLength: 6)
                    if v.status == "active" {
                        Button("Уйти") { Task { await staffAct(v.id, "leave") } }.buttonStyle(TButton(kind: .soft, height: 34, full: false))
                    } else {
                        Button("Принять") { Task { await staffAct(v.id, "accept") } }.buttonStyle(TButton(kind: .accent, height: 34, full: false))
                    }
                }
                .padding(.horizontal, 14).frame(minHeight: 64)
                .overlay(alignment: .top) { if i > 0 { T.line.opacity(0.7).frame(height: 1).padding(.leading, 66) } }
            }
        }
    }

    private func staffAct(_ id: Int, _ act: String) async {
        do {
            try await API.shared.post("/api/my/staff-invites/\(id)/\(act)")
            if act == "accept" { Haptic.success(); app.show("Готово — чаты магазина появились в «Сообщениях»") }
            await BizStore.shared.load()
        } catch { app.fail(error) }
    }

    // 9 декабря, вариант B: где подключают тариф — яркой плашкой, но только текстом: без ссылки и кнопки (App Store 3.1.1).
    private var siteNote: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Оплата — только на сайте", systemImage: "lock.fill").font(.on(13, .semibold)).opacity(0.9)
            Text("torgana.ru → «Для бизнеса»").font(.on(20, .heavy)).minimumScaleFactor(0.8).lineLimit(1)
            Text("Войдите тем же аккаунтом. После оплаты тариф включится и в приложении.").font(.on(13.5)).opacity(0.9)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.white)
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.grad))
        .accessibilityElement(children: .combine)
    }

    // 9 декабря, вариант B: «Доверие покупателей» — две большие плитки с описанием и кнопкой.
    private var trust: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ДОВЕРИЕ ПОКУПАТЕЛЕЙ").font(.on(12, .semibold)).kerning(0.5).foregroundStyle(T.muted).padding(.horizontal, 4)
            HStack(alignment: .top, spacing: 10) {
                trustTile(icon: "checkmark.shield.fill", tone: .green, title: bizTitle,
                          text: "Значок «ИП проверен» у имени и в объявлениях. Бесплатно, обычно за день.",
                          status: h.biz?.status == "verified" ? nil : h.biz?.status == "pending" || h.biz?.status == "rejected" ? bizStatus : nil,
                          button: h.biz?.status == "verified" ? nil : h.biz?.status == "pending" ? "Открыть" : h.biz?.status == "rejected" ? "Исправить" : "Подтвердить",
                          done: h.biz?.status == "verified", locked: false) { nav.push(.business(.trust)) }
                trustTile(icon: "checkmark.seal.fill", tone: .teal, title: "Галочка бренда",
                          text: "Для владельцев товарного знака. Объёмная галочка рядом с именем.",
                          status: nil, button: app.me?.badges?.tm != nil ? nil : bizSent ? "Подать заявку" : "После ИП",
                          done: app.me?.badges?.tm != nil, locked: !bizSent) { nav.push(.business(bizSent ? .brand : .trust)) }
            }
            .fixedSize(horizontal: false, vertical: true)   // плитки одной высоты
        }
    }

    private func trustTile(icon: String, tone: Tone, title: String, text: String, status: RowStatus?, button: String?, done: Bool, locked: Bool,
                           action: @escaping () -> Void) -> some View {
        Button { Haptic.tap(); action() } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    Image(systemName: icon).font(.system(size: 22, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 48, height: 48).background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(tone.gradient))
                    Spacer(minLength: 4)
                    if let status {
                        Text(status.text).font(.on(11.5, .bold)).foregroundStyle(status.tone.ink)
                            .padding(.horizontal, 8).frame(height: 22).background(Capsule().fill(status.tone.fill)).fixedSize()
                    }
                }
                Text(title).font(.on(15.5, .bold)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                Text(text).font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Group {
                    if done {
                        Label("Готово", systemImage: "checkmark").font(.on(14, .bold)).foregroundStyle(T.good)
                            .frame(maxWidth: .infinity).frame(height: 38).background(Capsule().fill(T.goodSoft))
                    } else if let button {
                        HStack(spacing: 6) {
                            if locked { Image(systemName: "lock.fill").font(.system(size: 12, weight: .bold)) }
                            Text(button).font(.on(14, .bold))
                        }
                        .foregroundStyle(locked ? T.muted : .white)
                        .frame(maxWidth: .infinity).frame(height: 38)
                        .background(Capsule().fill(locked ? AnyShapeStyle(T.surface) : AnyShapeStyle(T.accentFill)))
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.card))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(T.line, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(CardPress())
    }

    // Тариф: что подключено и сколько осталось.
    private var planCard: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(official ? "Аккаунт" : h.plan?.trial == true ? "Бесплатный период" : "Ваш тариф").font(.on(13)).opacity(0.85)
            Text(official ? "Официальный аккаунт Торганы" : h.plan?.name ?? "").font(.on(22, .heavy))
            Text(official ? "Витрина, статистика и закреплённые — без тарифа" : left).font(.on(13.5)).opacity(0.92)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.grad))
    }

    private var left: String {
        guard let p = h.plan else { return "" }
        let days = max(0, Int(ceil((p.until / 1000 - Date().timeIntervalSince1970) / 86400)))
        return "до \(Fmt.day(p.until)) · осталось \(days) \(Fmt.plural(days, "день", "дня", "дней"))"
    }

    // Без тарифа: что даёт магазин; проверка ИП и галочка — бесплатно и без тарифа.
    private var intro: some View {
        VStack(spacing: 14) {
            Image(systemName: "storefront.fill").font(.system(size: 26)).foregroundStyle(T.accent)
                .frame(width: 56, height: 56).background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(T.accentSoft))
            VStack(spacing: 6) {
                Text("Магазин на Торгане").font(.on(19, .heavy)).foregroundStyle(T.text)
                Text("Объявления бесплатны для всех. Тариф добавляет витрину, статистику и значок «Магазин».")
                    .font(.on(14)).foregroundStyle(T.muted).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .panel(radius: 22)
    }

    // Чек-лист запуска: тариф, обложка и описание, проверка ИП; галочка — по желанию.
    private var steps: [(title: String, sub: String, done: Bool, to: BizSection?)] {
        let cover = !(h.shop.cover ?? "").isEmpty, about = !(h.shop.about ?? "").isEmpty
        return [
            (official ? "Официальный аккаунт" : "Тариф «\(h.plan?.name ?? "")»", official ? "без срока" : left, true, nil),
            ("Обложка и описание", "витрина", cover && about, .shop),
            ("Подтвердите ИП или компанию", h.biz?.status == "pending" ? "на проверке — обычно за день" : "значок «ИП проверен» · 2 минуты", h.biz?.status == "verified", .trust),
            ("Галочка бренда", "по желанию · нужен товарный знак", app.me?.badges?.tm != nil, bizSent ? .brand : .trust),
        ]
    }
    private var launched: Bool { steps.prefix(3).allSatisfy(\.done) }

    private var checklist: some View {
        let done = steps.filter(\.done).count
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Запуск магазина").font(.on(17, .heavy)).foregroundStyle(T.text)
                    Text("\(done) из \(steps.count) шагов").font(.on(13)).foregroundStyle(T.muted)
                }
                Spacer()
                Text("\(done * 100 / steps.count)%").font(.on(22, .heavy)).foregroundStyle(T.accent)
            }
            .padding(.horizontal, 16).padding(.top, 14)
            GeometryReader { g in
                Capsule().fill(T.surface).overlay(alignment: .leading) { Capsule().fill(T.accent).frame(width: g.size.width * CGFloat(done) / CGFloat(steps.count)) }
            }
            .frame(height: 6).padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 6)
            ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                Button { if let to = s.to, !s.done { nav.push(.business(to)) } } label: {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle().fill(s.done ? T.goodSoft : i == steps.firstIndex { !$0.done } ? T.accentSoft : T.surface)
                            if s.done { Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(T.good) }
                            else { Text("\(i + 1)").font(.on(14, .heavy)).foregroundStyle(i == steps.firstIndex { !$0.done } ? T.accent : T.muted) }
                        }
                        .frame(width: 32, height: 32)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(s.title).font(.on(15, .semibold)).foregroundStyle(s.done ? T.muted : T.text).strikethrough(s.done, color: T.faint)
                            Text(s.sub).font(.on(12.5)).foregroundStyle(T.muted)
                        }
                        Spacer(minLength: 6)
                        if !s.done && s.to != nil { Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.faint) }
                    }
                    .padding(.horizontal, 16).frame(minHeight: 58).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .overlay(alignment: .top) { T.line.opacity(0.6).frame(height: 1).padding(.leading, 60) }
            }
        }
        .padding(.bottom, 4)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.card))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(T.line, lineWidth: 1))
    }

    /// Строка раздела: значок, цвет и название — из BizSection (те же, что в шапке раздела).
    private func row(_ s: BizSection, title: String? = nil, sub: String, status: RowStatus? = nil, locked: Bool = false, last: Bool = false,
                     action: @escaping () -> Void) -> some View {
        SettingsRow(icon: s.icon, color: s.tone.color, title: title ?? s.title, sub: sub, status: status, locked: locked, last: last, action: action)
    }

    private func tile(_ s: BizSection, _ sub: String) -> some View {
        Button { nav.push(.business(s)) } label: {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: s.icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 32, height: 32).background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(s.tone.color))
                VStack(alignment: .leading, spacing: 1) {
                    Text(s.title).font(.on(15.5, .semibold)).foregroundStyle(T.text)
                    Text(sub).font(.on(12.5)).foregroundStyle(T.muted).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.card))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(T.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var shopFilled: Int {
        let s = h.shop
        return [s.cover, s.about, s.address, s.hours, s.site, s.delivery].filter { !($0 ?? "").isEmpty }.count
    }
    private var promoSub: String {
        let n = (h.promotions ?? []).filter { $0.status == "active" }.count
        return n > 0 ? "\(n) \(Fmt.plural(n, "активное", "активных", "активных"))" : "нет активных"
    }
    private var paySub: String {
        let n = (h.payments ?? []).count
        return n > 0 ? "\(n) \(Fmt.plural(n, "платёж", "платежа", "платежей"))" : "чеки приходят на почту"
    }
    private var bizSent: Bool { ["pending", "verified"].contains(h.biz?.status ?? "") }
    private var bizTitle: String { h.biz?.kind == "org" && h.biz?.status == "verified" ? "Компания проверена" : "ИП или компания" }
    private var bizStatus: RowStatus { TrustView.status(of: h.biz) }
}

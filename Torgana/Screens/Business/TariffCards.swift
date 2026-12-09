import SwiftUI

// Тарифы «Магазин» и «Магазин Про» в приложении — только для информации (решение владельца 6 декабря, вариант 1).
// 1.1 (тарифы 2.0, 9 декабря): карточки листаются свайпом от дешёвого к дорогому — «Магазин», затем «Магазин Про»
// (TariffCarousel); у «Про» — лента «Выбирают магазины» и бюджет на продвижение, у «Магазина» — что есть только в «Про».
// В приложении тариф не продаётся и ничто не ведёт к оплате: ни кнопки «Оплатить», ни формы ЮKassa, ни ссылки на сайт
// у тарифа (правило App Store 3.1.1). Карточка: что даёт тариф, цена, статус. Подключён — срок и управление магазином.
// Под карточками — одна строка без ссылки: где подключают тариф (BizHubView).

/// Цены тарифов с сервера (/api/my/business → prices): месяцы → рубли.
struct BizPrices: Decodable {
    let shop: [String: Double]?
    let pro: [String: Double]?
    let proDiscount: Double?
    let proBudget: Double?
    let autoDiscount: Double?

    func month(_ plan: String) -> Int? { (plan == "pro" ? pro : shop)?["1"].map { Int($0) } }
    /// Месяц при оплате за год — «от … ₽ в месяц».
    func yearMonthly(_ plan: String) -> Int? { (plan == "pro" ? pro : shop)?["12"].map { Int(($0 / 12).rounded()) } }
}

struct TariffCard: View {
    let plan: String              // shop | pro
    let hub: BizHub
    @EnvironmentObject private var nav: Nav

    private var pro: Bool { plan == "pro" }
    private var active: Bool { hub.plan?.id == plan }
    private var name: String { pro ? "Магазин Про" : "Магазин" }

    private var budget: Int { Int(hub.prices?.proBudget ?? 500) }
    /// Значок, текст, новое ли (метка «Новое»).
    private var perks: [(String, String, Bool)] {
        let d = hub.prices?.proDiscount.map { Int($0) } ?? 30
        return pro
            ? [("checkmark", "Всё, что есть в «Магазине»", false),
               ("person.2.fill", "Сотрудники: до 3 человек отвечают в чатах", true)]
              + (budget > 0 ? [("wallet.bifold.fill", "\(Fmt.number(budget)) ₽ на продвижение каждый месяц", true)] : [])
              + [("moon.fill", "Автоответ, пока магазин закрыт", true),
                 ("chart.line.uptrend.xyaxis", "Путь покупателя: от показа до чата и сделки", true),
                 ("pin.fill", "До 3 закреплённых объявлений на витрине", false),
                 ("percent", "Скидка \(d)% на рекламу над поиском", false)]
            : [("storefront.fill", "Витрина: обложка, описание, часы, адрес", false),
               ("bag.fill", "Значок «Магазин» у имени и в объявлениях", false),
               ("chart.bar.fill", "Статистика всех объявлений и выгрузка в Excel", false),
               ("text.bubble.fill", "До 30 шаблонов ответов в чате", false)]
    }
    /// Что есть только в «Про» — подсказка внизу карточки «Магазина».
    private var proOnly: [String] {
        ["Сотрудники в чатах"] + (budget > 0 ? ["\(Fmt.number(budget)) ₽ на продвижение каждый месяц"] : []) + ["Автоответ, пока закрыто", "Путь покупателя до сделки"]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            head
            if pro && budget > 0 {
                HStack(spacing: 10) {
                    Image(systemName: "gift.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 30, height: 30).background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Tone.yellow.gradient))
                    (Text("\(Fmt.number(budget)) ₽ на продвижение").bold() + Text(" каждый месяц уже внутри тарифа"))
                        .font(.on(13.5)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                }
                .padding(11).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.warnSoft))
                .padding(.top, 14)
            }
            VStack(alignment: .leading, spacing: 11) {
                ForEach(perks, id: \.1) { icon, text, isNew in
                    HStack(alignment: .top, spacing: 11) {
                        Image(systemName: icon).font(.system(size: 12, weight: .bold)).foregroundStyle(T.accent)
                            .frame(width: 26, height: 26).background(Circle().fill(T.accentSoft))
                        (Text(text) + (isNew ? Text("  Новое").font(.on(11.5, .bold)).foregroundStyle(T.hot) : Text("")))
                            .font(.on(14.5, .medium)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 3)
                    }
                }
            }
            .padding(.top, 16)
            if !pro && !active {
                VStack(alignment: .leading, spacing: 9) {
                    Text("ЕСТЬ В «МАГАЗИН ПРО»").font(.on(11.5, .semibold)).kerning(0.5).foregroundStyle(T.muted)
                    ForEach(proOnly, id: \.self) { t in
                        Label { Text(t).font(.on(13.5)).foregroundStyle(T.muted) } icon: { Image(systemName: "lock.fill").font(.system(size: 11)).foregroundStyle(T.faint) }
                    }
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.surface))
                .padding(.top, 16)
            }
            Spacer(minLength: 0)
            if active { manage }
        }
        .padding(18)
        .padding(.top, pro ? 6 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.card))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(active ? T.accentFill : T.line, lineWidth: active ? 2 : 1))
        .shadow(color: Color(hex: 0x101828).opacity(active ? 0.08 : 0.04), radius: 14, y: 6)
        // лента — поверх рамки карточки, а не под ней
        .overlay(alignment: .topLeading) {
            if pro && !active {
                Label("Выбирают магазины", systemImage: "star.fill")
                    .font(.on(12, .bold)).foregroundStyle(.white).labelStyle(.titleAndIcon)
                    .padding(.horizontal, 10).frame(height: 24)
                    .background(Capsule().fill(LinearGradient(colors: [Color(hex: 0xFF7A6E), Color(hex: 0xFF5A4E)], startPoint: .leading, endPoint: .trailing)))
                    .offset(x: 18, y: -12)
            }
        }
        .accessibilityElement(children: .contain)
    }

    // Название, значок, цена и статус.
    private var head: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: pro ? "crown.fill" : "storefront.fill")
                .font(.system(size: 18, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(pro ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xFF7A6E), Color(hex: 0xFF5A4E)], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(T.grad)))
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.on(19, .heavy)).foregroundStyle(T.text)
                price
            }
            Spacer(minLength: 6)
            if active { status }   // «Не подключён» в карточке не пишем — тесно у цены (свайп-карточки уже́)
        }
    }

    @ViewBuilder private var price: some View {
        if let m = hub.prices?.month(plan) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(Fmt.number(m)) ₽").font(.on(16, .bold)).foregroundStyle(T.text).fixedSize()
                Text("в месяц").font(.on(13)).foregroundStyle(T.muted).fixedSize()
            }
            if let y = hub.prices?.yearMonthly(plan), y < m {
                Text("\(Fmt.number(y)) ₽ в месяц при оплате за год").font(.on(12.5)).foregroundStyle(T.muted)
            }
        }
    }

    private var status: some View {
        let on = active
        return Text(on ? (hub.plan?.trial == true ? "Пробный" : "Активен") : "Не подключён")
            .font(.on(12, .bold))
            .foregroundStyle(on ? T.good : T.muted)
            .padding(.horizontal, 10).frame(height: 26)
            .background(Capsule().fill(on ? T.goodSoft : T.surface))
            .fixedSize()
    }

    // Подключён: до какого числа, автопродление и управление магазином. Кнопок оплаты нет.
    private var manage: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let p = hub.plan {
                let days = max(0, Int(ceil((p.until / 1000 - Date().timeIntervalSince1970) / 86400)))
                Label {
                    Text("Тариф активен до \(Fmt.day(p.until)) · \(days) \(Fmt.plural(days, "день", "дня", "дней"))")
                        .font(.on(13.5, .semibold)).foregroundStyle(T.text)
                } icon: { Image(systemName: "checkmark.seal.fill").foregroundStyle(T.good) }
                if let a = hub.auto, a.on, let sum = a.amount {
                    Label {
                        Text("Автопродление: \(Fmt.number(sum)) ₽ \(Fmt.day(a.next ?? p.until)) · \(a.method ?? "")").font(.on(13)).foregroundStyle(T.text2)
                    } icon: { Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(T.good) }
                }
            }
            HStack(spacing: 8) { manageButtons }
        }
        .padding(.top, 18)
    }

    @ViewBuilder private var manageButtons: some View {
        manageButton("Витрина", "pencil", .shop)
        manageButton("Статистика", "chart.bar", .stats)
        manageButton("Продвижение", "megaphone", .promo)
    }

    private func manageButton(_ title: String, _ icon: String, _ to: BizSection) -> some View {
        // Три плитки в ряд: значок над подписью — помещается и на iPhone SE.
        Button { Haptic.tap(); nav.push(.business(to)) } label: {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 17, weight: .semibold))
                Text(title).font(.on(13, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(T.accent)
            .frame(maxWidth: .infinity).frame(height: 64)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.accentSoft))
        }
        .buttonStyle(CardPress())
        .accessibilityLabel(to == .shop ? "Редактировать витрину" : title)
    }
}


/// Тарифы свайпом: «Магазин», затем «Магазин Про» (от дешёвого к дорогому); соседняя карточка выглядывает справа,
/// под карточками — точки и подсказка. Подключённый тариф открывается первым.
struct TariffCarousel: View {
    let hub: BizHub
    @State private var page: String?

    var body: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                // HStack, а не LazyHStack: высота — по самой высокой карточке, «Про» не обрезается снизу; обе карточки одной высоты
                HStack(alignment: .top, spacing: 12) {
                    ForEach(["shop", "pro"], id: \.self) { key in
                        TariffCard(plan: key, hub: hub)
                            .containerRelativeFrame(.horizontal) { w, _ in w * 0.86 }
                            .id(key)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .scrollTargetLayout()
                .padding(.top, 14).padding(.bottom, 16)
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $page)
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .padding(.horizontal, -20)
            HStack(spacing: 6) {
                ForEach(["shop", "pro"], id: \.self) { key in
                    Capsule().fill((page ?? "shop") == key ? T.accentFill : T.surface2).frame(width: (page ?? "shop") == key ? 22 : 8, height: 8)
                }
                Text((page ?? "shop") == "pro" ? "Свайп вправо — «Магазин»" : "Свайп влево — «Магазин Про»")
                    .font(.on(12.5)).foregroundStyle(T.muted).padding(.leading, 6)
            }
            .animation(.snappy, value: page)
            .accessibilityHidden(true)
        }
        .onAppear { if page == nil { page = hub.plan?.id ?? "shop" } }
    }
}

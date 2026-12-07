import SwiftUI

// Тарифы «Магазин» и «Магазин Про» в приложении — только для информации (решение владельца 6 декабря, вариант 1).
// В приложении тариф не продаётся и ничто не ведёт к оплате: ни кнопки «Оплатить», ни формы ЮKassa, ни ссылки на сайт
// у тарифа (правило App Store 3.1.1). Карточка: что даёт тариф, цена, статус. Подключён — срок и управление магазином.
// Под карточками — одна строка без ссылки: где подключают тариф (BizHubView).

/// Цены тарифов с сервера (/api/my/business → prices): месяцы → рубли.
struct BizPrices: Decodable {
    let shop: [String: Double]?
    let pro: [String: Double]?
    let proDiscount: Double?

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

    private var perks: [(String, String)] {
        let d = hub.prices?.proDiscount.map { Int($0) } ?? 30
        return pro
            ? [("checkmark.circle.fill", "Всё, что есть в «Магазине»"),
               ("pin.fill", "До 3 закреплённых объявлений в начале витрины"),
               ("percent", "Скидка \(d)% на продвижение объявлений")]
            : [("storefront.fill", "Витрина с обложкой, описанием и часами работы"),
               ("bag.fill", "Значок «Магазин» у имени и в объявлениях"),
               ("chart.bar.fill", "Статистика по всем объявлениям и выгрузка в Excel")]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            head
            VStack(alignment: .leading, spacing: 11) {
                ForEach(perks, id: \.1) { icon, text in
                    HStack(alignment: .top, spacing: 11) {
                        Image(systemName: icon).font(.system(size: 13, weight: .bold)).foregroundStyle(T.accent)
                            .frame(width: 26, height: 26).background(Circle().fill(T.accentSoft))
                        Text(text).font(.on(14.5, .medium)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 3)
                    }
                }
            }
            .padding(.top, 16)
            if active { manage }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.card))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(active ? T.accentFill : T.line, lineWidth: active ? 2 : 1))
        .shadow(color: Color(hex: 0x101828).opacity(active ? 0.08 : 0.04), radius: 14, y: 6)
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
            status
        }
    }

    @ViewBuilder private var price: some View {
        if let m = hub.prices?.month(plan) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(Fmt.number(m)) ₽").font(.on(16, .bold)).foregroundStyle(T.text)
                Text("в месяц").font(.on(13)).foregroundStyle(T.muted)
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

    // Подключён: до какого числа и управление магазином. Кнопок оплаты нет.
    private var manage: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let p = hub.plan {
                let days = max(0, Int(ceil((p.until / 1000 - Date().timeIntervalSince1970) / 86400)))
                Label {
                    Text("Тариф активен до \(Fmt.day(p.until)) · \(days) \(Fmt.plural(days, "день", "дня", "дней"))")
                        .font(.on(13.5, .semibold)).foregroundStyle(T.text)
                } icon: { Image(systemName: "checkmark.seal.fill").foregroundStyle(T.good) }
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

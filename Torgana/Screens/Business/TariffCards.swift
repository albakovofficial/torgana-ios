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
    /// Карточка сейчас на экране (свайп) — плитки «есть в Про» падают на место.
    var shown = true
    @EnvironmentObject private var nav: Nav
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dropped = false

    private static let grid = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
    private var pro: Bool { plan == "pro" }
    private var active: Bool { hub.plan?.id == plan }
    private var name: String { pro ? "Магазин Про" : "Магазин" }

    private var budget: Int { Int(hub.prices?.proBudget ?? 500) }
    /// Плитки тарифа: значок, текст, цвета объёмного значка (Icon3D), новое ли.
    private var tiles: [TariffTile] {
        let d = hub.prices?.proDiscount.map { Int($0) } ?? 30
        return pro
            ? [TariffTile("person.2", "Сотрудники: до 3 человек в чатах", (0xB79CFF, 0x7C3AED), true)]
              + (budget > 0 ? [TariffTile("wallet.bifold", "\(Fmt.number(budget)) ₽ на продвижение в месяц", (0xFFC45C, 0xFF7A1A), true)] : [])
              + [TariffTile("moon", "Автоответ, пока магазин закрыт", (0x8F9BFF, 0x4338CA), true),
                 TariffTile("chart.line.uptrend.xyaxis", "Путь покупателя до чата и сделки", (0xFF9C8F, 0xF0453A), true),
                 TariffTile("pin", "До 3 закреплённых на витрине", (0x5FE39A, 0x14A34A)),
                 TariffTile("percent", "Скидка \(d)% на рекламу над поиском", (0x5EE0CF, 0x0E9F8E))]
            : [TariffTile("storefront", "Витрина: обложка, часы, адрес", (0x6AA8FF, 0x2F5BFF)),
               TariffTile("bag", "Значок «Магазин» у имени", (0xFFB36B, 0xF2711C)),
               TariffTile("chart.bar", "Статистика и выгрузка в Excel", (0x5FE39A, 0x14A34A)),
               TariffTile("text.bubble", "До 30 шаблонов ответов", (0xB79CFF, 0x7C3AED))]
    }
    /// Что есть только в «Про» — серые плитки с замком внизу карточки «Магазина»; падают, когда карточка открыта.
    private var proOnly: [TariffTile] {
        [TariffTile("person.2", "Сотрудники в чатах", (0, 0))]
        + (budget > 0 ? [TariffTile("wallet.bifold", "\(Fmt.number(budget)) ₽ на продвижение", (0, 0))] : [])
        + [TariffTile("moon", "Автоответ, пока закрыто", (0, 0)), TariffTile("chart.line.uptrend.xyaxis", "Путь покупателя", (0, 0))]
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
            if pro {
                Label("Всё, что есть в «Магазине»", systemImage: "checkmark.circle.fill")
                    .font(.on(14, .semibold)).foregroundStyle(T.text).padding(.top, 16)
            }
            LazyVGrid(columns: Self.grid, spacing: 10) {
                ForEach(tiles) { TileView(tile: $0) }
            }
            .padding(.top, 14)
            if !pro && !active {
                Text("ЕСТЬ В «МАГАЗИН ПРО»").font(.on(11.5, .semibold)).kerning(0.5).foregroundStyle(T.muted).padding(.top, 18)
                LazyVGrid(columns: Self.grid, spacing: 10) {
                    ForEach(Array(proOnly.enumerated()), id: \.element.id) { n, t in
                        TileView(tile: t, locked: true)
                            .rotation3DEffect(.degrees(dropped ? 0 : -70), axis: (1, 0, 0), anchor: .top, perspective: 0.6)
                            .offset(y: dropped ? 0 : -26)
                            .opacity(dropped ? 1 : 0)
                            .animation(.spring(response: 0.7, dampingFraction: 0.62).delay(dropped ? 0.12 + Double(n) * 0.11 : 0), value: dropped)
                    }
                }
                .padding(.top, 10)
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
        .onAppear { dropped = shown || reduceMotion }
        .onChange(of: shown) { _, on in dropped = on || reduceMotion }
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
                        TariffCard(plan: key, hub: hub, shown: (page ?? "shop") == key)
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

/// Плитка тарифа: объёмный значок и подпись; «Новое» — оранжевая точка-метка.
struct TariffTile: Identifiable {
    let symbol: String
    let text: String
    let colors: (UInt32, UInt32)
    var isNew = false
    var id: String { text }
    init(_ symbol: String, _ text: String, _ colors: (UInt32, UInt32), _ isNew: Bool = false) {
        self.symbol = symbol; self.text = text; self.colors = colors; self.isNew = isNew
    }
}

private struct TileView: View {
    let tile: TariffTile
    var locked = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                Icon3D(symbol: tile.symbol, colors: tile.colors, size: 38, locked: locked)
                Spacer(minLength: 4)
                if tile.isNew { Text("Новое").font(.on(11, .bold)).foregroundStyle(T.hot) }
            }
            Text(tile.text).font(.on(13.5, .semibold)).foregroundStyle(locked ? T.muted : T.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.surface))
        .accessibilityElement(children: .combine)
    }
}

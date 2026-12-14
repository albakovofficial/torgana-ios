import SwiftUI

// Тарифы «Магазин» и «Магазин Про» в приложении — только для информации (решение владельца 6 декабря, вариант 1).
// 1.93.0 (видео владельца «Pro features fall off»): одна карточка с переключателем «Магазин | Магазин Про».
// 1.94.0 (как на сайте): понятно, что в каком тарифе — «для кого», плитки «Что входит» (есть в обоих) и раздел
// «Только в «Магазин Про»» со светлыми плашками; «Про» — коралловый цвет логотипа. На «Магазин» плашки падают в
// стопку под карточкой, а раздел «Про» сворачивается (TariffFall); «Магазин Про» или нажатие плашки — всё обратно.
// Под карточкой — «Сравнить все тарифы» (TariffCompare).
// В приложении тариф не продаётся и ничто не ведёт к оплате: ни кнопки «Оплатить», ни формы ЮKassa, ни ссылки на сайт
// у тарифа (правило App Store 3.1.1). Подключён — срок и управление магазином. Где подключают — строка в BizHubView.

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

/// Плитка или плашка тарифа: значок как в меню (ToneTile) и подпись.
private struct TariffItem: Identifiable {
    let title: String
    var sub = ""
    let icon: String
    let tone: Tone
    var id: String { title }
}

/// Цвет «Про» — коралловый из логотипа.
enum ProTint {
    static let text = Color.dyn(0xE8473B, 0xFF7B70)
    static let soft = Color.dyn(0xFFECEA, 0x3A2224)
}

struct TariffSwitch: View {
    let hub: BizHub
    @EnvironmentObject private var nav: Nav
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var key = "pro"
    @State private var switchedAt = Date.distantPast
    @State private var from: [ChipPose] = []
    @State private var fromSection: CGFloat = 0
    @State private var moving = false
    @State private var grown = false
    @State private var rows: CGRect = .zero          // места плашек в разделе «Про» (в развёрнутом виде)
    @State private var proTop: CGFloat = 0
    @State private var proBottom: CGFloat = 0
    @State private var footTop: CGFloat = 0
    @State private var gap: CGFloat = 0              // от низа раздела «Про» до подложки — меряется, пока ничего не движется

    private static let names = ["shop": "Магазин", "pro": "Магазин Про"]
    private static let pill = Color.dyn(0xFFFFFF, 0x272D3E)
    private static let who = ["shop": "Для тех, кто продаёт постоянно", "pro": "Для магазина с командой и рекламой"]

    private let base = [TariffItem(title: "Витрина", sub: "обложка, часы, адрес", icon: "storefront.fill", tone: .blue),
                        TariffItem(title: "Значок «Магазин»", sub: "у вашего имени", icon: "checkmark.seal.fill", tone: .teal),
                        TariffItem(title: "Статистика", sub: "и выгрузка в Excel", icon: "chart.bar.fill", tone: .green),
                        TariffItem(title: "30 шаблонов", sub: "ответов в чате", icon: "arrowshape.turn.up.left.fill", tone: .purple)]
    private var pro: [TariffItem] {
        let budget = Int(hub.prices?.proBudget ?? 0), off = Int(hub.prices?.proDiscount ?? 0)
        let promo = [budget > 0 ? "\(Fmt.number(budget)) ₽/мес" : "", off > 0 ? "−\(off)%" : ""].filter { !$0.isEmpty }.joined(separator: " и ")
        return [TariffItem(title: "3 сотрудника в чатах", icon: "person.2.fill", tone: .purple)]
            + (promo.isEmpty ? [] : [TariffItem(title: "\(promo) на рекламу", icon: "wallet.bifold.fill", tone: .yellow)])
            + [TariffItem(title: "Путь покупателя до сделки", icon: "chart.line.uptrend.xyaxis", tone: .blue),
               TariffItem(title: "Автоответ, когда закрыто", icon: "moon.fill", tone: .teal),
               TariffItem(title: "3 закреплённых на витрине", icon: "pin.fill", tone: .green)]
    }
    private static let saleItem = TariffItem(title: "Скидки на товары", sub: "ставите сами — на любой товар и срок", icon: "percent", tone: .red)

    private func baseTile(_ b: TariffItem) -> some View {
        HStack(spacing: 10) {
            ToneTile(icon: b.icon, tone: b.tone, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(b.title).font(.on(13.5, .bold)).foregroundStyle(T.text)
                Text(b.sub).font(.on(12)).foregroundStyle(T.muted)
            }
            .lineLimit(2).minimumScaleFactor(0.85)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).padding(.vertical, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.surface))
        .accessibilityElement(children: .combine)
    }

    private var active: String? { hub.plan?.id }
    private var full: CGFloat { max(0, rows.maxY - proTop) }

    var body: some View {
        VStack(spacing: 12) {
            TimelineView(.animation(minimumInterval: nil, paused: !moving)) { ctx in
                let sc = scene(ctx.date)
                VStack(spacing: 10) {
                    card(sc)
                    foot
                }
                .coordinateSpace(.named("tf"))
                .overlay(alignment: .topLeading) { chips(sc.frames) }
            }
            TariffCompare(prices: hub.prices, key: key)
        }
        .onAppear { key = active ?? "pro"; grown = key != "pro" }
    }

    // MARK: карточка

    private func card(_ sc: Scene) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            segment
            if let m = hub.prices?.month(key) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(Fmt.number(m)) ₽").font(.on(44, .heavy)).kerning(-2).foregroundStyle(T.text)
                        .contentTransition(.numericText(value: Double(m))).animation(.snappy, value: key)
                    Text("/ мес").font(.on(16)).foregroundStyle(T.muted)
                }
                .padding(.horizontal, 6)
            }
            Text(Self.who[key] ?? "").font(.on(14)).foregroundStyle(T.text2).padding(.horizontal, 6).padding(.top, -8)
            label(key == "pro" ? "Всё, что в «Магазине»" : "Что входит", color: T.muted)
            VStack(spacing: 6) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                    ForEach(base) { b in baseTile(b) }
                }
                baseTile(Self.saleItem)   // 1.95.0: «Скидки на товары» — во всю ширину
            }
            proSection(sc)
            if active == key { manage }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(T.card))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(T.line, lineWidth: 1))
        .shadow(color: Color(hex: 0x101318).opacity(0.06), radius: 15, y: 10)
    }

    private func label(_ text: String, color: Color, crown: Bool = false) -> some View {
        HStack(spacing: 6) {
            if crown { Image(systemName: "crown.fill").font(.system(size: 11, weight: .bold)) }
            Text(text.uppercased()).font(.on(11.5, .bold)).kerning(0.6).lineLimit(1)
            Rectangle().fill(T.line).frame(height: 1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 6)
    }

    // Раздел «Только в «Магазин Про»»: места плашек; на «Магазине» свёрнут.
    private func proSection(_ sc: Scene) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            label("Только в «Магазин Про»", color: ProTint.text, crown: true)
            VStack(spacing: TariffFall.rowGap) {
                ForEach(Array(pro.indices), id: \.self) { i in
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(T.faint.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .frame(height: TariffFall.chipHeight)
                        .opacity(sc.frames.indices.contains(i) && emptyShown(sc.frames[i]) ? 1 : 0)
                }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("tf")) } action: { rows = $0 }
        }
        .frame(height: sc.section, alignment: .top)
        .clipped()
        .opacity(full > 0 ? Double((sc.section ?? full) / full) : 1)
        .accessibilityHidden(true)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("tf")) } action: { r in
            proTop = r.minY; proBottom = r.maxY
            if !moving { gap = footTop - proBottom }
        }
    }

    private var segment: some View {
        HStack(spacing: 0) {
            ForEach(["shop", "pro"], id: \.self) { k in
                Button { select(k) } label: {
                    HStack(spacing: 6) {
                        if k == "pro" { Image(systemName: "crown.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(ProTint.text) }
                        Text(Self.names[k] ?? k).font(.on(14.5, .semibold)).foregroundStyle(key == k ? T.text : T.muted)
                        if active == k { Text("ваш").font(.on(11, .bold)).foregroundStyle(T.good) }
                    }
                    .frame(maxWidth: .infinity).frame(height: 42).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(key == k ? .isSelected : [])
            }
        }
        .padding(4)
        .background {
            GeometryReader { g in
                let w = (g.size.width - 8) / 2
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Self.pill)
                    .shadow(color: Color(hex: 0x101318).opacity(0.08), radius: 4, y: 2)
                    .frame(width: w, height: g.size.height - 8)
                    .offset(x: 4 + (key == "pro" ? w : 0), y: 4)
                    .animation(.timingCurve(0.3, 0.8, 0.3, 1, duration: 0.34), value: key)
            }
        }
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.surface))
    }

    // Подложка под карточкой: условия оплаты; на «Магазине» — место для стопки и подпись.
    private var foot: some View {
        let note = grown ? "Это есть только в «Магазин Про». Нажмите любую — переключим." : footText
        return VStack(spacing: 0) {
            Color.clear.frame(height: grown ? TariffFall.stackHeight(pro.count) : 0)
            Text(note).font(.on(13.5)).foregroundStyle(T.muted).multilineTextAlignment(.center)
                .padding(.horizontal, 16).padding(.vertical, 14).frame(maxWidth: .infinity)
                .id(note).transition(.opacity)
        }
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.surface))
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("tf")).minY } action: { y in
            footTop = y
            if !moving { gap = footTop - proBottom }
        }
    }

    private var footText: String {
        if let p = hub.plan, p.id == key { return "Ваш тариф\(p.trial == true ? ", бесплатный период" : "") — до \(Fmt.day(p.until))" }
        if let m = hub.prices?.month(key), let y = hub.prices?.yearMonthly(key), y < m { return "\(Fmt.number(y)) ₽ в месяц при оплате за год" }
        return "Оплата за месяц"
    }

    // MARK: плашки «Про»

    private func chips(_ frames: [TariffFall.Frame]) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(pro.enumerated()), id: \.offset) { i, item in
                if frames.indices.contains(i), rows.width > 0 {
                    let f = frames[i]
                    Button { if key != "pro" { select("pro") } } label: { chip(item, ghost: ghost(f)) }
                        .buttonStyle(.plain)
                        .allowsHitTesting(key != "pro")
                        .rotationEffect(.degrees(f.pose.r))
                        .offset(x: f.pose.x, y: f.pose.y)
                        .zIndex(Double(i))
                        .accessibilityLabel("\(item.title) — есть в «Магазин Про»")
                        .accessibilityHint(key == "pro" ? "" : "Переключить на «Магазин Про»")
                }
            }
        }
    }

    /// В стопке на «Магазине» плашка «призрачная» (выбор владельца 14.12): пунктир, серый значок — этого в тарифе нет.
    /// Сереет, когда ложится в стопку; цвет возвращается, как только взлетает.
    private func ghost(_ f: TariffFall.Frame) -> Bool { key == "pro" ? !f.started : f.landed }

    private func chip(_ item: TariffItem, ghost: Bool) -> some View {
        HStack(spacing: 10) {
            ToneTile(icon: item.icon, tone: item.tone, size: 28)
                .grayscale(ghost ? 1 : 0).opacity(ghost ? 0.4 : 1)
            Text(item.title).font(.on(14.5, ghost ? .medium : .semibold)).foregroundStyle(ghost ? T.faint : T.text)
                .lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Text("Про").font(.on(11, .bold)).foregroundStyle(ProTint.text).padding(.horizontal, 7).frame(height: 20)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(ProTint.soft))
        }
        .padding(.horizontal, 8)
        .frame(width: rows.width, height: TariffFall.chipHeight, alignment: .leading)
        // фон «призрачной» — как у подложки: плашки внахлёст не просвечивают друг через друга
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(ghost ? T.surface : Self.pill))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(ghost ? T.faint.opacity(0.6) : T.line, style: StrokeStyle(lineWidth: ghost ? 1.5 : 1, dash: ghost ? [5, 4] : []))
        }
        .shadow(color: Color(hex: 0x101318).opacity(ghost ? 0 : 0.09), radius: 8, y: 6)
        .animation(.easeOut(duration: 0.3), value: ghost)
    }

    // MARK: движение

    /// Кадр: где плашки и какой высоты раздел «Про» (nil — своей, раздел раскрыт и ничего не движется).
    private struct Scene { var frames: [TariffFall.Frame]; var section: CGFloat? }

    private func home(_ i: Int) -> ChipPose {
        ChipPose(x: rows.minX, y: rows.minY + CGFloat(i) * (TariffFall.chipHeight + TariffFall.rowGap), r: 0)
    }

    private func scene(_ date: Date) -> Scene {
        let n = pro.count
        let t = date.timeIntervalSince(switchedAt)
        let falling = key != "pro"
        let animating = from.count == n && t < 3 && full > 0
        let h: CGFloat? = animating ? TariffFall.section(full: full, from: fromSection, falling: falling, at: t) : (falling ? 0 : nil)
        let foot = proTop + (h ?? full) + gap
        let frames = (0..<n).map { i -> TariffFall.Frame in
            let to = falling ? TariffFall.slot(i, of: n, homeX: rows.minX, foot: foot) : home(i)
            guard animating else { return TariffFall.Frame(pose: to, started: true, landed: true) }
            if falling { return TariffFall.fall(i, from: from[i], to: to, at: t) }
            // Плашка ждёт своей очереди в стопке — едет вместе с ней: подложка опускается, пока раскрывается раздел «Про».
            guard fromSection < 1 else { return TariffFall.rise(i, of: n, from: from[i], to: to, at: t) }
            let footAt = { (tt: Double) -> CGFloat in proTop + TariffFall.section(full: full, from: fromSection, falling: false, at: tt) + gap }
            let t0 = TariffFall.riseStart(i, of: n)
            if t < t0 { return TariffFall.Frame(pose: TariffFall.slot(i, of: n, homeX: rows.minX, foot: footAt(t)), started: false, landed: false) }
            return TariffFall.rise(i, of: n, from: TariffFall.slot(i, of: n, homeX: rows.minX, foot: footAt(t0)), to: to, at: t)
        }
        return Scene(frames: frames, section: h)
    }

    /// Пустое место плашки в разделе «Про» видно, пока плашки на нём нет.
    private func emptyShown(_ f: TariffFall.Frame) -> Bool { key == "pro" ? !f.landed : f.started }

    private func select(_ k: String) {
        guard k != key else { return }
        Haptic.tap()
        let now = Date()
        let sc = scene(now)
        from = sc.frames.map(\.pose)
        fromSection = sc.section ?? full
        switchedAt = reduceMotion ? .distantPast : now
        key = k
        if k == "pro" {
            withAnimation(.timingCurve(0.3, 0.7, 0.3, 1, duration: 0.45).delay(reduceMotion ? 0 : TariffFall.footShrinkDelay(pro.count))) { grown = false }
        } else {
            withAnimation(.timingCurve(0.3, 0.7, 0.3, 1, duration: 0.6).delay(reduceMotion ? 0 : TariffFall.footDelay)) { grown = true }
        }
        guard !reduceMotion else { return }
        moving = true
        let stamp = now
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.6))
            if switchedAt == stamp { moving = false; gap = footTop - proBottom }
        }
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
            HStack(spacing: 8) {
                manageButton("Витрина", "pencil", .shop)
                manageButton("Статистика", "chart.bar", .stats)
                manageButton("Продвижение", "megaphone", .promo)
            }
        }
        .padding(.top, 4)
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

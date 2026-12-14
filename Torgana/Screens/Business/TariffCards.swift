import SwiftUI

// Тарифы «Магазин» и «Магазин Про» в приложении — только для информации (решение владельца 6 декабря, вариант 1).
// 1.93.0 (видео владельца «Pro features fall off», как на сайте 1.93.0): одна карточка с переключателем
// «Магазин | Магазин Про», ценой и шестью строками; строки «Про» — тёмные плашки. На «Магазин» плашки падают в
// стопку под карточкой (TariffFall), под ними видны строки «Магазина»; «Магазин Про» или нажатие плашки — взлетают.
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

/// Строка тарифа: что даёт «Магазин Про» (t) и как это на «Магазине» (b); без b — есть в обоих.
private struct TariffRow: Identifiable {
    let t: String
    var b: String?
    var id: String { t }
}

struct TariffSwitch: View {
    let hub: BizHub
    @EnvironmentObject private var nav: Nav
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var key = "pro"
    @State private var switchedAt = Date.distantPast
    @State private var from: [ChipPose] = []
    @State private var moving = false
    @State private var grown = false
    @State private var list: CGRect = .zero
    @State private var footTop: CGFloat = 0

    private static let names = ["shop": "Магазин", "pro": "Магазин Про"]
    private static let pill = Color.dyn(0xFFFFFF, 0x272D3E)

    private var rows: [TariffRow] {
        let budget = Int(hub.prices?.proBudget ?? 0)
        return [TariffRow(t: "Витрина: обложка, часы, адрес"),
                TariffRow(t: "3 сотрудника в чатах", b: "В чатах — только вы")]
            + (budget > 0 ? [TariffRow(t: "Продвижение на \(Fmt.number(budget)) ₽/мес", b: "Продвижение — отдельно")] : [])
            + [TariffRow(t: "Статистика и выгрузка в Excel"),
               TariffRow(t: "Автоответ, когда закрыто", b: "Без автоответа"),
               TariffRow(t: "Путь покупателя до сделки", b: "Без пути покупателя")]
    }
    /// Номера строк с плашками «Про».
    private var proRows: [Int] { rows.indices.filter { rows[$0].b != nil } }
    private var active: String? { hub.plan?.id }

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !moving)) { ctx in
            let frames = framesAt(ctx.date)
            VStack(spacing: 10) {
                card(frames)
                foot
            }
            .coordinateSpace(.named("tf"))
            .overlay(alignment: .topLeading) { chips(frames) }
        }
        .onAppear { key = active ?? "pro"; grown = key != "pro" }
    }

    // MARK: карточка

    private func card(_ frames: [TariffFall.Frame]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            segment
            if let m = hub.prices?.month(key) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(Fmt.number(m)) ₽").font(.on(44, .heavy)).kerning(-2).foregroundStyle(T.text)
                        .contentTransition(.numericText(value: Double(m)))
                    Text("/ мес").font(.on(16)).foregroundStyle(T.muted)
                }
                .padding(.horizontal, 6)
            }
            VStack(spacing: TariffFall.rowGap) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { k, r in
                    if r.b != nil, let i = proRows.firstIndex(of: k) {
                        let f = frames.indices.contains(i) ? frames[i] : nil
                        rowView(r.b ?? "", lose: true).opacity(dimShown(f) ? 1 : 0)
                    } else {
                        rowView(r.t, lose: false)
                    }
                }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("tf")) } action: { list = $0 }
            if active == key { manage }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(T.card))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(T.line, lineWidth: 1))
        .shadow(color: Color(hex: 0x101318).opacity(0.06), radius: 15, y: 10)
    }

    private var segment: some View {
        HStack(spacing: 0) {
            ForEach(["shop", "pro"], id: \.self) { k in
                Button { select(k) } label: {
                    HStack(spacing: 6) {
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
            }
        }
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.surface))
    }

    private func rowView(_ text: String, lose: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: lose ? "minus.circle" : "checkmark.circle").font(.system(size: 17, weight: .regular))
                .foregroundStyle(lose ? T.faint : T.good)
            Text(text).font(.on(14.5)).foregroundStyle(lose ? T.muted : T.text).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(height: TariffFall.chipHeight)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(lose ? T.surface : .clear))
    }

    // Подложка под карточкой: условия оплаты; на «Магазине» — место для стопки и подпись.
    private var foot: some View {
        let n = proRows.count
        let note = grown
            ? "\(n) \(Fmt.plural(n, "возможность «Про» осталась", "возможности «Про» остались", "возможностей «Про» остались")) внизу. Нажмите любую — вернём «Про»."
            : footText
        return VStack(spacing: 0) {
            Color.clear.frame(height: grown ? TariffFall.stackHeight(n) : 0)
            Text(note).font(.on(13.5)).foregroundStyle(T.muted).multilineTextAlignment(.center)
                .padding(.horizontal, 16).padding(.vertical, 14).frame(maxWidth: .infinity)
                .id(note).transition(.opacity)
        }
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.surface))
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("tf")).minY } action: { footTop = $0 }
    }

    private var footText: String {
        if let p = hub.plan, p.id == key { return "Ваш тариф\(p.trial == true ? ", бесплатный период" : "") — до \(Fmt.day(p.until))" }
        if let m = hub.prices?.month(key), let y = hub.prices?.yearMonthly(key), y < m { return "\(Fmt.number(y)) ₽ в месяц при оплате за год" }
        return "Оплата за месяц"
    }

    // MARK: плашки «Про»

    private func chips(_ frames: [TariffFall.Frame]) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(proRows.enumerated()), id: \.offset) { i, k in
                if frames.indices.contains(i), list.width > 0 {
                    let f = frames[i]
                    let out = key == "pro" ? !f.landed : f.landed
                    Button { if key != "pro" { select("pro") } } label: { chip(rows[k].t, plus: out) }
                        .buttonStyle(.plain)
                        .allowsHitTesting(key != "pro")
                        .rotationEffect(.degrees(f.pose.r))
                        .offset(x: f.pose.x, y: f.pose.y)
                        .zIndex(Double(i))
                        .accessibilityLabel("\(rows[k].t) — есть в «Магазин Про»")
                        .accessibilityHint(key == "pro" ? "" : "Вернуть «Магазин Про»")
                }
            }
        }
    }

    private func chip(_ text: String, plus: Bool) -> some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(T.onInk).frame(width: 18, height: 18)
                Image(systemName: plus ? "plus" : "checkmark").font(.system(size: 9.5, weight: .heavy)).foregroundStyle(T.ink)
                    .contentTransition(.symbolEffect(.replace))
            }
            Text(text).font(.on(14.5, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Text("Про").font(.on(11, .semibold)).padding(.horizontal, 7).frame(height: 20)
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(T.onInk.opacity(0.28), lineWidth: 1))
                .opacity(0.85)
        }
        .foregroundStyle(T.onInk)
        .padding(.leading, 12).padding(.trailing, 8)
        .frame(width: list.width, height: TariffFall.chipHeight, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(T.ink))
        .shadow(color: .black.opacity(0.12), radius: 7, y: 6)
    }

    // MARK: движение

    private func home(_ i: Int) -> ChipPose {
        ChipPose(x: list.minX, y: list.minY + CGFloat(proRows[i]) * (TariffFall.chipHeight + TariffFall.rowGap), r: 0)
    }
    private func target(_ i: Int) -> ChipPose {
        key == "pro" ? home(i) : TariffFall.slot(i, of: proRows.count, homeX: list.minX, foot: footTop)
    }

    /// Кадры всех плашек на момент date; без смены (или «Уменьшение движения») — все на местах.
    private func framesAt(_ date: Date) -> [TariffFall.Frame] {
        let n = proRows.count
        let t = date.timeIntervalSince(switchedAt)
        return (0..<n).map { i in
            let to = target(i)
            guard from.count == n, t < 3 else { return TariffFall.Frame(pose: to, started: true, landed: true) }
            return key == "pro" ? TariffFall.rise(i, of: n, from: from[i], to: to, at: t) : TariffFall.fall(i, from: from[i], to: to, at: t)
        }
    }

    /// Строка «Магазина» под плашкой видна, пока плашки нет на месте.
    private func dimShown(_ f: TariffFall.Frame?) -> Bool {
        guard let f else { return key != "pro" }
        return key == "pro" ? !f.landed : f.started
    }

    private func select(_ k: String) {
        guard k != key else { return }
        Haptic.tap()
        let now = Date()
        from = framesAt(now).map(\.pose)
        switchedAt = reduceMotion ? .distantPast : now
        withAnimation(.timingCurve(0.3, 0.8, 0.3, 1, duration: 0.34)) { key = k }
        if k == "pro" {
            withAnimation(.timingCurve(0.3, 0.7, 0.3, 1, duration: 0.45)) { grown = false }
        } else {
            withAnimation(.timingCurve(0.3, 0.7, 0.3, 1, duration: 0.5).delay(reduceMotion ? 0 : TariffFall.footDelay)) { grown = true }
        }
        guard !reduceMotion else { return }
        moving = true
        let stamp = now
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.6))
            if switchedAt == stamp { moving = false }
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

import SwiftUI

// Части статистики — общие для статистики объявления и магазина (как .st-* и .t-pill сайта).

extension T {
    /// Столбики графика и полоса «Откуда переходили» (--c-c3cef2).
    static let barSoft = Color.dyn(0xC3CEF2, 0x3A4A80)
    /// Точка «добавляли в избранное» над столбиком.
    static let favDot = Color(hex: 0xE39A00)
    /// Тёплые подсказки (.st-tip, .pf-attn): текст и значок на --warn-soft.
    static let warnInk = Color.dyn(0x5C3D00, 0xF4D08A)
    static let warnIcon = Color.dyn(0x8A5A00, 0xF0C36B)
}

/// Стрелка вверх (зелёная), вниз (красная) или вправо (без изменений) и процент к прошлому периоду.
struct TrendBadge: View {
    let now: Int
    let was: Int

    private var tone: RowStatus.Tone { now == was ? .off : now > was ? .ok : .bad }
    private var icon: String { now == was ? "arrow.right" : now > was ? "arrow.up" : "arrow.down" }
    private var label: String {
        if now == was { return "0%" }
        guard was > 0 else { return "новое" }
        let pct = (Double(now) - Double(was)) / Double(was) * 100
        return "\(abs(Int(pct.rounded())))%"
    }

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: icon).font(.system(size: 11, weight: .heavy))
            Text(label).font(.on(12.5, .heavy))
        }
        .foregroundStyle(tone.ink)
        .padding(.leading, 6).padding(.trailing, 8).frame(height: 22)
        .background(Capsule().fill(tone.fill))
        .accessibilityLabel(now == was ? "без изменений" : now > was ? "рост \(label)" : "снижение \(label)")
    }

    /// «за прошлую неделю» — подпись под стрелкой для периода в днях.
    static func past(_ days: Int) -> String {
        [7: "за прошлую неделю", 30: "за прошлые 30 дней", 90: "за прошлые 90 дней"][days] ?? "за прошлые \(days) дн."
    }
}

/// Плитка числа (.st-kpi): подпись, крупное число, сравнение с прошлым периодом и пояснение.
/// accent — главная плитка (голубая); trend — (сейчас, было, дней) или nil, если сравнивать не с чем.
struct KpiTile: View {
    let title: String
    let value: String
    var sub: String? = nil
    var trend: (now: Int, was: Int, days: Int)? = nil
    var accent = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.on(13, .semibold)).foregroundStyle(T.text2).lineLimit(1).minimumScaleFactor(0.85)
            Text(value).font(.on(24, .heavy)).foregroundStyle(T.text).lineLimit(1).minimumScaleFactor(0.6)
            if let t = trend {
                TrendBadge(now: t.now, was: t.was)
                Text("было \(Fmt.number(t.was)) \(TrendBadge.past(t.days))").font(.on(12, .medium)).foregroundStyle(T.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let sub, !sub.isEmpty {
                Text(sub).font(.on(12)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)   // в PairGrid — по высоте ряда
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(accent ? T.accentSoft : T.surface))
        .accessibilityElement(children: .combine)
    }
}

/// Полоса доли (.st-track): серая дорожка и синяя (или тёмная) заливка.
struct StatTrack: View {
    let fraction: Double
    var dark = false

    var body: some View {
        GeometryReader { g in
            Capsule().fill(T.sunken)
                .overlay(alignment: .leading) {
                    Capsule().fill(dark ? T.ink : T.accentFill)
                        .frame(width: g.size.width * min(1, max(0, fraction)))
                }
        }
        .frame(height: dark ? 6 : 10)
        .accessibilityHidden(true)
    }
}

/// Карточка раздела статистики (.st-card): заголовок 18/700 и содержимое.
struct StatCard<Trailing: View, Content: View>: View {
    let title: String
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.on(18, .bold)).foregroundStyle(T.text)
                Spacer(minLength: 8)
                trailing()
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16).padding(.vertical, 18)
        .overlay(RoundedRectangle(cornerRadius: T.rCard, style: .continuous).strokeBorder(T.line, lineWidth: 1))
    }
}

extension StatCard where Trailing == EmptyView {
    init(title: String, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, trailing: { EmptyView() }, content: content)
    }
}

/// Подсказка на тёплом фоне (.st-tip): значок и текст.
struct WarmTip: View {
    var icon = "sparkles"
    let text: Text

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.system(size: 17, weight: .semibold)).foregroundStyle(T.warnIcon)
            text.font(.on(14)).foregroundStyle(T.warnInk).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18).padding(.vertical, 16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.warnSoft))
    }
}

/// Откуда переходили: доли, которые в сумме дают ровно 100, и доля «из показа в переход».
struct StatSources {
    let sources: [String: Int]
    init(_ sources: [String: Int]) { self.sources = sources }

    /// Переходы из выдачи — только с тех страниц, где считаются показы.
    var fromList: Int { ["search", "home", "category", "ad"].reduce(0) { $0 + (sources[$1] ?? 0) } }
    func ctr(of impressions: Int) -> Double? { impressions > 0 ? min(100, Double(fromList) / Double(impressions) * 100) : nil }

    /// 12,5 → «12,5», 12,0 → «12».
    static func pct(_ x: Double) -> String {
        String(format: "%.1f", (x * 10).rounded() / 10).replacingOccurrences(of: ".", with: ",").replacingOccurrences(of: ",0", with: "")
    }

    struct Row { let key: String; let icon: String; let label: String; let share: Int }
    private static let kinds = [("search", "magnifyingglass", "Поиск"), ("home", "house", "Главная лента"), ("category", "tag", "Категории"),
                                ("ad", "megaphone", "Блок «Реклама»"), ("external", "square.and.arrow.up", "Прямые заходы и ссылки извне"),
                                ("other", "chevron.right", "Другие страницы Торганы")]

    /// Метод наибольшего остатка (как shares() сайта).
    var rows: [Row] {
        guard sources.values.reduce(0, +) > 0 else { return [] }
        let rows = Self.kinds.filter { (sources[$0.0] ?? 0) > 0 || !["other", "ad"].contains($0.0) }
        let vals = rows.map { sources[$0.0] ?? 0 }
        let sum = vals.reduce(0, +)
        let raw = vals.map { sum > 0 ? Double($0) * 100 / Double(sum) : 0 }
        var out = raw.map { Int($0) }
        var rest = 100 - out.reduce(0, +)
        for i in raw.indices.sorted(by: { raw[$0] - Double(out[$0]) > raw[$1] - Double(out[$1]) }) where rest > 0 && vals[i] > 0 {
            out[i] += 1; rest -= 1
        }
        return rows.indices.map { Row(key: rows[$0].0, icon: rows[$0].1, label: rows[$0].2, share: out[$0]) }
    }
}

struct SourcesCard: View {
    let sources: [String: Int]
    var body: some View {
        StatCard(title: "Откуда переходили") {
            let rows = StatSources(sources).rows
            if rows.isEmpty {
                Text("Появится после первых переходов.").font(.on(14)).foregroundStyle(T.muted)
            } else {
                ForEach(rows, id: \.key) { r in
                    HStack(spacing: 12) {
                        Image(systemName: r.icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(T.text)
                            .frame(width: 34, height: 34).background(Circle().fill(T.sunken))
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(r.label).font(.on(14)).foregroundStyle(T.text2)
                                Spacer()
                                Text("\(r.share)%").font(.on(14, .bold)).foregroundStyle(T.text)
                            }
                            StatTrack(fraction: Double(r.share) / 100, dark: true)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

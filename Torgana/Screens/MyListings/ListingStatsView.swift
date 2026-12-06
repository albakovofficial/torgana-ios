import SwiftUI

// Статистика своего объявления (/profile/stats/:id, renderStats сайта): 7 дней, 30 дней или всё время —
// показы, переходы, доля «из показа в переход», избранное; переходы по дням, путь покупателя, источники, подсказка.
struct ListingStatsView: View {
    let id: Int
    @EnvironmentObject private var nav: Nav
    @State private var days = "30"
    @State private var d: ListingStats?
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageCover(title: "Статистика", sub: d?.listing.title, icon: "chart.bar.fill", tone: .teal) {
                    Seg(items: [("7", "7 дней"), ("30", "30 дней"), ("0", "Всё время")], value: $days)
                }
                if let d {
                    content(d)
                } else if let error {
                    LoadFailed(error: error) { await load() }
                } else {
                    LoadingView()
                }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .sitePage()
        .refreshable { await load() }
        .task(id: days) { await load() }
    }

    @ViewBuilder private func content(_ d: ListingStats) -> some View {
        let t = d.totals
        let ctr = d.ctr
        item(d.listing)
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            KpiTile(title: "Показы", value: Fmt.number(t.impressions), sub: "в поиске, ленте и категориях",
                    trend: d.prev.map { (t.impressions, $0.impressions, d.period) }, minHeight: 104)
            KpiTile(title: "Переходы", value: Fmt.number(t.views), sub: "сегодня \(Fmt.number(d.today.views))",
                    trend: d.prev.map { (t.views, $0.views, d.period) }, accent: true, minHeight: 104)
            KpiTile(title: "Из показа в переход", value: ctr.map { "\(Self.pct($0))%" } ?? "—",
                    sub: ctr == nil ? "появится после первых показов" : "доля открывших карточку", minHeight: 104)
            KpiTile(title: "В избранное", value: Fmt.number(t.favs), sub: "сейчас в избранном у \(Fmt.number(d.favNow))",
                    trend: d.prev.map { (t.favs, $0.favs, d.period) }, minHeight: 104)
        }
        StatCard(title: "Переходы по дням") {
            DailyChart(daily: d.daily)
            HStack(spacing: 14) {
                legend(RoundedRectangle(cornerRadius: 3).fill(T.barSoft).frame(width: 10, height: 10), "Переходы")
                legend(Circle().fill(T.favDot).frame(width: 8, height: 8), "Добавляли в избранное")
            }
            if t.views == 0 { Text("За этот период переходов ещё не было.").font(.on(14)).foregroundStyle(T.muted) }
        }
        StatCard(title: "Путь покупателя") {
            step("Показы в поиске, ленте и категориях", t.impressions, t.impressions > 0 ? 1 : 0, nil)
            step("Открыли карточку из выдачи", d.fromList, (ctr ?? 0) / 100, ctr.map { "\(Self.pct($0))% от показов" })
            step("Добавили в избранное", t.favs, t.impressions > 0 ? Double(t.favs) / Double(t.impressions) : 0,
                 t.views > 0 ? "\(Self.pct(min(100, Double(t.favs) / Double(t.views) * 100)))% от переходов" : nil)
        }
        StatCard(title: "Откуда переходили") {
            let rows = d.sourceRows
            if rows.isEmpty {
                Text("Появится после первых переходов.").font(.on(14)).foregroundStyle(T.muted)
            } else {
                ForEach(rows, id: \.key) { r in
                    HStack(spacing: 12) {
                        Image(systemName: r.icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(T.text)
                            .frame(width: 34, height: 34).background(Circle().fill(T.surface))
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
        if let tip = d.tip, !tip.isEmpty { WarmTip(text: Text("Подсказка. ").fontWeight(.bold) + Text(tip)) }
        Text("Показ — карточку увидели в поиске, ленте или категории не меньше секунды. Переход — объявление открыли откуда угодно, в том числе по прямой ссылке; в долю «из показа в переход» идут только переходы из выдачи. Каждый считается один раз в сутки на человека; ваши собственные просмотры, модераторы и роботы не учитываются. Статистику видите только вы. Всего просмотров с публикации — \(Fmt.number(d.listing.viewsAll ?? 0)).")
            .font(.on(13)).foregroundStyle(T.text2).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16).padding(.vertical, 14)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.surface))
    }

    // Объявление: фото, статус, название, цена и «Изменить» / «Открыть» (.st-item).
    private func item(_ l: ListingStats.Item) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                RemoteImage(url: API.shared.media(l.photo)).frame(width: 56, height: 56).background(T.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    StatusTag(tag: l.tag)
                    Text(l.title).font(.on(17, .bold)).foregroundStyle(T.text).lineLimit(2)
                    Text(Fmt.price(l.price, unit: l.priceUnit)).font(.on(15, .heavy)).foregroundStyle(T.text)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                Button("Изменить") { nav.push(.edit(l.id)) }.buttonStyle(TButton(kind: .soft, height: 42))
                Button("Открыть") { nav.push(.listing(l.id)) }.buttonStyle(TButton(kind: .dark, height: 42))
            }
        }
        .padding(12)
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(T.line, lineWidth: 1))
    }

    private func step(_ title: String, _ n: Int, _ fraction: Double, _ sub: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title).font(.on(14)).foregroundStyle(T.text2)
                Spacer(minLength: 4)
                Text(Fmt.number(n)).font(.on(14, .bold)).foregroundStyle(T.text)
            }
            if let sub { Text(sub).font(.on(12)).foregroundStyle(T.muted) }
            // Заметная полоса даже у малых долей (как bar() сайта: не меньше 3 %).
            StatTrack(fraction: n > 0 ? max(0.03, fraction) : 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func legend<S: View>(_ mark: S, _ text: String) -> some View {
        HStack(spacing: 6) { mark; Text(text).font(.on(12)).foregroundStyle(T.text2) }
    }

    static func pct(_ x: Double) -> String { String(format: "%.1f", (x * 10).rounded() / 10).replacingOccurrences(of: ".", with: ",").replacingOccurrences(of: ",0", with: "") }

    private func load() async {
        do { d = try await API.shared.get("/api/my/listings/\(id)/stats", query: ["days": days]); error = nil }
        catch is CancellationError {} catch { if d == nil { self.error = error.userMessage() } else { AppState.shared.fail(error) } }
    }
}

/// Столбики переходов по дням (.st-chart): сегодня — синий, точка — в этот день добавляли в избранное; три подписи дат.
struct DailyChart: View {
    let daily: [ListingStats.Day]

    var body: some View {
        let mx = max(1, daily.map(\.views).max() ?? 1)
        VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: daily.count > 40 ? 1 : 2) {
                ForEach(Array(daily.enumerated()), id: \.offset) { i, x in
                    GeometryReader { g in
                        VStack(spacing: 5) {
                            Spacer(minLength: 0)
                            if x.favs > 0 { Circle().fill(T.favDot).frame(width: 6, height: 6) }
                            UnevenRoundedRectangle(topLeadingRadius: 5, bottomLeadingRadius: 2, bottomTrailingRadius: 2, topTrailingRadius: 5)
                                .fill(i == daily.count - 1 ? T.accentFill : T.barSoft)
                                .frame(height: x.views > 0 ? max(4, (g.size.height - 12) * CGFloat(x.views) / CGFloat(mx)) : 0)
                        }
                    }
                }
            }
            .frame(height: 170)
            .overlay(alignment: .bottom) { T.line.frame(height: 1) }
            HStack {
                ForEach(Self.axis(daily.count), id: \.self) { i in
                    Text(Self.label(daily[i].day)).font(.on(12)).foregroundStyle(T.muted)
                    if i != daily.count - 1 { Spacer() }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Переходы по дням: всего \(daily.map(\.views).reduce(0, +)), больше всего \(mx) в день")
    }

    private static func axis(_ n: Int) -> [Int] { n > 1 ? Array(Set([0, (n - 1) / 2, n - 1])).sorted() : n == 1 ? [0] : [] }

    private static let months = ["янв", "фев", "мар", "апр", "мая", "июн", "июл", "авг", "сен", "окт", "ноя", "дек"]

    /// «2026-12-05» → «5 дек».
    static func label(_ day: String) -> String {
        let p = day.split(separator: "-")
        guard p.count == 3, let d = Int(p[2]), let m = Int(p[1]), (1...12).contains(m) else { return day }
        return "\(d) \(months[m - 1])"
    }
}

// MARK: - Ответ сервера (GET /api/my/listings/:id/stats)

struct ListingStats: Decodable {
    struct Item: Decodable {
        let id: Int
        let title: String
        let price: Int?
        let priceUnit: String?
        let status: String?
        let photo: String?
        let viewsAll: Int?
        var tag: (text: String, tone: TagTone) { (MyStatus(rawValue: status ?? "") ?? .archived).tag }
    }
    struct Sum: Decodable { let impressions: Int; let views: Int; let favs: Int }
    struct Day: Decodable { let day: String; let impressions: Int; let views: Int; let favs: Int }

    let listing: Item
    let period: Int
    let totals: Sum
    let prev: Sum?
    let today: Day
    let daily: [Day]
    let sources: [String: Int]
    let favNow: Int
    let tip: String?

    /// Переходы из выдачи — только с тех страниц, где считаются показы.
    var fromList: Int { ["search", "home", "category", "ad"].reduce(0) { $0 + (sources[$1] ?? 0) } }
    var ctr: Double? { totals.impressions > 0 ? min(100, Double(fromList) / Double(totals.impressions) * 100) : nil }

    struct Source { let key: String; let icon: String; let label: String; let share: Int }
    private static let kinds = [("search", "magnifyingglass", "Поиск"), ("home", "house", "Главная лента"), ("category", "tag", "Категории"),
                                ("ad", "megaphone", "Блок «Реклама»"), ("external", "square.and.arrow.up", "Прямые заходы и ссылки извне"),
                                ("other", "chevron.right", "Другие страницы Торганы")]

    /// Источники с долями, которые в сумме дают ровно 100 (метод наибольшего остатка, как shares() сайта).
    var sourceRows: [Source] {
        let total = sources.values.reduce(0, +)
        guard total > 0 else { return [] }
        let rows = Self.kinds.filter { (sources[$0.0] ?? 0) > 0 || !["other", "ad"].contains($0.0) }
        let vals = rows.map { sources[$0.0] ?? 0 }
        let sum = vals.reduce(0, +)
        let raw = vals.map { sum > 0 ? Double($0) * 100 / Double(sum) : 0 }
        var out = raw.map { Int($0) }
        var rest = 100 - out.reduce(0, +)
        for i in raw.indices.sorted(by: { raw[$0] - Double(out[$0]) > raw[$1] - Double(out[$1]) }) where rest > 0 && vals[i] > 0 {
            out[i] += 1; rest -= 1
        }
        return rows.indices.map { Source(key: rows[$0].0, icon: rows[$0].1, label: rows[$0].2, share: out[$0]) }
    }
}

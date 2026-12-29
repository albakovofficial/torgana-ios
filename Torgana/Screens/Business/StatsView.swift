import SwiftUI

// Статистика магазина (renderShopStats сайта): 7/30/90 дней, показы и переходы, путь покупателя, откуда приходили, объявления, выгрузка.
struct StatsView: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @State private var days = "30"
    @State private var s: ShopStats?
    @State private var exporting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Seg(items: [("7", "7 дней"), ("30", "30 дней"), ("90", "90 дней")], value: $days)
            if let s {
                kpis(s)
                StatCard(title: "Переходы по дням") {
                    DailyChart(daily: s.daily)
                    if s.totals.views == 0 { Text("За этот период переходов ещё не было.").font(.on(14)).foregroundStyle(T.muted) }
                }
                if let f = s.funnel { funnel(f) }
                SourcesCard(sources: s.sources)
                listings(s.listings)
                Button { Task { await export() } } label: {
                    if exporting { ProgressView() } else { Label("Выгрузить в Excel", systemImage: "tablecells") }
                }
                .buttonStyle(TButton(kind: .soft, height: 48)).disabled(exporting)
            } else { LoadingView() }
        }
        .task(id: days) { await load() }
    }

    // 1.1 («Магазин Про»): показы → переходы → чаты → сделки; процент — сколько дошло от предыдущего шага.
    private func funnel(_ f: ShopStats.Funnel) -> some View {
        let steps = [("Увидели в ленте и поиске", f.impressions), ("Открыли объявление", f.views), ("Написали в чат", f.chats), ("Сделки", f.deals)]
        let colors = [Color(hex: 0x9A8CF2), Color(hex: 0x7F6EEA), Color(hex: 0x6A55DE), Color(hex: 0x5640C4)]
        let top = Double(max(1, f.impressions))
        return VStack(alignment: .leading, spacing: 14) {
            Text("Путь покупателя").font(.on(16, .bold)).foregroundStyle(T.text)
            ForEach(Array(steps.enumerated()), id: \.offset) { i, st in
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(st.0).font(.on(13.5)).foregroundStyle(T.text2)
                        Spacer(minLength: 6)
                        if i > 0, steps[i - 1].1 > 0 {
                            Text("\(Int((Double(st.1) / Double(steps[i - 1].1) * 100).rounded()))%").font(.on(12, .bold)).foregroundStyle(T.good)
                        }
                        Text(Fmt.number(st.1)).font(.on(16, .bold)).foregroundStyle(T.text)
                    }
                    GeometryReader { g in
                        Capsule().fill(T.sunken).overlay(alignment: .leading) {
                            Capsule().fill(colors[i]).frame(width: max(6, g.size.width * (Double(st.1) / top).squareRoot()))
                        }
                    }
                    .frame(height: 12)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(radius: 20, padding: 16)
    }

    // Те же четыре числа, что на сайте и в статистике объявления: стрелка и процент — к прошлому такому же периоду.
    private func kpis(_ s: ShopStats) -> some View {
        let ctr = StatSources(s.sources).ctr(of: s.totals.impressions)
        let n = Int(days) ?? 30, active = s.active ?? 0
        return PairGrid(items: [
            KpiTile(title: "Показы", value: Fmt.number(s.totals.impressions), sub: "в поиске, ленте и категориях", trend: (s.totals.impressions, s.prev.impressions, n)),
            KpiTile(title: "Переходы", value: Fmt.number(s.totals.views), sub: "\(active) \(Fmt.plural(active, "активное объявление", "активных объявления", "активных объявлений"))",
                    trend: (s.totals.views, s.prev.views, n), accent: true),
            KpiTile(title: "Из показа в переход", value: ctr.map { "\(StatSources.pct($0))%" } ?? "—", sub: ctr == nil ? "появится после первых показов" : "доля открывших карточку"),
            KpiTile(title: "В избранное", value: Fmt.number(s.totals.favs), sub: "сейчас в избранном у \(Fmt.number(s.favNow ?? 0))", trend: (s.totals.favs, s.prev.favs, n))
        ]) { $0 }
    }

    /// Объявления: показы и переходы за период; все — в выгрузке.
    private func listings(_ all: [ShopStats.Item]) -> some View {
        StatCard(title: "Объявления") {
            if all.isEmpty { Text("Опубликованных объявлений пока нет.").font(.on(14)).foregroundStyle(T.muted) } else {
                VStack(spacing: 0) {
                    HStack(spacing: 8) { Spacer(); Text("показы").frame(width: 62, alignment: .trailing); Text("переходы").frame(width: 70, alignment: .trailing) }
                        .font(.on(12)).foregroundStyle(T.muted).accessibilityHidden(true)
                    ForEach(all.prefix(12)) { l in
                        Button { nav.push(.listingStats(l.id)) } label: {
                            HStack(spacing: 8) {
                                RemoteImage(url: API.shared.media(l.photo)).frame(width: 40, height: 40).background(T.surface).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                Text(l.title).font(.on(14, .semibold)).foregroundStyle(T.text).lineLimit(2).multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                                Text(Fmt.number(l.impressions)).font(.on(14)).foregroundStyle(T.text2).frame(width: 62, alignment: .trailing)
                                Text(Fmt.number(l.views)).font(.on(14, .bold)).foregroundStyle(T.text).frame(width: 70, alignment: .trailing)
                            }
                            .frame(minHeight: 56).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(l.title): показы \(l.impressions), переходы \(l.views)")
                        .accessibilityAddTraits(.isButton)
                    }
                }
                if all.count > 12 { Text("Все \(all.count) — в выгрузке Excel.").font(.on(13)).foregroundStyle(T.muted) }
            }
        }
    }

    private func load() async {
        do { s = try await API.shared.get("/api/my/shop/stats", query: ["days": days]) }
        catch is CancellationError {} catch { app.fail(error, "Не удалось загрузить") }
    }

    private func export() async {
        exporting = true
        defer { exporting = false }
        do {
            let data = try await API.shared.data("/api/my/shop/stats.csv", query: ["days": days])
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("torgana-stats-\(days).csv")
            try data.write(to: url)
            ShareSheet.present([url])
        } catch { app.fail(error, "Не получилось выгрузить") }
    }
}

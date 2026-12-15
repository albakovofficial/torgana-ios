import SwiftUI

// Модерация → «Статистика» (renderDashboard, renderFunnel, renderSourcesAdmin сайта): время проверки, опубликовано,
// люди; 30 дней столбиками; модераторы за 7 дней; воронка продавцов; «Откуда приходят» и ссылка с меткой.
struct AdminStatsView: View {
    var tab = "dash"
    @EnvironmentObject private var nav: Nav

    var body: some View {
        if tab == "sources" { AdminSourcesView() } else { dash }
    }

    private var dash: some View {
        AdminPage(title: "Статистика", icon: "chart.bar.fill", load: { try await API.shared.get("/api/admin/dashboard") }) { d, _ in
            AdminTabs(items: [("dash", "Сводка", 0), ("sources", "Откуда приходят", 0)], current: "dash") { _ in nav.replaceTop(.admin(.stats("sources"))) }
            Text(Self.today).font(.on(14)).foregroundStyle(T.muted)
            let speed = d["speed"], tot = d["totals"], today = d["today"]
            tile("\(AdminText.dur(speed?["median"].double))", "время проверки",
                 speed?["count"].n ?? 0 > 0 ? "медиана за 7 дней · среднее \(AdminText.dur(speed?["avg"].double))" : "за 7 дней решений не было") { nav.push(.admin(.log)) }
            tile(Fmt.number(tot?["active"].n ?? 0), "опубликовано сейчас", "подано за сутки: \(today?["listings"].n ?? 0) · одобрено: \(today?["approved"].n ?? 0)") { nav.push(.admin(.listings(.active))) }
            tile(Fmt.number(tot?["users"].n ?? 0), "пользователей",
                 "новых за сутки: \(today?["users"].n ?? 0)\((tot?["blocked"].n ?? 0) > 0 ? " · заблокировано: \(tot?["blocked"].n ?? 0)" : "")") { nav.push(.admin(.users(.all))) }
            AdminBars(days: d["days"].arr)
            AdminPanel(title: "Модераторы за 7 дней", sub: "Число действий: решения по объявлениям, блокировки, ответы в поддержке.") {
                ForEach(d["moderators"].arr.indices, id: \.self) { i in
                    let m = d["moderators"].arr[i]
                    Button { nav.push(.admin(.log)) } label: {
                        HStack(spacing: 10) {
                            Avatar(name: m["name"].s, url: m["avatar"]?.string, size: 32)
                            Text("\(m["name"].s)\(m["me"].b ? " (вы)" : "")").font(.on(15, .semibold)).foregroundStyle(T.text)
                            Spacer()
                            Text(Fmt.number(m["actions"].n)).font(.on(16, .heavy)).foregroundStyle(T.text)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            AdminFunnel()
        }
    }

    private static var today: String {
        let f = DateFormatter(); f.locale = Locale(identifier: "ru_RU"); f.dateFormat = "d MMMM, EEEE"
        return f.string(from: Date())
    }

    private func tile(_ n: String, _ k: String, _ sub: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            VStack(alignment: .leading, spacing: 3) {
                Text(n).font(.on(28, .heavy)).foregroundStyle(T.text)
                Text(k).font(.on(15, .semibold)).foregroundStyle(T.text2)
                Text(sub).font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading).panel(radius: 22, padding: 16)
        }
        .buttonStyle(PressStyle())
    }
}

/// «За 30 дней»: подано, пользователи, одобрено, отклонено — столбиками, нажатый — с цифрой.
struct AdminBars: View {
    let days: [JSONValue]
    @State private var key = "listings"
    @State private var picked: Int?
    private static let charts = [("listings", "Подано"), ("users", "Пользователи"), ("approved", "Одобрено"), ("rejected", "Отклонено")]

    var body: some View {
        let vals = days.map { $0[key].n }
        let maxV = max(1, vals.max() ?? 1)
        AdminPanel(title: "За 30 дней") {
            AdminChips(items: Self.charts, value: $key) { picked = nil }
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(vals.indices, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(picked == i ? T.accentFill : T.accent.opacity(0.45))
                        .frame(height: max(2, CGFloat(vals[i]) / CGFloat(maxV) * 140))
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                        .onTapGesture { picked = picked == i ? nil : i; Haptic.select() }
                }
            }
            .frame(height: 140, alignment: .bottom)
            HStack {
                Text(day(0)).font(.on(12)).foregroundStyle(T.muted)
                Spacer()
                if let p = picked { Text("\(day(p)): \(vals[p])").font(.on(13, .bold)).foregroundStyle(T.text) }
                else { Text("максимум за день: \(maxV)").font(.on(12)).foregroundStyle(T.muted) }
                Spacer()
                Text("сегодня").font(.on(12)).foregroundStyle(T.muted)
            }
        }
    }

    private func day(_ i: Int) -> String {
        guard days.indices.contains(i) else { return "" }
        let p = days[i]["day"].s.split(separator: "-")
        let months = ["янв", "фев", "мар", "апр", "мая", "июн", "июл", "авг", "сен", "окт", "ноя", "дек"]
        guard p.count == 3, let m = Int(p[1]), let dd = Int(p[2]) else { return days[i]["day"].s }
        return "\(dd) \(months[max(0, min(11, m - 1))])"
    }
}

/// Воронка продавцов: где теряются люди, самый большой провал подсвечен и подсказка, что делать.
struct AdminFunnel: View {
    @State private var days = "30"
    @State private var f: JSONValue?
    private static let tips = [
        "signups": "Заходят, но не регистрируются — проверьте, понятно ли на главной, зачем регистрироваться и что это бесплатно.",
        "sellers": "Регистрируются, но не размещают — напомните про медаль «Один из первых» и что размещение бесплатное.",
        "approved": "Объявления не проходят проверку — посмотрите частые причины отказа в «Журнале действий» и поправьте подсказки.",
        "contacted": "Покупатели не пишут — нужен поток покупателей: посты, реклама, понятные фото и цены в объявлениях.",
        "sold": "Пишут, но не продают — подскажите продавцам про торг, встречную цену и быстрые ответы."
    ]

    var body: some View {
        AdminPanel(title: "Воронка продавцов") {
            AdminChips(items: [("7", "7 дней"), ("30", "30 дней"), ("90", "90 дней"), ("0", "Всё время")], value: $days) { Task { await load() } }
            if let f {
                let steps = f["steps"].arr
                let maxN = max(1, steps.map { $0["n"].n }.max() ?? 1)
                let conv: [Int?] = steps.indices.map { i in i > 0 && steps[i - 1]["n"].n > 0 ? Int((Double(steps[i]["n"].n) / Double(steps[i - 1]["n"].n) * 100).rounded()) : nil }
                let worst = worstStep(steps, conv)
                ForEach(steps.indices, id: \.self) { i in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(steps[i]["label"].s).font(.on(14, i == worst ? .bold : .medium)).foregroundStyle(i == worst ? T.danger : T.text)
                            Spacer()
                            if let c = conv[i] { Text("→ \(c)%").font(.on(13, .bold)).foregroundStyle(i == worst ? T.danger : T.muted) }
                        }
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(T.surface)
                                Capsule().fill(i == worst ? T.danger : T.accentFill)
                                    .frame(width: max(steps[i]["n"].n > 0 ? 6 : 0, g.size.width * CGFloat(steps[i]["n"].n) / CGFloat(maxN)))
                                Text(Fmt.number(steps[i]["n"].n)).font(.on(12, .bold)).foregroundStyle(T.text).padding(.leading, 8)
                            }
                        }
                        .frame(height: 22)
                    }
                }
                if worst > 0 {
                    AdminBanner(text: "**Больше всего теряем на шаге «\(steps[worst]["label"].s)» — доходит \(conv[worst] ?? 0)%.** \(Self.tips[steps[worst]["key"].s] ?? "")")
                }
                let d = f["days"].n
                Text("Шаги считаются по тем, кто зарегистрировался \(d > 0 ? "за \(d) \(Fmt.plural(d, "день", "дня", "дней"))" : "за всё время") (без модераторов); посетители — браузеры, впервые открывшие сайт.\(f["toFirst"].present ? " От регистрации до первого объявления — обычно \(AdminText.dur(f["toFirst"].double))." : "")")
                    .font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            } else {
                ProgressView().frame(maxWidth: .infinity).padding()
            }
        }
        .task { await load() }
    }

    private func worstStep(_ steps: [JSONValue], _ conv: [Int?]) -> Int {
        var worst = -1
        for i in conv.indices { if let c = conv[i], steps[i - 1]["n"].n >= 3, worst < 0 || c < (conv[worst] ?? 101) { worst = i } }
        return worst
    }

    private func load() async { f = try? await API.shared.get("/api/admin/funnel", query: ["days": days]) }
}

/// «Откуда приходят»: заходы, регистрации, продавцы по источникам; ссылка с меткой для постов и рекламы.
struct AdminSourcesView: View {
    @EnvironmentObject private var nav: Nav
    @State private var days = "30"
    @State private var key = 0
    @State private var src = "vk"
    @State private var campaign = ""
    private static let names = ["vk": "ВКонтакте", "instagram": "Instagram", "telegram": "Telegram", "max": "MAX", "yandex": "Яндекс", "yandex-direct": "Яндекс Директ",
                                "google": "Google", "dzen": "Дзен", "ok": "Одноклассники", "avito": "Авито", "direct": "Прямые заходы", "unknown": "До начала учёта"]

    var body: some View {
        AdminPage(title: "Статистика", icon: "chart.bar.fill", load: { try await API.shared.get("/api/admin/sources", query: ["days": days]) }) { d, _ in
            AdminTabs(items: [("dash", "Сводка", 0), ("sources", "Откуда приходят", 0)], current: "sources") { _ in nav.replaceTop(.admin(.stats("dash"))) }
            AdminChips(items: [("7", "7 дней"), ("30", "30 дней"), ("90", "90 дней"), ("365", "Год")], value: $days) { key += 1 }
            let t = d["total"]
            AdminTiles(items: [(Fmt.number(t?["visits"].n ?? 0), "заходов"), (Fmt.number(t?["signups"].n ?? 0), "регистраций"),
                               (Fmt.number(t?["sellers"].n ?? 0), "стали продавцами"), (Fmt.number(t?["listings"].n ?? 0), "объявлений от них")])
            if d["items"].arr.isEmpty {
                EmptyState(icon: "chart.bar", title: "Пока пусто", text: "Заходы начнут считаться с этой версии сайта.")
            } else {
                let maxS = max(1, d["items"].arr.map { $0["signups"].n }.max() ?? 1)
                VStack(spacing: 0) {
                    ForEach(d["items"].arr.indices, id: \.self) { i in
                        if i > 0 { Divider().overlay(T.line) }
                        row(d["items"].arr[i], maxS)
                    }
                }
                .panel(radius: 22, padding: 0)
            }
            AdminPanel(title: "Ссылка с меткой", sub: "Ставьте такие ссылки в посты, рекламу и сторис — и здесь будет видно, сколько людей пришло и сколько из них стали продавцами.") {
                AdminPick(label: "Где разместите", options: ["vk", "max", "telegram", "instagram", "yandex-direct", "dzen", "ok"].map { ($0, Self.names[$0] ?? $0) }, value: $src)
                AdminField(label: "Метка кампании — по желанию", text: $campaign, placeholder: "например, post-velosiped")
                AdminCopyRow(text: link)
                Text("Без метки тоже считаем: если человек перешёл из ВКонтакте, Яндекса или Google, источник определится по сайту, с которого он пришёл. «Прямые заходы» — набрали адрес сами или открыли из закладок и мессенджеров, которые не сообщают источник.")
                    .font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .id(key)
    }

    private var link: String {
        let c = campaign.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: "[^a-z0-9а-яё_.-]+", with: "-", options: .regularExpression)
        let base = API.shared.media("/")?.absoluteString ?? "https://torgana.ru/"
        return "\(base)?utm_source=\(src)\(c.isEmpty ? "" : "&utm_campaign=\(c.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? c)")"
    }

    private func row(_ r: JSONValue, _ maxS: Int) -> some View {
        let visits = r["visits"].n, signups = r["signups"].n
        let conv = visits > 0 ? String(format: "%.1f%%", Double(signups) / Double(visits) * 100).replacingOccurrences(of: ".", with: ",") : "—"
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(Self.names[r["src"].s] ?? r["src"].s).font(.on(15, .bold)).foregroundStyle(T.text)
                if !r["campaign"].s.isEmpty { Text(r["campaign"].s).font(.on(12.5)).foregroundStyle(T.muted) }
                Spacer()
                Text("\(Fmt.number(signups)) рег.").font(.on(14, .heavy)).foregroundStyle(T.text)
            }
            GeometryReader { g in
                Capsule().fill(T.accentFill.opacity(0.7)).frame(width: max(4, g.size.width * CGFloat(signups) / CGFloat(maxS)), height: 6)
            }
            .frame(height: 6)
            Text("заходы \(Fmt.number(visits)) · конверсия \(conv) · продавцы \(Fmt.number(r["sellers"].n)) · объявления \(Fmt.number(r["listings"].n))")
                .font(.on(12.5)).foregroundStyle(T.muted)
        }
        .padding(14)
    }
}

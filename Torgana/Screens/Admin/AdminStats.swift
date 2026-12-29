import SwiftUI

// Модерация → «Статистика» (renderDashboard, renderFunnel, renderAudienceAdmin, renderSourcesAdmin сайта): время проверки,
// опубликовано, люди; 30 дней столбиками; модераторы за 7 дней; воронка продавцов; «Посещаемость»; «Откуда приходят».
struct AdminStatsView: View {
    var tab = "dash"
    @EnvironmentObject private var nav: Nav
    static let tabs = [("dash", "Сводка", 0), ("audience", "Посещаемость", 0), ("sources", "Откуда приходят", 0)]

    var body: some View {
        if tab == "sources" { AdminSourcesView() } else if tab == "audience" { AdminAudienceView() } else { dash }
    }

    private var dash: some View {
        AdminPage(title: "Статистика", icon: "chart.bar.fill", load: { try await API.shared.get("/api/admin/dashboard") }) { d, _ in
            AdminTabRows(items: Self.tabs, current: "dash") { k in nav.replaceTop(.admin(.stats(k))) }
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
        "sellers": "Регистрируются, но не размещают — напомните, что размещение бесплатное и занимает пару минут.",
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
                                Capsule().fill(T.sunken)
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

/// «Посещаемость» (lib/audience.js сайта): сколько людей заходит за день на сайт и в приложение. Человек считается
/// один раз за день; вошедшие — по аккаунту, гости — по обезличенной метке на сутки, поэтому неделя и месяц — только аккаунты.
struct AdminAudienceView: View {
    @EnvironmentObject private var nav: Nav
    @State private var days = "30"
    @State private var key = 0
    private static let months = ["янв", "фев", "мар", "апр", "мая", "июн", "июл", "авг", "сен", "окт", "ноя", "дек"]
    private static let weekdays = ["вс", "пн", "вт", "ср", "чт", "пт", "сб"]

    var body: some View {
        AdminPage(title: "Статистика", icon: "chart.bar.fill", load: { try await API.shared.get("/api/admin/audience", query: ["days": days]) }) { d, _ in
            AdminTabRows(items: AdminStatsView.tabs, current: "audience") { k in nav.replaceTop(.admin(.stats(k))) }
            AdminChips(items: [("7", "7 дней"), ("30", "30 дней"), ("90", "90 дней")], value: $days) { key += 1 }
            let s = d["summary"]
            let since = d["since"].s
            let rows = Array(d["daily"].arr.reversed())
            Text(since == s["today"]["day"].s ? "учёт начался сегодня" : "учёт с \(Self.dayName(since))").font(.on(14)).foregroundStyle(T.muted)
            AdminTiles(items: tiles(d, since))
            AdminAudienceBars(days: d["daily"].arr)
            AdminPanel(title: "Возвращаются ли новые", sub: "Из тех, кто зарегистрировался за последние 30 дней: сколько снова открыли сайт или приложение на следующий день после регистрации и ровно через неделю.") {
                AdminTiles(items: [Self.back(s["retention"]["d1"], "зашли на следующий день"), Self.back(s["retention"]["d7"], "зашли на седьмой день")])
            }
            VStack(spacing: 0) {
                ForEach(rows.indices, id: \.self) { i in
                    if i > 0 { Divider().overlay(T.line) }
                    row(rows[i], first: i == 0, tracked: rows[i]["day"].s >= since)
                }
            }
            .panel(radius: 22, padding: 0)
            AdminPanel(title: "Как мы считаем") {
                note("Человек считается один раз за день, сколько бы раз он ни открывал сайт или приложение. Сутки — по московскому времени.")
                note("Вошедшие — по аккаунту. Гости — по обезличенной метке: адреса не храним, метка живёт одни сутки, поэтому завтра тот же гость посчитается заново. Сложить гостей за несколько дней в «разных людей» нельзя — и «за 7 дней», «за 30 дней» показаны только по аккаунтам.")
                note("Сайт и приложение: кто за день заходил и там и там, попадает в оба числа, а во «все» — один раз.")
                note("Модераторов, заблокированных, примеры продавцов и поисковых роботов не считаем. Сообщения — без автоответов и переписки с поддержкой.")
            }
        }
        .id(key)
    }

    private func tiles(_ d: JSONValue, _ since: String) -> [(String, String)] {
        let s = d["summary"], today = s["today"], yest = s["yesterday"]
        let period = d["days"].n
        var out: [(String, String)] = []
        out.append((Fmt.number(today["all"].n), "зашли сегодня: вошедших \(Fmt.number(today["users"].n)), гостей \(Fmt.number(today["guests"].n))"))
        if yest["day"].s < since { out.append(("—", "вчера учёта ещё не было")) }
        else { out.append((Fmt.number(yest["all"].n), "вчера: вошедших \(Fmt.number(yest["users"].n)), гостей \(Fmt.number(yest["guests"].n))")) }
        out.append((Self.avg(s["avg7"].double), s["avg7"].present ? "в среднем за день — за 7 полных дней" : "в среднем за день — появится завтра"))
        let share = s["appShare"].present ? "\(s["appShare"].n)%" : "—"
        out.append((share, "заходов из приложения за \(period) \(Fmt.plural(period, "день", "дня", "дней"))"))
        out.append((Fmt.number(s["wau"].n), "разных аккаунтов за 7 дней, без гостей"))
        out.append((Fmt.number(s["mau"].n), "разных аккаунтов за 30 дней, без гостей"))
        return out
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.on(13)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
    }

    private func row(_ r: JSONValue, first: Bool, tracked: Bool) -> some View {
        let day = r["day"].s
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(first ? "Сегодня" : Self.dayName(day)).font(.on(15, .bold)).foregroundStyle(T.text)
                Text(Self.weekday(day)).font(.on(12.5)).foregroundStyle(T.muted)
                Spacer()
                Text(tracked ? Fmt.number(r["all"].n) : "—").font(.on(16, .heavy)).foregroundStyle(T.text)
            }
            Text(tracked ? "вошедших \(Fmt.number(r["users"].n)) · гостей \(Fmt.number(r["guests"].n)) · сайт \(Fmt.number(r["site"].n)) · приложение \(Fmt.number(r["app"].n))" : "учёта заходов ещё не было")
                .font(.on(12.5)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true)
            Text("регистраций \(Fmt.number(r["signups"].n)) · объявлений \(Fmt.number(r["listings"].n)) · сообщений \(Fmt.number(r["messages"].n)) · диалогов \(Fmt.number(r["chats"].n))")
                .font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
    }

    private static func avg(_ v: Double?) -> String {
        guard let v else { return "—" }
        return v == v.rounded() ? Fmt.number(Int(v)) : String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",")
    }

    private static func back(_ r: JSONValue?, _ when: String) -> (String, String) {
        let cohort = r["cohort"].n
        return (r["pct"].present ? "\(r["pct"].n)%" : "—", cohort > 0 ? "\(when): \(Fmt.number(r["back"].n)) из \(Fmt.number(cohort)) новых" : "\(when): пока рано — данные копятся")
    }

    /// «2026-12-18» → «18 дек»
    static func dayName(_ day: String) -> String {
        let p = day.split(separator: "-")
        guard p.count == 3, let m = Int(p[1]), let dd = Int(p[2]) else { return day }
        return "\(dd) \(months[max(0, min(11, m - 1))])"
    }

    private static func weekday(_ day: String) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(secondsFromGMT: 0); f.dateFormat = "yyyy-MM-dd"
        guard let date = f.date(from: day) else { return "" }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return weekdays[max(0, min(6, cal.component(.weekday, from: date) - 1))]
    }
}

/// «Люди по дням»: все, вошедшие, гости, сайт, приложение — столбиками, нажатый — с цифрой.
struct AdminAudienceBars: View {
    let days: [JSONValue]
    @State private var key = "all"
    @State private var picked: Int?
    private static let charts = [("all", "Все"), ("users", "Вошедшие"), ("guests", "Гости"), ("site", "Сайт"), ("app", "Приложение")]

    var body: some View {
        let vals = days.map { $0[key].n }
        let maxV = max(1, vals.max() ?? 1)
        let dense = vals.count > 45
        AdminPanel(title: "Люди по дням") {
            AdminChips(items: Self.charts, value: $key) { picked = nil }
            HStack(alignment: .bottom, spacing: dense ? 1 : 3) {
                ForEach(vals.indices, id: \.self) { i in
                    RoundedRectangle(cornerRadius: dense ? 1.5 : 3, style: .continuous)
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
                if let p = picked, vals.indices.contains(p) { Text("\(day(p)): \(vals[p])").font(.on(13, .bold)).foregroundStyle(T.text) }
                else { Text("максимум за день: \(maxV)").font(.on(12)).foregroundStyle(T.muted) }
                Spacer()
                Text("сегодня").font(.on(12)).foregroundStyle(T.muted)
            }
            if key == "all", let p = picked, days.indices.contains(p) {
                Text("вошедших \(days[p]["users"].n) · гостей \(days[p]["guests"].n)").font(.on(12.5)).foregroundStyle(T.muted).frame(maxWidth: .infinity)
            }
        }
    }

    private func day(_ i: Int) -> String {
        guard days.indices.contains(i) else { return "" }
        return AdminAudienceView.dayName(days[i]["day"].s)
    }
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
            AdminTabRows(items: AdminStatsView.tabs, current: "sources") { k in nav.replaceTop(.admin(.stats(k))) }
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

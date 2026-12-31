import SwiftUI

// «Живые плитки» модерации (решение владельца 31.12, вариант А1; сайт — admin-tiles.js): вместо списков — сами данные,
// у каждого раздела свой значок и мягкий цвет. Числа — одним запросом /api/admin/tiles (lib/admin-tiles.js).

/// Шапка всего блока модерации: «‹» в белом круге, заголовок, строка о состоянии — без значка, везде одна.
struct AdminHead: View {
    let title: String
    var sub: String? = nil
    var body: some View {
        HStack(spacing: 13) {
            BackButton()
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.on(26, .heavy)).foregroundStyle(T.text).lineLimit(2).minimumScaleFactor(0.75)
                if let sub, !sub.isEmpty { Text(sub).font(.on(14.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 8).padding(.bottom, 4)
        .accessibilityElement(children: .contain)
    }
}

extension View {
    /// Снимок CI «…#bottom» — раздел сразу прокручен вниз.
    @ViewBuilder func shotBottom() -> some View {
        #if DEBUG
        defaultScrollAnchor(UserDefaults.standard.bool(forKey: "bottom") ? .bottom : nil)
        #else
        self
        #endif
    }
}

enum AdminHello {
    static func text(hour h: Int = Calendar.current.component(.hour, from: Date())) -> String {
        h < 5 ? "Доброй ночи" : h < 12 ? "Доброе утро" : h < 18 ? "Добрый день" : "Добрый вечер"
    }
    /// «Всё в порядке» или «4 из 6 в порядке».
    static func health(_ d: JSONValue) -> String {
        let c = d["checks"].arr, ok = c.filter { $0["ok"].b }.count
        return ok == c.count ? "Всё в порядке" : "\(ok) из \(c.count) в порядке"
    }
}

// MARK: - Части плиток

extension View {
    func tileBack(_ fill: Color = T.card, radius: CGFloat = 26) -> some View {
        background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(fill).shadow(color: T.shDark.opacity(0.6), radius: 9, y: 5))
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// Плитка раздела: сверху значок с названием, снизу число или состояние.
struct AdminTile<Content: View>: View {
    let icon: String
    let tone: Soft
    let title: String
    let go: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        Button(action: go) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 9) {
                    SoftIcon(icon: icon, tone: tone, size: 34)
                    Text(title).font(.on(15.5, .bold)).foregroundStyle(T.text).lineLimit(1).minimumScaleFactor(0.75)
                }
                Spacer(minLength: 0)
                content()
            }
            .padding(.horizontal, 15).padding(.vertical, 15)
            .frame(maxWidth: .infinity, minHeight: 134, maxHeight: .infinity, alignment: .leading)
            .tileBack()
        }
        .buttonStyle(PressStyle())
    }
}

/// Две плитки в ряд одной высоты.
struct TileRow<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View { HStack(alignment: .top, spacing: 12) { content() }.fixedSize(horizontal: false, vertical: true) }
}

struct TileNumber: View {
    let text: String
    var body: some View { Text(text).font(.on(29, .heavy)).foregroundStyle(T.text).lineLimit(1).minimumScaleFactor(0.6) }
}

/// Строка под числом: серая, зелёная «в порядке» или жёлтая «нужно посмотреть».
struct TileNote: View {
    enum Kind { case plain, good, bad }
    let text: String
    var kind = Kind.plain
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            if kind == .good { Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)) }
            Text(text).font(.on(13.5, kind == .plain ? .regular : .semibold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(kind == .plain ? T.muted : kind == .good ? Soft.mint.ink : Soft.sand.ink)
    }
}

/// Столбики за неделю: сегодня — синий.
struct TileWeek: View {
    let week: [Int]
    let label: String
    var body: some View {
        let top = Double(max(1, week.max() ?? 1))
        GeometryReader { g in
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(week.indices, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(i == week.count - 1 ? T.accentFill : Soft.bar)
                        .frame(maxWidth: 30).frame(height: max(week[i] > 0 ? 8 : 5, g.size.height * Double(week[i]) / top))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
        .frame(minHeight: 50)
        .accessibilityElement().accessibilityLabel("\(label) за неделю: \(week.reduce(0, +)), сегодня \(week.last ?? 0)")
    }
}

// MARK: - Пульт

/// Сколько ждёт решения: число, «Разобрать» и капсулы по видам задач.
struct AdminWaiting: View {
    let tasks: [InboxTask]
    @EnvironmentObject private var nav: Nav

    var body: some View {
        if tasks.isEmpty {
            HStack(spacing: 14) {
                SoftIcon(icon: "checkmark", tone: .mint, size: 50)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Всё разобрано").font(.on(20, .heavy)).foregroundStyle(T.text)
                    Text("Новые задачи появятся здесь сами").font(.on(14.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(18).tileBack(radius: 30)
        } else {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    Text(Fmt.number(tasks.count)).font(.on(64, .heavy)).foregroundStyle(T.text).lineLimit(1).minimumScaleFactor(0.5)
                    Text("\(Fmt.plural(tasks.count, "ждёт", "ждут", "ждут"))\nрешения").font(.on(17, .bold)).foregroundStyle(T.text)
                    Spacer(minLength: 0)
                    Button("Разобрать") { nav.push(.admin(.stack)) }.buttonStyle(TButton(kind: .accent, height: 50, full: false)).fixedSize()
                }
                .accessibilityElement(children: .contain)
                FlowLayout(spacing: 6) {
                    ForEach(InboxFilter.all.dropFirst(), id: \.0) { k, t in
                        let n = tasks.filter { $0.kind.group == k }.count
                        if n > 0 {
                            Button { nav.push(.admin(.tasks(k))) } label: {
                                HStack(spacing: 6) { Text(t).font(.on(14, .semibold)); Text("\(n)").font(.on(14, .heavy)) }
                                    .foregroundStyle(Soft.blue.ink).padding(.horizontal, 13).frame(height: 42).background(Capsule().fill(Soft.onTint))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(18).tileBack(Soft.blue.fill, radius: 30)
        }
    }
}

/// Разделы модерации плитками.
struct AdminHomeTiles: View {
    let d: JSONValue
    @EnvironmentObject private var nav: Nav

    private func today(_ n: Int, _ one: String, _ few: String, _ many: String) -> String { n > 0 ? "\(Fmt.number(n)) \(Fmt.plural(n, one, few, many)) сегодня" : "сегодня новых нет" }

    var body: some View {
        let checks = d["checks"].arr, ok = checks.filter { $0["ok"].b }.count, trouble = checks.first { !$0["ok"].b }
        VStack(spacing: 12) {
            TileRow {
                AdminTile(icon: "tag.fill", tone: .blue, title: "Объявления", go: { nav.push(.admin(.listings(.pending))) }) {
                    foot(Fmt.number(d["listings"]?["active"].n ?? 0), today(d["listings"]?["today"].n ?? 0, "новое", "новых", "новых"))
                }
                AdminTile(icon: "person.2.fill", tone: .lav, title: "Люди", go: { nav.push(.admin(.users(.all))) }) {
                    foot(Fmt.number(d["users"]?["total"].n ?? 0), today(d["users"]?["today"].n ?? 0, "новый", "новых", "новых"))
                }
            }
            TileRow {
                AdminTile(icon: "chart.bar.fill", tone: .mint, title: "Статистика", go: { nav.push(.admin(.stats("dash"))) }) {
                    TileWeek(week: (d["listings"]?["week"]).arr.map(\.n), label: "Подано объявлений")
                }
                AdminTile(icon: "gearshape.fill", tone: .sand, title: "Настройки", go: { nav.push(.admin(.settings)) }) {
                    foot("\(ok) из \(checks.count)", trouble?["text"].s ?? "всё в порядке", trouble == nil ? .good : .bad)
                }
            }
            if let s = d["sales"] { AdminSalesTile(s: s) }
        }
    }

    private func foot(_ n: String, _ note: String, _ kind: TileNote.Kind = .plain) -> some View {
        VStack(alignment: .leading, spacing: 2) { TileNumber(text: n); TileNote(text: note, kind: kind) }
    }
}

// MARK: - «Настройки»

struct AdminSettingsTiles: View {
    let d: JSONValue
    let reload: () async -> Void
    @EnvironmentObject private var nav: Nav
    @State private var askPush: Bool?   // что хотят: true — включить, false — пауза

    var body: some View {
        let mail = d["mail"], backup = d["backup"], site = d["site"], money = d["money"], log = d["log"]?["today"].n ?? 0
        VStack(spacing: 12) {
            news
            TileRow {
                AdminTile(icon: "envelope.fill", tone: .blue, title: "Почта", go: { nav.push(.admin(.mail)) }) {
                    if mail?["on"].b == true {
                        VStack(alignment: .leading, spacing: 8) {
                            TileWeek(week: (mail?["week"]).arr.map(\.n), label: "Отправлено писем")
                            let n = mail?["month"].n ?? 0, bad = mail?["failed"].n ?? 0
                            foot(Fmt.number(n), bad > 0 ? "не дошло: \(bad)" : "\(Fmt.plural(n, "письмо", "письма", "писем")) за 30 дней", bad > 0 ? .bad : .plain)
                        }
                    } else { TileNote(text: "не подключена, письма не уходят", kind: .bad) }
                }
                AdminTile(icon: "lock.fill", tone: .mint, title: "Копии", go: { nav.push(.admin(.backup)) }) {
                    if let at = backup?["at"].double {
                        let fresh = backup?["fresh"].b == true
                        foot(TileTime.short(at), fresh ? "сделана" : "устарела", fresh ? .good : .bad)
                    } else { TileNote(text: "копии ещё нет", kind: .bad) }
                }
            }
            TileRow {
                AdminTile(icon: "globe", tone: .sky, title: "Версия", go: { nav.push(.admin(.site)) }) {
                    let bad = site?["trouble"].s ?? ""
                    foot(site?["version"].s ?? "", bad.isEmpty ? "работает" : bad, bad.isEmpty ? .good : .bad)
                }
                push
            }
            TileRow {
                line("wallet.pass.fill", .peach, "Деньги", moneyText(money)) { nav.push(.admin(.money("payments"))) }
                line("list.bullet", .sand, "Журнал", log > 0 ? "\(Fmt.number(log)) \(Fmt.plural(log, "действие", "действия", "действий")) сегодня" : "сегодня пусто") { nav.push(.admin(.log)) }
            }
            TileRow {
                mini("iphone", .lav, "iPhone", "ключ и ссылки") { nav.push(.admin(.apns)) }
                let seo = d["seo"]?["yandex"].b == true
                mini("magnifyingglass", .sky, "Поиск", seo ? "подключён" : "не подключён", bad: !seo) { nav.push(.admin(.seo)) }
                let demo = d["demo"].n
                mini("photo", .mint, "Примеры", demo > 0 ? "\(demo) на сайте" : "не добавлены") { nav.push(.admin(.demo)) }
            }
        }
        .alert(askPush == true ? "Включить уведомления и карту?" : "Поставить на паузу?", isPresented: Binding(get: { askPush != nil }, set: { if !$0 { askPush = nil } }), presenting: askPush) { on in
            Button(on ? "Включить" : "Поставить на паузу") {
                Task { await AdminAct.post("/api/admin/apns/pause", ["on": .bool(!on)], ok: on ? "Уведомления и карта включены" : "Уведомления и карта на паузе") { await reload() } }
            }
            Button("Отмена", role: .cancel) {}
        } message: { on in
            Text(on ? "Уведомления снова пойдут на все iPhone через Apple, карта в приложении появится."
                    : "На iPhone перестанут приходить уведомления, и у вас тоже, а карта в приложении скроется. Письма и колокольчик работают.")
        }
    }

    private func moneyText(_ m: JSONValue?) -> String {
        let n = m?["month"].n ?? 0
        return n == 0 && m?["on"].b != true ? "не подключены" : "\(Fmt.number(n)) \(Fmt.plural(n, "платёж", "платежа", "платежей")) за 30 дней"
    }

    private func foot(_ n: String, _ note: String, _ kind: TileNote.Kind = .plain) -> some View {
        VStack(alignment: .leading, spacing: 2) { TileNumber(text: n); TileNote(text: note, kind: kind) }
    }

    private var news: some View {
        let next = d["news"]?["next"], last = d["news"]?["last"], n = next.present ? next : last.present ? last : nil
        return VStack(alignment: .leading, spacing: 14) {
            Button { nav.push(.admin(.news)) } label: {
                HStack(spacing: 13) {
                    SoftIcon(icon: "megaphone.fill", tone: .blue, size: 46, white: true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Новости Торганы").font(.on(17.5, .bold)).foregroundStyle(T.text)
                        Text(n == nil ? "Новостей пока нет" : next.present ? "«\(next?["title"].s ?? "")» выйдет \(Fmt.dayTime(next?["at"].double))" : "Последняя: «\(last?["title"].s ?? "")»")
                            .font(.on(14.5, .medium)).foregroundStyle(Soft.blue.ink).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            HStack(spacing: 12) {
                if let at = n?["at"].double { Text(next.present ? TileTime.clock(at) : TileTime.day(at)).font(.on(46, .heavy)).foregroundStyle(T.text).lineLimit(1).minimumScaleFactor(0.5) }
                Spacer(minLength: 0)
                Button("Написать") { nav.push(.admin(.news)) }.buttonStyle(TButton(kind: .accent, height: 50, full: false)).fixedSize()
            }
        }
        .padding(18).tileBack(Soft.blue.fill, radius: 30)
    }

    /// Push: переключатель прямо на плитке. Включение и пауза — с вопросом: они касаются всех и карты в приложении.
    private var push: some View {
        let state = d["push"]?["iphone"].s ?? "", mine = ["instant": "сразу", "hourly": "раз в час", "off": "выключены"][d["push"]?["mine"].s ?? ""] ?? ""
        return VStack(alignment: .leading, spacing: 10) {
            Button { nav.push(.admin(.notify)) } label: {
                HStack(spacing: 9) {
                    SoftIcon(icon: "bell.fill", tone: .rose, size: 34)
                    Text("Push").font(.on(15.5, .bold)).foregroundStyle(T.text)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Spacer(minLength: 0)
            HStack {
                Text("iPhone").font(.on(14.5, .semibold)).foregroundStyle(T.text).accessibilityHidden(true)
                Spacer(minLength: 0)
                if state == "none" { TileNote(text: "нет ключа", kind: .bad) }
                else { SoftSwitch(title: "Push на iPhone", isOn: Binding(get: { state == "on" }, set: { askPush = $0 }), solid: true) }
            }
            HStack {
                Text("Мне").font(.on(14.5, .semibold)).foregroundStyle(T.text)
                Spacer(minLength: 0)
                Text(mine).font(.on(13.5)).foregroundStyle(T.muted)
            }
        }
        .padding(15).frame(maxWidth: .infinity, minHeight: 134, maxHeight: .infinity, alignment: .leading).tileBack()
    }

    private func line(_ icon: String, _ tone: Soft, _ title: String, _ note: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 9) {
                    SoftIcon(icon: icon, tone: tone, size: 34)
                    Text(title).font(.on(15.5, .bold)).foregroundStyle(T.text).lineLimit(1).minimumScaleFactor(0.75)
                }
                TileNote(text: note)
            }
            .padding(15).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).tileBack()
        }
        .buttonStyle(PressStyle())
    }

    private func mini(_ icon: String, _ tone: Soft, _ title: String, _ note: String, bad: Bool = false, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            VStack(spacing: 7) {
                SoftIcon(icon: icon, tone: tone, size: 40)
                Text(title).font(.on(14.5, .bold)).foregroundStyle(T.text).lineLimit(1).minimumScaleFactor(0.75)
                Text(note).font(.on(12.5, bad ? .semibold : .regular)).foregroundStyle(bad ? Soft.sand.ink : T.muted).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 4).padding(.vertical, 13).frame(maxWidth: .infinity, maxHeight: .infinity).tileBack()
        }
        .buttonStyle(PressStyle())
    }
}

/// Время крупно на плитке: «04:00» или «30 дек».
enum TileTime {
    private static func text(_ ms: Double, _ f: String) -> String { (Fmt.ruDates[f]?.string(from: Date(timeIntervalSince1970: ms / 1000)) ?? "").replacingOccurrences(of: ".", with: "") }
    static func clock(_ ms: Double) -> String { text(ms, "HH:mm") }
    static func day(_ ms: Double) -> String { text(ms, "d MMM") }
    static func short(_ ms: Double) -> String { Calendar.current.isDateInToday(Date(timeIntervalSince1970: ms / 1000)) ? clock(ms) : day(ms) }
}

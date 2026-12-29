import SwiftUI

// Модерация → «Настройки» (renderSettingsHub сайта) и короткие разделы: версия сайта, примеры объявлений,
// приложение iPhone (ключ Apple для push), поиск и статистика (Вебмастер, Метрика, карты).

struct AdminSettingsHub: View {
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var app: AppState

    private var items: [(Route, String, String, String)] {
        let mail = app.config?.mail == true
        return [(.admin(.money("payments")), "creditcard.fill", "Деньги", "Платежи, реклама, настройки оплаты"),
                (.admin(.log), "list.bullet", "Журнал действий", "Кто и что сделал в модерации"),
                (.admin(.notify), "bell.fill", "Уведомления", "Push модератору, тексты, пробные"),
                (.admin(.mail), "envelope.fill", "Почта", mail ? "Отправка писем, коды, очередь" : "Не подключена — письма не уходят"),
                (.admin(.apns), "iphone", "Приложение iPhone", "Push через Apple, ссылки в приложение"),
                (.admin(.seo), "magnifyingglass", "Поиск и статистика", "Вебмастер, Метрика, карта сайта"),
                (.admin(.backup), "lock.shield.fill", "Копии и безопасность", "Резервные копии базы, защита входа"),
                (.admin(.demo), "photo.fill", "Примеры объявлений", "Добавить или удалить 50 примеров"),
                (.admin(.news), "sparkles", "Новости Торганы", "Что люди видят в колокольчике"),
                (.admin(.site), "arrow.clockwise", "Версия сайта", "Обновления и откат")]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageCover(title: "Настройки", icon: "gearshape.fill", tone: .gray)
                SettingsGroup {
                    ForEach(items.indices, id: \.self) { i in
                        if i > 0 { Divider().overlay(T.line).padding(.leading, 66) }
                        let it = items[i]
                        Button { nav.push(it.0) } label: {
                            HStack(spacing: 12) {
                                ToneTile(icon: it.1, tone: .gray, size: 40)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(it.2).font(.on(15.5, .bold)).foregroundStyle(T.text)
                                    Text(it.3).font(.on(13)).foregroundStyle(it.2 == "Почта" && app.config?.mail != true ? T.danger : T.muted).lineLimit(2)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.faint)
                            }
                            .padding(.horizontal, 14).padding(.vertical, 12).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .sitePage()
    }
}

/// Версия сайта: что работает и как прошло последнее автообновление из ветки release.
struct AdminSiteView: View {
    var body: some View {
        AdminPage(title: "Версия сайта", icon: "arrow.clockwise", tone: .gray, load: { try await API.shared.get("/api/admin/update") }) { d, _ in
            let u = d["update"]
            AdminPanel {
                if u?["enabled"].b == true {
                    if !(u?["version"].s ?? "").isEmpty { Text("V\(u?["version"].s ?? "")").font(.on(30, .heavy)).foregroundStyle(T.text) }
                    let stale = (AdminISO.ms(u?["checkedAt"].s) ?? Double.infinity) < AdminSupportText.now - 600_000
                    let err = u?["checkError"].s ?? ""
                    AdminKV(rows: [("Работает", [u?["version"].s.isEmpty == false ? "V\(u?["version"].s ?? "")" : "", u?["commit"].s ?? "", u?["subject"].s ?? ""].filter { !$0.isEmpty }.joined(separator: " · "), nil),
                                   ("Установлена", AdminISO.text(u?["updatedAt"].s), nil),
                                   ("Автообновление", !err.isEmpty ? err : stale ? "нет проверок с \(AdminISO.text(u?["checkedAt"].s)) — проверьте службу torgana-update" : "ветка \(u?["branch"].s ?? ""), проверка каждые 30 секунд · последняя \(AdminISO.text(u?["checkedAt"].s))", !err.isEmpty || stale ? T.danger : nil)])
                    if !(u?["lastError"].s ?? "").isEmpty {
                        AdminBanner(text: "\(u?["lastError"].s ?? "") · \(AdminISO.text(u?["failedAt"].s)). Эта версия больше не ставится — выпустите исправление в \(u?["branch"].s ?? "release").", danger: true)
                    }
                } else {
                    Text("Автообновление ещё ни разу не запускалось на этом сервере.").font(.on(14)).foregroundStyle(T.muted)
                }
                Text("Как выпустить: в GitHub слейте pull request **main → \(u?["branch"].s.isEmpty == false ? u?["branch"].s ?? "release" : "release")** (кнопка Merge). Название — номер версии и что изменилось, например «1.1.0: …». Сервер проверит новую версию на временной базе, сделает копию базы и перезапустит сайт. Если что-то не так — останется прежняя версия.")
                    .font(.on(13.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

enum AdminISO {
    static func ms(_ iso: String?) -> Double? {
        guard let iso, !iso.isEmpty else { return nil }
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let d = f.date(from: iso) ?? ISO8601DateFormatter().date(from: iso)
        return d.map { $0.timeIntervalSince1970 * 1000 }
    }
    static func text(_ iso: String?) -> String { ms(iso).map { Fmt.dayTime($0) } ?? "—" }
}

/// Примеры объявлений: добавить или удалить разом.
struct AdminDemoView: View {
    var body: some View {
        AdminPage(title: "Примеры объявлений", icon: "photo.fill", tone: .gray, load: { try await API.shared.get("/api/admin/demo") }) { d, ctx in
            let on = d["listings"].n > 0
            AdminPanel(badge: (on ? "на сайте" : "не добавлены", on)) {
                Text(AdminText.md(on ? "Сейчас на сайте **\(Fmt.number(d["listings"].n)) \(Fmt.plural(d["listings"].n, "пример", "примера", "примеров"))** от \(Fmt.number(d["sellers"].n)) \(Fmt.plural(d["sellers"].n, "продавца", "продавцов", "продавцов"))."
                                    : "Добавим **\(d["available"]?["listings"].n ?? 50) оформленных объявлений** с фото от \(d["available"]?["sellers"].n ?? 25) продавцов из разных городов — у кого-то одно, у кого-то два-три."))
                    .font(.on(15)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                ForEach([("tag", "В ленте и поиске — с пометкой «Пример»"), ("nosign", "Написать продавцу и предложить цену нельзя — вместо кнопок подсказка «Разместить своё»"),
                         ("magnifyingglass", "Яндекс и Google их не видят: не в карте сайта, закрыты от индекса"), ("chart.bar", "Не входят в сводку, «Итоги дня» и счётчики модерации")], id: \.1) { ic, t in
                    Label { Text(t).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: ic).foregroundStyle(T.accent) }.font(.on(14)).foregroundStyle(T.text2)
                }
                if on {
                    Button { ctx.confirm.wrappedValue = AdminConfirm(title: "Удалить все примеры?", text: "Уйдут все примеры объявлений, их фото и продавцы. Настоящие объявления не затронутся.", button: "Удалить", destructive: true) {
                        await ctx.act("/api/admin/demo", ["action": .string("remove")], ok: "Примеры удалены") } } label: { Label("Удалить все примеры", systemImage: "trash") }
                        .buttonStyle(TButton(kind: .danger, height: 46))
                } else {
                    AdminSave(title: "Добавить примеры", kind: .accent) { await ctx.act("/api/admin/demo", ["action": .string("add")], ok: "Примеры добавлены") }
                }
            }
        }
    }
}

/// Приложение iPhone: ключ Apple Push (APNs) — он же даёт Team ID для ссылок torgana.ru → приложение.
struct AdminApnsView: View {
    var body: some View {
        AdminPage(title: "Приложение iPhone", icon: "iphone", tone: .gray, load: { try await API.shared.get("/api/admin/apns") }) { d, ctx in
            Text(AdminText.md("Push в приложение Торгана приходят через Apple. Нужен ключ APNs из Apple Developer — один на все приложения команды. С ним же ссылки torgana.ru открываются сразу в приложении. Устройств с приложением: **\(Fmt.number(d["devices"].n))**."))
                .font(.on(14)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            ApnsForm(d: d, ctx: ctx)
        }
    }
}

private struct ApnsForm: View {
    let d: JSONValue
    let ctx: AdminPageCtx
    @State private var team: String
    @State private var keyId: String
    @State private var key = ""
    @State private var topic: String

    init(d: JSONValue, ctx: AdminPageCtx) {
        self.d = d; self.ctx = ctx
        _team = State(initialValue: d["teamId"].s); _keyId = State(initialValue: d["keyId"].s); _topic = State(initialValue: d["topic"].s)
    }

    var body: some View {
        AdminPanel(title: "Ключ Apple Push", badge: (d["ready"].b ? "сохранён" : "нет ключа", d["ready"].b)) {
            AdminSteps(steps: ["[Certificates, Identifiers & Profiles → Keys](https://developer.apple.com/account/resources/authkeys/list) → «+».",
                               "Имя «Torgana Push», галочка **Apple Push Notifications service (APNs)** → Continue → Register.",
                               "Скачайте файл AuthKey_….p8 (его дают один раз), откройте в Блокноте и вставьте ниже целиком. Key ID — рядом с ключом.",
                               "Team ID — [Membership details](https://developer.apple.com/account#MembershipDetailsCard)."])
            AdminField(label: "Team ID", text: $team, placeholder: "10 символов")
            AdminField(label: "Key ID", text: $keyId, placeholder: "10 символов")
            AdminField(label: "Ключ .p8", text: $key, placeholder: d["hasKey"].b ? "сохранён — оставьте пустым, чтобы не менять" : "-----BEGIN PRIVATE KEY-----", lines: 4, mono: true)
            AdminField(label: "Bundle ID приложения", text: $topic)
            AdminSave { await ctx.act("PUT", "/api/admin/apns", ["teamId": .string(team), "keyId": .string(keyId), "key": .string(key), "topic": .string(topic)], ok: "Ключ сохранён"); key = "" }
            if d["ready"].b {
                AdminSave(title: "Проверить на моём iPhone", kind: .soft) { await ctx.act("/api/admin/apns/test", ok: "Отправили — посмотрите на iPhone") }
                Button("Удалить ключ") {
                    ctx.confirm.wrappedValue = AdminConfirm(title: "Удалить ключ Apple?", text: "Push в приложение перестанут приходить, ссылки torgana.ru перестанут открываться в приложении.", button: "Удалить", destructive: true) {
                        await ctx.act("PUT", "/api/admin/apns", ["clear": .bool(true)], ok: "Ключ удалён")
                    }
                }
                .buttonStyle(TButton(kind: .line, height: 46))
            }
            Text("Проверка придёт на iPhone, где открыто приложение Торгана под вашим аккаунтом и разрешены уведомления\(d["mine"].n > 0 ? " (у вас: \(d["mine"].n))" : "").")
                .font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            if d["lastError"].present {
                Text("Последняя ошибка Apple (\(Fmt.dayTime(d["lastError"]?["at"].double))): \(d["lastError"]?["text"].s ?? "")").font(.on(12.5)).foregroundStyle(T.danger)
            }
        }
    }
}

/// Поиск и статистика: Вебмастер, Search Console, Метрика, ключ Яндекс Карт; как подключить; IndexNow.
struct AdminSeoView: View {
    var body: some View {
        AdminPage(title: "Поиск и статистика", icon: "magnifyingglass", tone: .gray, load: { try await API.shared.get("/api/admin/seo") }) { d, ctx in
            SeoForm(s: d["seo"] ?? .null, ctx: ctx)
            AdminPanel(title: "Как подключить") {
                AdminSteps(steps: [
                    "**Вебмастер.** На [webmaster.yandex.ru](https://webmaster.yandex.ru) добавьте сайт https://torgana.ru → способ «Мета-тег» → скопируйте код сюда и сохраните → нажмите «Проверить» в Вебмастере.",
                    "**Карта сайта.** В Вебмастере: «Индексирование → Файлы Sitemap» → добавьте \(d["sitemap"].s). Она обновляется сама.",
                    "**Яндекс Товары.** В Вебмастере: «Товары и цены → Фиды» → «Добавить фид» → \(d["feed"].s). Фид обновляется раз в час.",
                    "**Метрика.** На [metrika.yandex.ru](https://metrika.yandex.ru) создайте счётчик для torgana.ru без Вебвизора → номер счётчика — сюда.",
                    "**Mail.ru.** Права подтверждаются файлом в корне сайта (он уже на месте). В [Вебмастере Mail.ru](https://webmaster.mail.ru) добавьте ту же карту сайта.",
                    "**Google.** По желанию: Search Console → «Тег HTML» → код сюда, затем добавьте ту же карту сайта.",
                    "**Карта объявлений.** В [Кабинете разработчика Яндекса](https://developer.tech.yandex.ru) → «Подключить API» → «JavaScript API и HTTP Геокодер» → в ограничениях укажите сайт torgana.ru → ключ сюда."])
                AdminCopyRow(text: d["robots"].s)
                let x = d["indexnow"]
                Text(AdminText.md("**IndexNow** — Яндекс узнаёт о новых, изменённых и снятых объявлениях за минуты, настраивать ничего не нужно. "
                    + (x?["on"].b == true ? (x?["lastAt"].present == true ? "Последняя отправка — \(Fmt.dayTime(x?["lastAt"].double)), адресов: \(x?["lastCount"].n ?? 0). Всего отправлено: \(x?["sent"].n ?? 0)." : "Первая отправка — в ближайшие минуты.")
                       + ((x?["error"].s ?? "").isEmpty ? "" : " Ошибка: \(x?["error"].s ?? "")") : "Включится на настоящем адресе сайта (https).")))
                    .font(.on(13.5)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct SeoForm: View {
    let ctx: AdminPageCtx
    @State private var yandex: String
    @State private var google: String
    @State private var metrika: String
    @State private var maps: String
    init(s: JSONValue, ctx: AdminPageCtx) {
        self.ctx = ctx
        _yandex = State(initialValue: s["yandex"].s); _google = State(initialValue: s["google"].s)
        _metrika = State(initialValue: s["metrika"].s); _maps = State(initialValue: s["mapsKey"].s)
    }
    var body: some View {
        AdminPanel(title: "Подключение") {
            AdminField(label: "Яндекс.Вебмастер — код подтверждения", text: $yandex, placeholder: "например 1a2b3c4d5e6f7a8b", help: "Можно вставить весь тег <meta name=\"yandex-verification\" …> — возьмём код сами.")
            AdminField(label: "Google Search Console — код подтверждения", text: $google, placeholder: "необязательно")
            AdminField(label: "Яндекс.Метрика — номер счётчика", text: $metrika, placeholder: "например 98765432", help: "Счётчик включается только у тех, кто нажал «Хорошо» в плашке cookie. Вебвизор выключен.", keyboard: .numberPad)
            AdminField(label: "Яндекс Карты — ключ JavaScript API", text: $maps, placeholder: "например 0a1b2c3d-…", help: "С ключом в поиске появляется переключатель «Список | Карта». Без ключа карты нет.")
            AdminSave { await ctx.act("PUT", "/api/admin/seo", ["yandex": .string(yandex), "google": .string(google), "metrika": .string(metrika), "mapsKey": .string(maps)], ok: "Сохранено") }
        }
    }
}

import SwiftUI

// Модерация → «Почта» (renderMailAdmin сайта): подключение SMTP, коды по почте, тестовое письмо, аватарка отправителя,
// последние письма.
struct AdminMailView: View {
    var body: some View {
        AdminPage(title: "Почта", icon: "envelope.fill", tone: .gray, load: { try await API.shared.get("/api/admin/mail") }) { d, ctx in
            let c = d["config"] ?? .null, st = d["stats"] ?? .null
            AdminTiles(items: [(c["ready"].b ? "Подключена" : "Нет", c["ready"].b ? "письма уходят с \(c["from"].s)" : "письма не отправляются"),
                               (Fmt.number(st["sent"].n), "отправлено за 30 дней"), (Fmt.number(st["pending"].n), "в очереди"), (Fmt.number(st["failed"].n), "не доставлено")])
            if !c["ready"].b {
                AdminBanner(text: "**Почта не подключена.** Пока её нет, на сайте скрыты «Забыли пароль?» и подтверждение email, письма о сообщениях и решениях модерации не уходят.")
            }
            MailForm(c: c, ctx: ctx)
            MailCodes(on: d["codes"].b, ready: c["ready"].b, ctx: ctx)
            MailTest(ready: c["ready"].b, ctx: ctx)
            let domain = String((c["from"].s.isEmpty ? "no-reply@torgana.ru" : c["from"].s).split(separator: "@").last ?? "torgana.ru")
            let from = c["from"].s.isEmpty ? "no-reply@\(domain)" : c["from"].s
            AdminPanel(title: "Аватарка отправителя", sub: "Картинку рядом с письмом каждая почта берёт из своего источника. Сайт сам её не передаёт: подключите один раз в каждой почте, затем проверьте тестовым письмом.") {
                AdminSteps(steps: ["**Mail.ru** — [postmaster.mail.ru](https://postmaster.mail.ru/): добавить домен \(domain), «Настройки» → «Изменить аватар», загрузить картинку 180×180. Действует на весь домен после модерации Mail.ru.",
                                   "**Яндекс Почта** — портрет Яндекс ID ящика \(from) в Яндекс 360: [id.yandex.ru](https://id.yandex.ru/) → фото, картинка 512×512. Яндекс не обещает показ для писем через сторонний сервис отправки — проверьте письмом.",
                                   "**Gmail** — Google-аккаунт на адрес \(from) («Использовать существующий адрес» при регистрации), фото профиля — та же картинка. Появляется через несколько дней."])
            }
            AdminPanel(title: "Последние письма") {
                if st["recent"].arr.isEmpty { Text("Писем пока не было.").font(.on(14)).foregroundStyle(T.muted) }
                ForEach(st["recent"].arr.indices, id: \.self) { i in
                    let r = st["recent"].arr[i]
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(Text(Self.kind[r["kind"].s] ?? r["kind"].s).bold()) · \(r["to_email"].s)").font(.on(14)).foregroundStyle(T.text)
                            Text("\(Fmt.dayTime(r["created_at"].double))\(r["last_error"].s.isEmpty ? "" : " · \(r["last_error"].s)")").font(.on(12.5)).foregroundStyle(T.muted)
                        }
                        Spacer(minLength: 6)
                        AdminBadge(text: ["pending": "в очереди", "sent": "отправлено", "failed": "не доставлено"][r["status"].s] ?? r["status"].s, ok: r["status"].s == "sent")
                    }
                    if i < st["recent"].arr.count - 1 { Divider().overlay(T.line) }
                }
            }
        }
    }

    static let kind = ["device": "Код для модерации", "ops": "Владельцу о сбое", "verify": "Подтверждение email", "reset": "Восстановление пароля", "message": "Новое сообщение",
                       "moderation": "Модерация", "support": "Ответ поддержки", "account": "Блокировка аккаунта", "mod": "Модератору о новом", "billing": "Оплата и тарифы",
                       "code": "Код подтверждения", "test": "Проверка"]
}

private struct MailForm: View {
    let ctx: AdminPageCtx
    @State private var host: String
    @State private var port: String
    @State private var security: String
    @State private var user: String
    @State private var pass = ""
    @State private var from: String
    @State private var fromName: String
    @State private var replyTo: String
    private let hasPass: Bool
    let hasKey: Bool
    @State private var key = ""

    init(c: JSONValue, ctx: AdminPageCtx) {
        self.ctx = ctx; hasPass = c["hasPass"].b; hasKey = c["hasKey"].b
        _host = State(initialValue: c["host"].s); _port = State(initialValue: c["port"].s); _security = State(initialValue: c["security"].s.isEmpty ? "starttls" : c["security"].s)
        _user = State(initialValue: c["user"].s); _from = State(initialValue: c["from"].s); _fromName = State(initialValue: c["fromName"].s); _replyTo = State(initialValue: c["replyTo"].s)
    }

    var body: some View {
        AdminPanel(title: "Подключение") {
            // Selectel закрывает исходящий порт 465 — SMTP.BZ подключаем через 2525 со STARTTLS.
            Button("Заполнить для SMTP.BZ") {
                host = "connect.smtp.bz"; port = "2525"; security = "starttls"
                if from.isEmpty { from = "no-reply@torgana.ru" }
                if fromName.isEmpty { fromName = "Торгана" }
            }
            .buttonStyle(TButton(kind: .soft, height: 38, full: false))
            AdminField(label: "Сервер SMTP", text: $host, placeholder: "connect.smtp.bz")
            AdminField(label: "Порт", text: $port, placeholder: "2525", keyboard: .numberPad)
            AdminPick(label: "Шифрование", options: [("ssl", "SSL (обычно порт 465)"), ("starttls", "STARTTLS (порт 587 или 2525)")], value: $security)
            AdminField(label: "Логин", text: $user, placeholder: "Логин из личного кабинета SMTP.BZ")
            AdminField(label: "Пароль", text: $pass, placeholder: hasPass ? "Сохранён — оставьте пустым, чтобы не менять" : "Пароль SMTP из личного кабинета", secure: true)
            AdminField(label: "Адрес отправителя", text: $from, placeholder: "no-reply@torgana.ru", keyboard: .emailAddress)
            AdminField(label: "Имя отправителя", text: $fromName, placeholder: "Торгана")
            AdminField(label: "Ответы на письма — на адрес", text: $replyTo, placeholder: AppState.shared.config?.supportEmail ?? "support@torgana.ru",
                       help: "Если человек ответит на уведомление, письмо придёт сюда, а не на адрес отправителя. По умолчанию — адрес поддержки.", keyboard: .emailAddress)
            AdminField(label: "Ключ API SMTP.BZ", text: $key, placeholder: hasKey ? "Сохранён — оставьте пустым, чтобы не менять" : "Ключ из личного кабинета SMTP.BZ",
                       help: "С ключом сайт узнаёт, что письмо вернулось, и сразу говорит человеку: «Такого ящика нет — проверьте адрес».", secure: true)
            AdminSave {
                await ctx.act("PUT", "/api/admin/mail", ["apiKey": .string(key), "host": .string(host), "port": .string(port), "security": .string(security), "user": .string(user), "pass": .string(pass),
                                                       "from": .string(from), "fromName": .string(fromName), "replyTo": .string(replyTo)], ok: "Сохранено. Отправьте тестовое письмо, чтобы проверить.")
                pass = ""; key = ""
                await AppState.shared.loadConfig()
            }
        }
    }
}

private struct MailCodes: View {
    let ready: Bool
    let ctx: AdminPageCtx
    @State private var on: Bool
    init(on: Bool, ready: Bool, ctx: AdminPageCtx) { self.ready = ready; self.ctx = ctx; _on = State(initialValue: on) }

    var body: some View {
        AdminPanel(title: "Коды по почте") {
            AdminToggle(title: "Спрашивать код из письма", sub: "6 цифр при регистрации и входе с неподтверждённой почтой, код для входа в модерацию с нового устройства",
                        on: Binding(get: { on }, set: { v in change(v) })).disabled(!ready)
            if !on {
                AdminBanner(text: ready ? "Коды выключены: регистрация и вход — без кода, модерация — без подтверждения устройства. Включите, когда тестовое письмо дойдёт до почты."
                                        : "Почта не подключена — коды не отправить, поэтому они выключены.")
            }
        }
    }

    private func change(_ v: Bool) {
        let save = { (value: Bool) -> Void in
            Task { on = value; await ctx.act("PUT", "/api/admin/mail/codes", ["on": .bool(value)], ok: value ? "Коды включены" : "Коды выключены") }
        }
        if v {
            ctx.confirm.wrappedValue = AdminConfirm(title: "Включить коды по почте?", text: "Убедитесь, что тестовое письмо дошло: иначе новые пользователи не смогут зарегистрироваться, а вы — войти в модерацию с нового устройства.", button: "Включить") { save(true) }
        } else { save(false) }
    }
}

private struct MailTest: View {
    let ready: Bool
    let ctx: AdminPageCtx
    @State private var to = AppState.shared.me?.email ?? ""
    var body: some View {
        AdminPanel(title: "Проверка", sub: "Отправим тестовое письмо сразу, минуя очередь, и покажем ответ почтового сервиса.") {
            AdminField(label: "Кому", text: $to, keyboard: .emailAddress)
            AdminSave(title: "Отправить", kind: .accent) { await ctx.act("/api/admin/mail/test", ["to": .string(to)], ok: "Письмо отправлено на \(to)") }.disabled(!ready)
        }
    }
}

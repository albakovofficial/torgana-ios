import SwiftUI

// Модерация → «Копии и безопасность» (renderBackupAdmin сайта): копия в облако Selectel, состояние и проверка копий,
// сервер, свои устройства. И «Вход в модерацию» (viewDevice): подтверждение устройства кодом из письма.
struct AdminBackupView: View {
    @State private var poll: Double?
    var body: some View {
        AdminPage(title: "Копии и безопасность", icon: "lock.shield.fill", tone: .gray, poll: poll, load: {
            async let b: JSONValue = API.shared.get("/api/admin/backup")
            async let dev: JSONValue = API.shared.get("/api/admin/devices")
            let (x, y) = try await (b, dev)
            return .object(["b": x, "dev": y])
        }) { all, ctx in
            let d = all["b"] ?? .null
            let owner = AppState.shared.me?.isOwner == true || !(d["server"]?["owner"].present ?? false)
            BackupForm(c: d["config"] ?? .null, ready: d["ready"].b, owner: owner, ctx: ctx)
            AdminPanel(title: "Состояние копий") {
                lastLine(d)
                if let v = d["verify"], !v.isNull { verifyLine(v) }
                AdminSave(title: "Сделать копию сейчас", kind: .accent) {
                    await ctx.act("/api/admin/backup/run", ok: "Копия началась — это займёт от минуты до нескольких")
                }
                .disabled(!d["ready"].b || d["running"].present)
                AdminSave(title: "Проверить копию", kind: .soft) { await ctx.act("/api/admin/backup/verify", ok: "Проверка готова") }
                    .disabled(!d["ready"].b || !d["lastOk"].present)
                Text("«Проверить копию» скачивает последнюю копию базы из облака, проверяет её целостность, сравнивает с сайтом и сверяет несколько фото. В облаке уже \(Fmt.number(d["uploaded"]?["n"].n ?? 0)) фото и видео (\(AdminText.bytes(d["uploaded"]?["b"].double ?? 0))).")
                    .font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                DisclosureGroup("Как получить ключи в Selectel") {
                    AdminSteps(steps: ["Панель Selectel → «Объектное хранилище» → создайте **приватный** контейнер, например torgana-backup.",
                                       "«Управление доступом» → «Сервисные пользователи» → добавьте пользователя с ролью «Пользователь объектного хранилища» для этого проекта.",
                                       "У пользователя → «S3-ключи» → «Добавить ключ»: Access key и Secret key — сюда.",
                                       "Адрес и регион — в настройках контейнера (например, s3.ru-1.storage.selcloud.ru, регион ru-1)."]).padding(.top, 8)
                }
                .font(.on(14, .semibold)).tint(T.text)
            }
            .onAppear { poll = d["running"].present ? 3 : nil }
            .onChange(of: d["running"].present) { _, run in poll = run ? 3 : nil }
            server(d["server"] ?? .null)
            devices(all["dev"]?["items"].arr ?? [], ctx)
        }
    }

    @ViewBuilder private func lastLine(_ d: JSONValue) -> some View {
        if let r = d["running"], !r.isNull {
            AdminState(kind: .run, title: "Делаем копию…", sub: "\(r["step"].s.isEmpty ? "база" : r["step"].s) · начали \(AdminTime.hm(r["at"].double))")
        } else if let l = d["last"], !l.isNull {
            if l["ok"].b {
                AdminState(kind: .ok, title: "Последняя копия — \(Fmt.dayTime(l["at"].double))",
                           sub: "база \(AdminText.bytes(l["dbSize"].double ?? 0)) · \(l["files"].n > 0 ? "новых фото и видео: \(Fmt.number(l["files"].n)) (\(AdminText.bytes(l["bytes"].double ?? 0)))" : "новых фото не было") · \(l["seconds"].n) с")
            } else {
                AdminState(kind: .bad, title: "Копия не сделана — \(Fmt.dayTime(l["at"].double))", sub: l["error"].s)
            }
        } else {
            AdminState(kind: .plain, title: "Копий в облаке ещё не было", sub: d["ready"].b ? "Первая — сегодня ночью или по кнопке «Сделать копию сейчас»" : "Укажите хранилище выше")
        }
    }

    private func verifyLine(_ v: JSONValue) -> some View {
        let c = v["copy"], l = v["live"], p = v["photos"]
        let title: String = "\(v["ok"].b ? "Копия проверена" : "Проверка нашла расхождения") — \(Fmt.dayTime(v["at"].double))"
        let copy: String = "копия от \(Fmt.dayTime(v["made"].double)) (\(AdminText.bytes(v["size"].double ?? 0))), всего копий базы: \(v["copies"].n)."
        let inCopy: String = " В копии: \(Fmt.number(c["users"].n)) польз., \(Fmt.number(c["listings"].n)) объявл., \(Fmt.number(c["messages"].n)) сообщ.;"
        let live: String = " на сайте сейчас: \(Fmt.number(l["users"].n)), \(Fmt.number(l["listings"].n)), \(Fmt.number(l["messages"].n))."
        let photos: String = " Фото: проверено \(p["ok"].n) из \(p["checked"].n), в облаке \(Fmt.number(p["total"].n))."
        return AdminState(kind: v["ok"].b ? .ok : .bad, title: title, sub: copy + inCopy + live + photos)
    }

    private func server(_ sv: JSONValue) -> some View {
        let disk = sv["disk"]
        let free: Double = disk["free"].double ?? 0, total: Double = disk["total"].double ?? 0
        let used: Int? = disk.present ? Int(((1 - free / max(1, total)) * 100).rounded()) : nil
        let diskText: String = used.map { "\(AdminText.bytes(free)) из \(AdminText.bytes(total)) (занято \($0)%)" } ?? "—"
        let local: String = sv["localBackup"].present ? Fmt.dayTime(sv["localBackup"].double) : "нет данных"
        let errs: String = "\(sv["errorsHour"].n) / \(sv["errorsDay"].n)"
        let mail: String = sv["mail"].b ? (sv["owner"].s.isEmpty ? "первому модератору" : sv["owner"].s) : "почта не подключена"
        let rows: [(String, String, Color?)] = [("Свободно на диске", diskText, (used ?? 0) > 90 ? T.danger : nil), ("Копия на самом сервере", local, nil),
                                                ("Ошибок за час / сутки", errs, sv["errorsHour"].n >= 5 ? T.warn : nil), ("Письма о сбоях", mail, nil)]
        return AdminPanel(title: "Сервер") {
            AdminKV(rows: rows)
            ForEach(sv["lastErrors"].arr.indices, id: \.self) { i in
                let e = sv["lastErrors"].arr[i]
                Text("\(Text(AdminTime.hm(e["at"].double)).bold()) \(e["msg"].s)").font(.system(size: 12, design: .monospaced)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true)
            }
            Text("Сервер пишет владельцу, если копия не сделана, на диске меньше 2 ГБ, копия на сервере старше суток или за 10 минут больше 10 ошибок. Доступность сайта снаружи каждые 5 минут проверяет GitHub — при падении придёт письмо от GitHub.")
                .font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func devices(_ items: [JSONValue], _ ctx: AdminPageCtx) -> some View {
        AdminPanel(title: "Мои устройства", sub: "Когда защита включена, модерация открывается только на подтверждённых устройствах: на новом — код из письма. Устройство помним 30 дней. Включается защита первым подтверждённым кодом.") {
            if items.isEmpty {
                Text(AppState.shared.config?.mail == true ? "Подтверждённых устройств нет." : "Почта не подключена — коды не отправить, поэтому модерация пока открывается без кода.")
                    .font(.on(14)).foregroundStyle(T.muted)
            }
            ForEach(items.indices, id: \.self) { i in
                let x = items[i]
                HStack(spacing: 10) {
                    Image(systemName: x["label"].s.contains("iPhone") || x["label"].s.contains("Android") ? "iphone" : "laptopcomputer").foregroundStyle(T.accent).frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(x["label"].s)\(x["current"].b ? " · это устройство" : "")").font(.on(14.5, .bold)).foregroundStyle(T.text)
                        Text("\(x["ip"].s.isEmpty ? "" : "IP \(x["ip"].s) · ")заходили \(Fmt.dayTime(x["lastAt"].double)) · до \(Fmt.day(x["until"].double))").font(.on(12.5)).foregroundStyle(T.muted)
                    }
                    Spacer(minLength: 0)
                    Button(x["current"].b ? "Выйти" : "Забыть") { Task { await ctx.act("DELETE", "/api/admin/devices/\(x["id"].s)", ok: "Устройство забыто") } }
                        .buttonStyle(TButton(kind: .line, height: 34, full: false)).font(.on(13, .semibold))
                }
            }
        }
    }
}

private struct BackupForm: View {
    let ready: Bool
    let owner: Bool
    let ctx: AdminPageCtx
    @State private var endpoint: String
    @State private var bucket: String
    @State private var region: String
    @State private var access: String
    @State private var secret = ""
    @State private var prefix: String
    private let hasSecret: Bool

    init(c: JSONValue, ready: Bool, owner: Bool, ctx: AdminPageCtx) {
        self.ready = ready; self.owner = owner; self.ctx = ctx; hasSecret = c["hasSecret"].b
        _endpoint = State(initialValue: c["endpoint"].s); _bucket = State(initialValue: c["bucket"].s); _region = State(initialValue: c["region"].s)
        _access = State(initialValue: c["accessKey"].s); _prefix = State(initialValue: c["prefix"].s)
    }

    var body: some View {
        AdminPanel(title: "Копия в облако Selectel", sub: "Каждую ночь с 3:00 до 6:00 по Москве база (сжатая, хранится 30 дней) и новые фото и видео уходят в объектное хранилище. Даже если сервер сломается целиком, всё восстановится из облака.") {
            AdminField(label: "Адрес хранилища (S3)", text: $endpoint, placeholder: "s3.ru-1.storage.selcloud.ru", disabled: !owner)
            AdminField(label: "Контейнер", text: $bucket, placeholder: "torgana-backup", disabled: !owner)
            AdminField(label: "Регион", text: $region, placeholder: "ru-1", disabled: !owner)
            AdminField(label: "Access key", text: $access, disabled: !owner)
            AdminField(label: "Secret key", text: $secret, placeholder: hasSecret ? "сохранён — оставьте пустым, чтобы не менять" : "", secure: true, disabled: !owner)
            AdminField(label: "Папка в контейнере", text: $prefix, placeholder: "torgana", help: "При сохранении проверим доступ: запишем и удалим маленький файл.", disabled: !owner)
            if owner {
                AdminSave(title: "Сохранить и проверить") {
                    await ctx.act("PUT", "/api/admin/backup", ["endpoint": .string(endpoint), "bucket": .string(bucket), "region": .string(region), "accessKey": .string(access),
                                                             "secretKey": .string(secret), "prefix": .string(prefix)], ok: "Хранилище подключено — доступ проверен")
                    secret = ""
                }
                if ready {
                    Button("Отключить") {
                        ctx.confirm.wrappedValue = AdminConfirm(title: "Отключить копию в облако?", text: "Новые копии перестанут уходить в хранилище. Уже сделанные останутся в Selectel.", button: "Отключить", destructive: true) {
                            await ctx.act("PUT", "/api/admin/backup", ["clear": .bool(true)], ok: "Отключено")
                        }
                    }
                    .buttonStyle(TButton(kind: .line, height: 46))
                }
            } else {
                Text("Ключи хранилища меняет только владелец сайта.").font(.on(13)).foregroundStyle(T.muted)
            }
        }
    }
}

/// Вход в модерацию с нового устройства: код из письма. Ниже — что стало с письмом.
struct AdminDeviceView: View {
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var app: AppState
    @State private var st: JSONValue?
    @State private var code = ""
    @State private var sent = false
    @State private var busy = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageCover(title: st?["armed"].b == false ? "Защита модерации" : "Вход в модерацию", icon: "lock.shield.fill", tone: .blue)
                if let st {
                    let email = st["email"].s.isEmpty ? "вашу почту" : st["email"].s
                    Text(st["armed"].b ? "Это устройство мы видим впервые. Чтобы модерацию не открыл никто, кроме вас, — даже зная пароль, — пришлём код на \(email). Устройство запомним на 30 дней."
                                       : "Пришлём код на \(email). Когда введёте его, модерация на новых устройствах будет открываться только по коду из письма — даже если кто-то узнает пароль. Это устройство запомним на 30 дней.")
                        .font(.on(15)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true)
                    if sent {
                        TextField("Код из письма", text: $code).keyboardType(.numberPad).textContentType(.oneTimeCode)
                            .font(.on(24, .heavy)).multilineTextAlignment(.center).modifier(InputBox())
                            .onChange(of: code) { _, v in code = String(v.filter(\.isNumber).prefix(6)); if code.count == 6 { Task { await verify() } } }
                        Button { Task { await verify() } } label: { if busy { ProgressView().tint(.white) } else { Text("Подтвердить") } }
                            .buttonStyle(TButton(kind: .accent)).disabled(code.count != 6 || busy)
                        Button("Отправить код ещё раз") { Task { await send() } }.buttonStyle(TButton(kind: .soft))
                    } else {
                        Button { Task { await send() } } label: { if busy { ProgressView().tint(.white) } else { Label("Отправить код", systemImage: "envelope") } }
                            .buttonStyle(TButton(kind: .dark)).disabled(busy)
                    }
                    letter(st["letter"])
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(40)
                }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .sitePage()
        .task {
            await load()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2.5))
                if st?["letter"]?["status"].s == "pending" { await load() }
            }
        }
    }

    @ViewBuilder private func letter(_ l: JSONValue?) -> some View {
        if let l, !l.isNull {
            if l["status"].s == "sent" {
                AdminState(kind: .ok, title: "Письмо отправлено в \(AdminTime.hm(l["sentAt"].double))", sub: "Почтовый сервис его принял. Если письма нет пару минут — посмотрите «Спам» и «Рассылки», найдите «код для входа в модерацию».")
            } else if !l["error"].s.isEmpty {
                AdminState(kind: .bad, title: l["status"].s == "failed" ? "Письмо не отправлено" : "Письмо пока не ушло — пробуем ещё раз (попытка \(l["attempts"].n))", sub: "Ответ почтового сервиса: \(l["error"].s)")
            } else {
                AdminState(kind: .run, title: "Отправляем письмо…", sub: "Обычно это несколько секунд.")
            }
        }
    }

    private func load() async {
        guard let s: JSONValue = try? await API.shared.get("/api/admin/device") else { return }
        st = s
        if s["letter"].present, (s["letter"]?["createdAt"].double ?? 0) > AdminSupportText.now - 900_000 { sent = true }
        if s["confirmed"].b || (s["trusted"].b && s["armed"].b) { nav.replaceTop(.admin(.hub)) }
    }

    private func send() async {
        busy = true; defer { busy = false }
        do { _ = try await API.shared.post("/api/admin/device/send", [String: String](), as: JSONValue.self); sent = true; try? await Task.sleep(for: .seconds(0.8)); await load() }
        catch { if !error.isCancellation { app.show(error.userMessage(), bad: true) } }
    }

    private func verify() async {
        guard !busy else { return }
        busy = true; defer { busy = false }
        do {
            _ = try await API.shared.post("/api/admin/device/verify", ["code": code], as: JSONValue.self)
            Haptic.success(); app.show(st?["armed"].b == false ? "Защита включена — это устройство подтверждено на 30 дней" : "Устройство подтверждено на 30 дней")
            nav.replaceTop(.admin(.hub))
        } catch { code = ""; if !error.isCancellation { app.show(error.userMessage(), bad: true) } }
    }
}

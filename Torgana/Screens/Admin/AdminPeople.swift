import SwiftUI

// «Люди» модерации: вкладки раздела, «Сделки» (renderRepAdmin сайта), «Чаты» (admin-chats.js): дела «позвали поддержку»
// и рассылки, переписка целиком — модератор подключается от имени «Поддержки Торганы», решает дело, блокирует.

extension Nav {
    /// Заменить верхний экран вкладки (переключение вкладок раздела не копит стопку).
    func replaceTop(_ route: Route) {
        var p = paths[tab] ?? []
        if !p.isEmpty { p.removeLast() }
        p.append(route)
        paths[tab] = p
    }
}

/// Вкладки «Люди»: Люди · Сделки · Чаты · Поддержка · Бизнес — с числами из /api/admin/stats.
/// local — что экран переключает сам (у «Людей» — фильтр «Бизнес»).
struct AdminPeopleTabs: View {
    let current: String
    var local: ((String) -> Void)? = nil
    @EnvironmentObject private var nav: Nav
    @State private var counts: [String: Int] = [:]

    var body: some View {
        AdminTabRows(items: [("users", "Люди", 0), ("chats", "Чаты", counts["chats"] ?? 0), ("support", "Поддержка", counts["support"] ?? 0),
                             ("rep", "Сделки и отзывы", counts["rep"] ?? 0), ("biz", "Бизнес", counts["biz"] ?? 0)], current: current) { k in
            if let local, ["users", "biz"].contains(k), ["users", "biz"].contains(current) { local(k); return }
            switch k {
            case "rep": nav.replaceTop(.admin(.trades))
            case "chats": nav.replaceTop(.admin(.chats))
            case "support": nav.replaceTop(.admin(.support))
            case "biz": nav.replaceTop(.admin(.users(.biz)))
            default: nav.replaceTop(.admin(.users(.all)))
            }
        }
        .task { counts = (try? await API.shared.get("/api/admin/stats", as: [String: Int].self)) ?? [:] }
    }
}

// MARK: - Сделки и отзывы (21.12: отзывы о продавце и ответы продавцов — до публикации)

struct AdminTradesView: View {
    @EnvironmentObject private var nav: Nav

    var body: some View {
        AdminPage(title: "Сделки и отзывы", load: { try await API.shared.get("/api/admin/trades") }) { d, ctx in
            AdminPeopleTabs(current: "rep")
            // Как на сайте: сначала то, что ждёт решения; пустые списки — одной строкой.
            let issues = d["issues"].arr, reviews = d["reviews"].arr, deals = d["deals"].arr, sales = d["sales"].arr
            if !issues.isEmpty {
                AdminPanel(title: "Жалобы по сделкам · \(issues.count)") { ForEach(issues.indices, id: \.self) { i in issue(issues[i], ctx) } }
            }
            if !reviews.isEmpty {
                AdminPanel(title: "Отзывы и ответы на проверке · \(reviews.count)", sub: "Опубликуйте или отклоните с причиной — её увидит автор.") {
                    ForEach(reviews.indices, id: \.self) { i in review(reviews[i], ctx) }
                }
            }
            if !deals.isEmpty {
                AdminPanel(title: "Подозрительные сделки · \(deals.count)", sub: "Обе стороны подтвердили сделку, но она пока не засчитана в оценку продавца.") {
                    ForEach(deals.indices, id: \.self) { i in deal(deals[i], ctx) }
                }
            }
            if !sales.isEmpty {
                AdminPanel(title: "Подозрительные продажи · \(sales.count)", sub: "Счётчик «Продано на Торгане» растёт, а покупатели не подтверждают.") {
                    ForEach(sales.indices, id: \.self) { i in salesCheck(sales[i], ctx) }
                }
            }
            let none = [issues.isEmpty ? "жалобы по сделкам" : nil, reviews.isEmpty ? "отзывы и ответы" : nil, deals.isEmpty ? "подозрительные сделки" : nil, sales.isEmpty ? "подозрительные продажи" : nil].compactMap { $0 }
            if none.count == 4 {
                EmptyState(icon: "checkmark.circle", title: "Всё разобрано", text: "Жалобы по сделкам, отзывы и подозрительные сделки появятся здесь.")
            } else if !none.isEmpty {
                Label("Разобрано: \(none.joined(separator: ", "))", systemImage: "checkmark").labelStyle(TightLabel()).font(.on(14)).foregroundStyle(T.muted)
            }
        }
    }

    private func who(_ x: JSONValue?) -> some View {
        Button { if let id = x?["id"]?.int { nav.push(.admin(.user(id))) } } label: {
            Text("\(Text(x?["name"].s ?? "—").foregroundStyle(T.accent).bold()) \(x?["email"].s ?? "")").font(.on(13.5)).foregroundStyle(T.muted).multilineTextAlignment(.leading)
        }
        .buttonStyle(.plain)
    }

    private func issue(_ x: JSONValue, _ ctx: AdminPageCtx) -> some View {
        let id = x["id"].n
        return VStack(alignment: .leading, spacing: 6) {
            Text(x["reason"].s).font(.on(15.5, .bold)).foregroundStyle(T.text)
            Text("«\(x["title"].s)» · \(Fmt.dayTime(x["at"].double))").font(.on(13)).foregroundStyle(T.muted)
            HStack(spacing: 4) { Text("От:").font(.on(13.5)).foregroundStyle(T.muted); who(x["author"]) }
            HStack(spacing: 4) { Text("На \(x["targetRole"].s == "seller" ? "продавца" : "покупателя"):").font(.on(13.5)).foregroundStyle(T.muted); who(x["target"]) }
            if !x["text"].s.isEmpty { Text(x["text"].s).font(.on(14)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true) }
            if !x["reply"].s.isEmpty { Text("\(Text("Объяснение:").bold()) \(x["reply"].s)").font(.on(14)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true) }
            else { Text("Вторая сторона ещё не объяснилась").font(.on(13)).foregroundStyle(T.muted) }
            VStack(spacing: 8) {
                Button("Жалоба верна") {
                    ctx.ask.wrappedValue = ReasonAsk(title: "Подтвердить жалобу", hint: "Увидят обе стороны. Жалоба появится в профиле на год.", url: "/api/admin/issues/\(id)",
                                                     ok: "Подтвердить", reasons: ["Подтверждено перепиской", "Подтверждено фото", "Повторные жалобы на одно и то же"], placeholder: "Что подтвердилось",
                                                     extra: ["decision": .string("confirm")], done: "Жалоба подтверждена")
                }
                .buttonStyle(TButton(kind: .danger, height: 40))
                Button("Не подтвердилась") { Task { await ctx.act("/api/admin/issues/\(id)", ["decision": .string("dismiss")], ok: "Жалоба закрыта") } }
                    .buttonStyle(TButton(kind: .soft, height: 40))
            }
            if let c = x["conversationId"]?.int { Button("Открыть чат") { nav.push(.admin(.chat(c))) }.font(.on(14, .bold)).foregroundStyle(T.accent).buttonStyle(QuietStyle()) }
        }
        .padding(.top, 6)
    }

    private func salesCheck(_ x: JSONValue, _ ctx: AdminPageCtx) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(x["whyText"].s).font(.on(15.5, .bold)).foregroundStyle(T.text)
            HStack(spacing: 4) { Text("Продавец:").font(.on(13.5)).foregroundStyle(T.muted); who(x["seller"]) }
            Text("В счёте \(x["total"].n), подтверждено \(x["confirmed"].n) · \(Fmt.dayTime(x["at"].double))").font(.on(13)).foregroundStyle(T.muted)
            HStack(spacing: 8) {
                Button("Всё в порядке") { Task { await ctx.act("/api/admin/sales/\(x["id"].n)", ["decision": .string("ok")], ok: "Продажи остаются") } }.buttonStyle(TButton(kind: .accent, height: 40))
                Button("Не засчитывать") { Task { await ctx.act("/api/admin/sales/\(x["id"].n)", ["decision": .string("drop")], ok: "Остались только подтверждённые") } }.buttonStyle(TButton(kind: .danger, height: 40))
            }
        }
        .padding(.top, 6)
    }

    /// Отзыв (оценка, метки, текст) или ответ продавца на проверке.
    private func review(_ x: JSONValue, _ ctx: AdminPageCtx) -> some View {
        let id = x["id"].n
        let isReply = x["part"].s == "reply"
        return VStack(alignment: .leading, spacing: 6) {
            if isReply { Text("Ответ продавца").font(.on(15.5, .bold)).foregroundStyle(T.text) } else { StarsRow(value: Double(x["stars"].n), size: 15) }
            Text(Fmt.dayTime(x["at"].double)).font(.on(13)).foregroundStyle(T.muted)
            HStack(spacing: 4) { Text("Покупатель:").font(.on(13.5)).foregroundStyle(T.muted); who(x["author"]) }
            HStack(spacing: 4) { Text("Продавец:").font(.on(13.5)).foregroundStyle(T.muted); who(x["seller"]) }
            let tags = x["tags"].arr.map(\.s)
            if !tags.isEmpty { Text(tags.joined(separator: " · ")).font(.on(13)).foregroundStyle(T.muted) }
            Text(isReply ? x["reply"].s : x["text"].s).font(.on(14.5)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 8) {
                Button("Опубликовать") { Task { await ctx.act("/api/admin/reviews/\(id)", ["decision": .string("ok")], ok: "Опубликовано") } }
                    .buttonStyle(TButton(kind: .accent, height: 40))
                Button("Отклонить") {
                    ctx.ask.wrappedValue = ReasonAsk(title: isReply ? "Отклонить ответ" : "Отклонить отзыв", hint: isReply ? "Причину увидит продавец — он сможет ответить снова." : "Причину увидит автор — он сможет исправить отзыв.",
                                                     url: "/api/admin/reviews/\(id)", ok: "Отклонить", reasons: Stars.rejectReasons, placeholder: "Причина",
                                                     extra: ["decision": .string("reject")], done: "Отклонено")
                }
                .buttonStyle(TButton(kind: .soft, height: 40))
            }
            if let c = x["conversationId"]?.int { Button("Открыть чат") { nav.push(.admin(.chat(c))) }.font(.on(14, .bold)).foregroundStyle(T.accent).buttonStyle(QuietStyle()) }
        }
        .padding(.top, 6)
    }

    private func deal(_ x: JSONValue, _ ctx: AdminPageCtx) -> some View {
        let id = x["id"].n
        return VStack(alignment: .leading, spacing: 6) {
            Text(x["flagText"].s).font(.on(15.5, .bold)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
            Text("«\(x["title"].s)» · \(Fmt.dayTime(x["at"].double))").font(.on(13)).foregroundStyle(T.muted)
            HStack(spacing: 4) { Text("Продавец:").font(.on(13.5)).foregroundStyle(T.muted); who(x["seller"]) }
            HStack(spacing: 4) { Text("Покупатель:").font(.on(13.5)).foregroundStyle(T.muted); who(x["buyer"]) }
            VStack(spacing: 8) {
                Button("Засчитать") { Task { await ctx.act("/api/admin/deals/\(id)", ["decision": .string("count")], ok: "Сделка засчитана") } }
                    .buttonStyle(TButton(kind: .accent, height: 40))
                Button("Не засчитывать") { Task { await ctx.act("/api/admin/deals/\(id)", ["decision": .string("drop")], ok: "Не засчитана") } }
                    .buttonStyle(TButton(kind: .line, height: 40))
            }
            if let c = x["conversationId"]?.int { Button("Открыть чат") { nav.push(.admin(.chat(c))) }.font(.on(14, .bold)).foregroundStyle(T.accent).buttonStyle(QuietStyle()) }
        }
        .padding(.top, 6)
    }
}

// MARK: - Чаты

enum AdminChatText {
    static let side = ["buyer": "Покупатель", "seller": "Продавец"]
    static let risk = ["link": "ссылка", "card": "номер карты", "prepay": "предоплата", "messenger": "мессенджер", "code": "код из СМС"]
    static func kind(_ k: String) -> (String, String, Color) { k == "help" ? ("Зовут на помощь", "headphones", T.accent) : ("Рассылка", "megaphone.fill", T.danger) }
    static func line(_ c: JSONValue) -> String {
        c["kind"].s == "help" ? (c["author"].present ? "\(c["author"]?["name"].s ?? "") позвал(а) поддержку" : "Модератор подключился сам")
            : "\(c["target"]?["name"].s ?? ""): \(c["reason"].s)"
    }
}

struct AdminKindTag: View {
    let kind: String
    var body: some View {
        let (t, ic, tone) = AdminChatText.kind(kind)
        Label(t, systemImage: ic).labelStyle(TightLabel()).font(.on(12, .bold)).foregroundStyle(tone)
            .padding(.horizontal, 9).frame(height: 24).background(Capsule().fill(tone.opacity(0.12)))
    }
}

struct AdminChatsView: View {
    @EnvironmentObject private var nav: Nav
    var body: some View {
        AdminPage(title: "Чаты", poll: 15, load: { try await API.shared.get("/api/admin/chats") }) { d, _ in
            AdminPeopleTabs(current: "chats")
            // По одной строке на переписку — самое срочное дело.
            let convs = d["cases"].arr.reduce(into: [JSONValue]()) { out, c in if !out.contains(where: { $0["conversationId"].n == c["conversationId"].n }) { out.append(c) } }
            if convs.isEmpty {
                EmptyState(icon: "checkmark.circle", title: "Всё разобрано", text: "Сюда попадают чаты, куда позвали поддержку, и рассылки.")
            } else {
                VStack(spacing: 0) {
                    ForEach(convs.indices, id: \.self) { i in
                        if i > 0 { Divider().overlay(T.line) }
                        let c = convs[i]
                        Button { nav.push(.admin(.chat(c["conversationId"].n))) } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                HStack { AdminKindTag(kind: c["kind"].s); Spacer(); Text(Fmt.day(c["at"].double)).font(.on(12.5)).foregroundStyle(T.muted) }
                                Text(c["listing"].s.isEmpty ? "Объявление удалено" : c["listing"].s).font(.on(15, .bold)).foregroundStyle(T.text).lineLimit(1)
                                Text(AdminChatText.line(c)).font(.on(13.5)).foregroundStyle(T.muted).lineLimit(2)
                            }
                            .padding(14).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .panel(radius: 22, padding: 0)
            }
        }
    }
}

/// Переписка для модератора: шапка с объявлением и участниками, дела, сообщения, ответ от имени поддержки.
struct AdminChatView: View {
    let id: Int
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var app: AppState
    @State private var d: JSONValue?
    @State private var error: String?
    @State private var text = ""
    @State private var ask: ReasonAsk?
    @State private var confirm: AdminConfirm?
    @State private var sending = false

    private var joined: Bool { d?["help"].s == "joined" }

    var body: some View {
        VStack(spacing: 0) {
            if let d {
                head(d)
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(d["messages"].arr.indices, id: \.self) { i in bubble(d["messages"].arr[i], d).id(i) }
                        }
                        .padding(16)
                    }
                    .onAppear { proxy.scrollTo(d["messages"].arr.count - 1, anchor: .bottom) }
                    .onChange(of: d["messages"].arr.count) { _, n in withAnimation { proxy.scrollTo(n - 1, anchor: .bottom) } }
                }
                composer
            } else if let error {
                LoadFailed(error: error) { await load() }.padding(20)
                Spacer()
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(T.bg.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .hidesTabBar()
        .task {
            await load()
            while !Task.isCancelled { try? await Task.sleep(for: .seconds(4)); if !Task.isCancelled { await load() } }
        }
        .sheet(item: $ask) { a in ReasonSheet(ask: a) { await load() } }
        .adminConfirm($confirm)
    }

    private func load() async {
        do { d = try await API.shared.get("/api/admin/chats/\(id)"); error = nil }
        catch { if !error.isCancellation && d == nil { self.error = error.userMessage("Не получилось открыть чат") } }
    }

    private func act(_ url: String, _ body: [String: JSONValue] = [:]) async {
        do { _ = try await API.shared.post(url, body, as: JSONValue.self); Haptic.success(); await load() }
        catch { if !error.isCancellation { app.show(error.userMessage(), bad: true) } }
    }

    private func head(_ d: JSONValue) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                BackButton()
                Button { if let l = d["listing"]?["id"]?.int { nav.push(.admin(.listing(l))) } } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(d["listing"]?["title"].s.isEmpty == false ? d["listing"]?["title"].s ?? "" : "Объявление удалено").font(.on(16, .bold)).foregroundStyle(T.text).lineLimit(1)
                        Text("диалог № \(String(d["id"].n))").font(.on(12.5)).foregroundStyle(T.muted)
                    }
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
                if joined {
                    Button("Завершить") {
                        confirm = AdminConfirm(title: "Завершить разговор?", text: "В чате появится строка «Поддержка Торганы завершила разговор». Участники смогут позвать поддержку снова.", button: "Завершить") {
                            await act("/api/admin/chats/\(id)/close")
                        }
                    }
                    .buttonStyle(TButton(kind: .soft, height: 36, full: false))
                } else {
                    Button { Task { await act("/api/admin/chats/\(id)/join") } } label: { Label("Подключиться", systemImage: "headphones") }
                        .buttonStyle(TButton(kind: .accent, height: 36, full: false)).fixedSize()
                }
            }
            HStack(alignment: .top, spacing: 10) { person(d["buyer"], "buyer"); person(d["seller"], "seller") }
            ForEach(d["cases"].arr.filter { $0["kind"].s != "help" }.indices, id: \.self) { i in
                let c = d["cases"].arr.filter { $0["kind"].s != "help" }[i]
                VStack(alignment: .leading, spacing: 8) {
                    HStack { AdminKindTag(kind: c["kind"].s); Text("\(AdminChatText.line(c)) · \(Fmt.dayTime(c["at"].double))").font(.on(13)).foregroundStyle(T.text2) }
                    HStack(spacing: 8) {
                        Button("Снять запрет") { Task { await act("/api/admin/chats/cases/\(c["id"].n)", ["decision": .string("approved")]) } }.buttonStyle(TButton(kind: .accent, height: 36))
                        Button("Закрыть") { Task { await act("/api/admin/chats/cases/\(c["id"].n)", ["decision": .string("dismissed")]) } }.buttonStyle(TButton(kind: .soft, height: 36))
                    }
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.sunken))
        .padding(.horizontal, 12).padding(.top, 6)
    }

    private func person(_ p: JSONValue?, _ side: String) -> some View {
        let hold = p?["holdUntil"].double ?? 0
        let seen = AdminSeen(p?["seen"])
        let note = [AdminSeen.text(seen), "на Торгане с \(Fmt.day(p?["createdAt"].double))",
                    p?["blocked"].b == true ? "заблокирован" : "", hold > Date().timeIntervalSince1970 * 1000 ? "диалоги закрыты" : ""].filter { !$0.isEmpty }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 3) {
            Text(AdminChatText.side[side] ?? "").font(.on(12)).foregroundStyle(T.muted)
            Button { if let uid = p?["id"]?.int { nav.push(.admin(.user(uid))) } } label: {
                Text(p?["name"].s ?? "").font(.on(14.5, .bold)).foregroundStyle(T.text).lineLimit(1)
            }
            .buttonStyle(.plain)
            Text(note).font(.on(12)).foregroundStyle(T.muted).lineLimit(2)
            if p?["blocked"].b != true, let uid = p?["id"]?.int {
                Button { ask = ReasonAsk(title: "Заблокировать \(p?["name"].s ?? "")?", hint: "В чате появится строка о блокировке, писать в него больше нельзя. Объявления скроются из поиска, войти он не сможет.",
                                         url: "/api/admin/chats/\(id)/block", ok: "Заблокировать", reasons: AdminAsk.blockReasons, placeholder: "Причина для пользователя",
                                         extra: ["userId": .number(Double(uid))], done: "Заблокирован") } label: { Label("Заблокировать", systemImage: "nosign") }
                    .buttonStyle(TButton(kind: .line, height: 32)).font(.on(13, .semibold)).padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10).background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.raised))
    }

    @ViewBuilder private func bubble(_ m: JSONValue, _ d: JSONValue) -> some View {
        let side = m["side"].s
        if side == "sys" {
            Text("\(Text(m["body"].s).bold()) · \(AdminTime.hm(m["at"].double))").font(.on(12.5)).foregroundStyle(T.muted)
                .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.vertical, 4)
        } else {
            let sup = side == "support"
            let who = sup ? "Поддержка Торганы" : "\(AdminChatText.side[side] ?? "Сотрудник магазина") · \(d[side]?["name"].s ?? "")"
            HStack {
                if sup { Spacer(minLength: 40) }
                VStack(alignment: .leading, spacing: 4) {
                    Text(who).font(.on(11.5, .bold)).foregroundStyle(sup ? T.accent : T.muted)
                    if let ph = m["photo"]?.string, !ph.isEmpty {
                        RemoteImage(url: API.shared.media(ph)).frame(width: 200, height: 150).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    if !m["body"].s.isEmpty { Text(m["body"].s).font(.on(15)).foregroundStyle(T.text).textSelection(.enabled) }
                    if let r = m["risk"]?.string { Label(AdminChatText.risk[r] ?? r, systemImage: "exclamationmark.triangle").font(.on(12, .bold)).foregroundStyle(T.danger) }
                    Text(AdminTime.hm(m["at"].double)).font(.on(11)).foregroundStyle(T.muted)
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(sup ? T.accentSoft : T.surface))
                if !sup { Spacer(minLength: 40) }
            }
        }
    }

    @ViewBuilder private var composer: some View {
        if joined {
            AdminComposer(text: $text, placeholder: "Сообщение от имени поддержки — увидят оба", sending: sending) {
                let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !body.isEmpty else { return }
                sending = true; text = ""
                do { _ = try await API.shared.post("/api/admin/chats/\(id)/messages", ["body": body], as: JSONValue.self); await load() }
                catch { text = body; if !error.isCancellation { app.show(error.userMessage(), bad: true) } }
                sending = false
            }
        } else {
            Text("Подключитесь, чтобы написать в чат: ваши сообщения увидят оба участника от имени «Поддержки Торганы».")
                .font(.on(13.5)).foregroundStyle(T.muted).multilineTextAlignment(.center).padding(16).frame(maxWidth: .infinity)
                .background(T.bg)
        }
    }
}

enum AdminTime {
    static func hm(_ ms: Double?) -> String {
        guard let ms else { return "" }
        let f = DateFormatter(); f.locale = Locale(identifier: "ru_RU"); f.dateFormat = "HH:mm"
        return f.string(from: Date(timeIntervalSince1970: ms / 1000))
    }
}

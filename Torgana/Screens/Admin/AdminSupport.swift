import SwiftUI

// Модерация → «Поддержка» (admin-support.js сайта, холст «Торгана — поддержка в модерации»): обращения с фильтрами
// и поиском, переписка с быстрыми ответами, «Решено» / «Открыть снова», «Кто пишет» — шторкой.

enum AdminSupportText {
    static func dur(_ ms: Double) -> String {
        let m = max(1, Int((ms / 60000).rounded()))
        return m < 60 ? "\(m) мин" : m < 1440 ? "\(Int((Double(m) / 60).rounded())) ч" : "\(Int((Double(m) / 1440).rounded())) дн"
    }
    static var now: Double { Date().timeIntervalSince1970 * 1000 }
    static func ago(_ t: Double?) -> String { dur(now - (t ?? now)) }
    static func ads(_ n: Int) -> String { "\(Fmt.number(n)) \(Fmt.plural(n, "объявление", "объявления", "объявлений"))" }
    static func state(_ x: JSONValue?) -> String {
        x?["waiting"].b == true ? "ждёт ответа \(ago(x?["waitSince"].double))" : x?["closed"].b == true ? "закрыто" : "отвечено"
    }
}

struct AdminSupportView: View {
    @EnvironmentObject private var nav: Nav
    @State private var filter = "waiting"
    @State private var query = ""
    @State private var key = 0

    var body: some View {
        AdminPage(title: "Поддержка", icon: "person.2.fill", poll: 30, load: {
            try await API.shared.get("/api/admin/support", query: ["f": filter, "q": query.trimmingCharacters(in: .whitespaces)])
        }) { d, _ in
            AdminPeopleTabs(current: "support")
            let waiting = d["counts"]?["waiting"].n ?? 0
            Text(waiting > 0 ? "\(waiting) \(Fmt.plural(waiting, "ждёт", "ждут", "ждут")) ответа · самое старое — \(AdminSupportText.ago(d["oldest"].double))" : "Все ответы даны")
                .font(.on(14)).foregroundStyle(T.muted)
            search
            AdminTabs(items: [("waiting", "Ждут ответа", waiting), ("all", "Все", 0), ("closed", "Закрытые", 0)], current: filter) { k in filter = k; key += 1 }
            if d["items"].arr.isEmpty {
                EmptyState(icon: "bubble.left.and.bubble.right", title: query.isEmpty ? (filter == "waiting" ? "Никто не ждёт" : "Пусто") : "Ничего не нашлось",
                           text: filter == "waiting" ? "Все ответы даны — никто не ждёт." : filter == "closed" ? "Закрытых обращений нет." : "Пользователи пишут в закреплённый диалог «Поддержка Торганы».")
            } else {
                VStack(spacing: 0) {
                    ForEach(d["items"].arr.indices, id: \.self) { i in
                        if i > 0 { Divider().overlay(T.line).padding(.leading, 70) }
                        row(d["items"].arr[i])
                    }
                }
                .panel(radius: 22, padding: 0)
            }
        }
        .id(key)
    }

    private var search: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium)).foregroundStyle(T.muted)
            TextField("Имя, почта или текст", text: $query).font(.on(16)).submitLabel(.search)
                .textInputAutocapitalization(.never).autocorrectionDisabled().onSubmit { key += 1 }
            if !query.isEmpty { Button { query = ""; key += 1 } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(T.faint) }.buttonStyle(.plain) }
        }
        .padding(.horizontal, 16).frame(height: 50)
        .background(Capsule().fill(T.raised))
    }

    private func row(_ x: JSONValue) -> some View {
        let late = x["waiting"].b && AdminSupportText.now - (x["waitSince"].double ?? AdminSupportText.now) >= 3_600_000
        let chip = x["waiting"].b ? "ждёт \(AdminSupportText.ago(x["waitSince"].double))" : x["closed"].b ? "закрыто" : "отвечено"
        let tone: Color = x["waiting"].b ? (late ? T.danger : T.warn) : x["closed"].b ? T.muted : T.good
        let meta = x["guest"].b ? "ещё без аккаунта" : x["waiting"].b ? [x["rating"].s, x["biz"].s, AdminSupportText.ads(x["listings"].n)].filter { !$0.isEmpty }.joined(separator: " · ")
            : x["closed"].b ? "закрыто · \(Fmt.day(x["updatedAt"].double))" : "\(Fmt.day(x["updatedAt"].double)) · закроется само через \(AdminSupportText.dur((x["closesAt"].double ?? 0) - AdminSupportText.now))"
        return Button { nav.push(.admin(.supportThread(x["id"].n))) } label: {
            HStack(alignment: .top, spacing: 12) {
                AdminAvatar(name: x["user"]?["name"].s ?? "", url: x["user"]?["avatar"]?.string, size: 44, seen: AdminSeen(x["seen"]))
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(x["user"]?["name"].s ?? "").font(.on(15, .bold)).foregroundStyle(T.text).lineLimit(1)
                        if x["pro"].b { Text("Магазин Про").font(.on(11, .bold)).foregroundStyle(T.hot).padding(.horizontal, 7).frame(height: 20).background(Capsule().fill(T.hot.opacity(0.12))) }
                        Spacer(minLength: 4)
                        Text(chip).font(.on(11.5, .bold)).foregroundStyle(tone).padding(.horizontal, 8).frame(height: 22).background(Capsule().fill(tone.opacity(0.12)))
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        if x["lastStaff"].b { Ticks(read: x["lastRead"].b) }
                        Text("\(x["lastStaff"].b ? "Вы: " : "")\(x["lastBody"].s.isEmpty ? "—" : x["lastBody"].s)").font(.on(14)).foregroundStyle(T.text2).lineLimit(2)
                    }
                    HStack {
                        Text(meta).font(.on(12.5)).foregroundStyle(T.muted).lineLimit(1)
                        Spacer(minLength: 4)
                        if x["unread"].n > 0 { Text("\(x["unread"].n)").font(.on(12, .bold)).foregroundStyle(.white).padding(.horizontal, 7).frame(height: 20).background(Capsule().fill(T.accentFill)) }
                    }
                }
            }
            .padding(14).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Обращение: переписка, быстрые ответы, «Решено», «Кто пишет».
struct AdminSupportThread: View {
    let id: Int
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var app: AppState
    @State private var thread: JSONValue?
    @State private var user: JSONValue?
    @State private var messages: [JSONValue] = []
    @State private var gone: Set<Int> = []   // удалённые модератором: у пользователя их нет, здесь — с пометкой
    @State private var readUpTo = 0
    @State private var confirm: AdminConfirm?
    @State private var error: String?
    @State private var text = ""
    @State private var sending = false
    @State private var who = false
    @State private var ask: ReasonAsk?

    private static let quick: [(String, (String) -> String)] = [
        ("Здравствуйте! Разбираемся", { n in "Здравствуйте\(n.isEmpty ? "" : ", \(n)")! Разбираемся, скоро ответим." }),
        ("Пришлите скриншот", { _ in "Пришлите, пожалуйста, скриншот — так разберёмся быстрее." }),
        ("Готово", { _ in "Готово! Если что-то ещё — пишите." })
    ]

    var body: some View {
        VStack(spacing: 0) {
            if let user {
                head(user)
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(messages.indices, id: \.self) { i in bubble(messages[i]).id(i) }
                            readLine
                        }
                        .padding(16)
                    }
                    .onAppear { proxy.scrollTo(messages.count - 1, anchor: .bottom) }
                    .onChange(of: messages.count) { _, n in withAnimation { proxy.scrollTo(n - 1, anchor: .bottom) } }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Self.quick.indices, id: \.self) { i in
                            Button(Self.quick[i].0) { text = Self.quick[i].1(String((user["name"].s).split(separator: " ").first ?? "")) }
                                .font(.on(13.5, .semibold)).foregroundStyle(T.text).padding(.horizontal, 12).frame(height: 32)
                                .background(Capsule().fill(T.sunken)).buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                }
                AdminComposer(text: $text, placeholder: "Ответ поддержки…", sending: sending) { await send() }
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
        .sheet(isPresented: $who) { if let user { AdminWhoSheet(u: user, seen: seen, ask: $ask) } }
        .adminConfirm($confirm)
        .sheet(item: $ask) { a in ReasonSheet(ask: a) { await load() } }
    }

    private func load() async {
        do {
            let after = messages.last?["id"].n ?? 0
            let r: JSONValue = try await API.shared.get("/api/admin/support/\(id)", query: after > 0 ? ["after": String(after)] : [:])
            thread = r["thread"]
            if r["user"].present { user = r["user"] }
            let fresh = r["messages"].arr.filter { m in !messages.contains { $0["id"].n == m["id"].n } }
            if !fresh.isEmpty { messages += fresh }
            let del = Set(r["gone"].arr.map(\.n))
            if del != gone { withAnimation { gone = del } }
            if r["readUpTo"].n != readUpTo { readUpTo = r["readUpTo"].n }
            error = nil
        } catch { if !error.isCancellation && user == nil { self.error = error.userMessage("Не получилось открыть обращение") } }
    }

    private func send() async {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        sending = true; text = ""
        do { _ = try await API.shared.post("/api/admin/support/\(id)/messages", ["body": body], as: JSONValue.self); await load() }
        catch { text = body; if !error.isCancellation { app.show(error.userMessage(), bad: true) } }
        sending = false
    }

    private var seen: AdminSeen? { AdminSeen(thread?["seen"]) }

    /// Удалить у пользователя (у модераторов остаётся с пометкой) или вернуть.
    private func mark(_ mid: Int, remove: Bool) async {
        do {
            let r: JSONValue = try await API.shared.post("/api/admin/support/\(id)/messages/\(mid)/\(remove ? "remove" : "restore")", [String: String](), as: JSONValue.self)
            Haptic.success()
            withAnimation {
                if remove { gone.insert(mid) } else { gone.remove(mid) }
                if let i = messages.firstIndex(where: { $0["id"].n == mid }), let m = r["message"] { messages[i] = m }
            }
            await load()
        } catch { if !error.isCancellation { app.show(error.userMessage(), bad: true) } }
    }

    /// Последнее слово за поддержкой: прочитал ли его человек.
    @ViewBuilder private var readLine: some View {
        if let reply = thread?["reply"], reply["at"].double != nil {
            let at = reply["readAt"].double
            HStack(spacing: 5) {
                Spacer(minLength: 0)
                Ticks(read: at != nil)
                Text(at.map { "Прочитано \(Fmt.dayTime($0))" } ?? "Ещё не прочитано").font(.on(12.5)).foregroundStyle(T.muted)
            }
        }
    }

    private func toggleDone() async {
        let closed = thread?["closed"].b == true
        do {
            _ = try await API.shared.post("/api/admin/support/\(id)/\(closed ? "reopen" : "close")", [String: String](), as: JSONValue.self)
            Haptic.success(); app.show(closed ? "Обращение снова открыто" : "Обращение закрыто")
            messages = []; await load()
        } catch { if !error.isCancellation { app.show(error.userMessage(), bad: true) } }
    }

    private func head(_ u: JSONValue) -> some View {
        HStack(spacing: 10) {
            BackButton()
            Button { who = true } label: {
                HStack(spacing: 10) {
                    AdminAvatar(name: u["name"].s, url: u["avatar"]?.string, size: 38, seen: seen)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(u["name"].s).font(.on(15.5, .bold)).foregroundStyle(T.text).lineLimit(1)
                        (Text(AdminSeen.text(seen)).foregroundStyle(seen?.online == true ? T.good : T.muted) + Text(" · \(AdminSupportText.state(thread))").foregroundStyle(T.muted))
                            .font(.on(12.5)).lineLimit(1)
                    }
                    Image(systemName: "info.circle").foregroundStyle(T.muted)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Кто пишет")
            Spacer(minLength: 0)
            Button { Task { await toggleDone() } } label: {
                if thread?["closed"].b == true { Text("Открыть снова") } else { Label("Решено", systemImage: "checkmark") }
            }
            .buttonStyle(TButton(kind: thread?["closed"].b == true ? .line : .accent, height: 36, full: false))
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
    }

    @ViewBuilder private func bubble(_ m: JSONValue) -> some View {
        let staff = m["mine"].b, mid = m["id"].n, off = gone.contains(mid)
        HStack(alignment: .bottom, spacing: 2) {
            if staff { Spacer(minLength: 24); if !off { trash(mid) } }
            VStack(alignment: .leading, spacing: 4) {
                Group {
                    if let ph = m["photo"]?.string, !ph.isEmpty {
                        RemoteImage(url: API.shared.media(ph)).frame(width: 200, height: 150).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    if let f = m["file"]?["name"]?.string { Label(f, systemImage: "doc").font(.on(14, .semibold)).foregroundStyle(T.accent) }
                    if m["video"].present { Label("Видео", systemImage: "video").font(.on(14, .semibold)).foregroundStyle(T.accent) }
                    if !m["body"].s.isEmpty { Text(m["body"].s).font(.on(15)).foregroundStyle(off ? T.muted : T.text).textSelection(.enabled) }
                }
                .opacity(off ? 0.8 : 1)
                if off {
                    Label(m["removed"]?["readAt"].double != nil ? "Удалено, но пользователь успел прочитать" : "Удалено, пользователь не видит", systemImage: "eye.slash")
                        .font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                    Button("Вернуть") { Task { await mark(mid, remove: false) } }
                        .font(.on(13.5, .bold)).foregroundStyle(T.accent).buttonStyle(.plain).frame(minHeight: 32)
                }
                HStack(spacing: 4) {
                    Text(AdminTime.hm(m["createdAt"].double)).font(.on(11)).foregroundStyle(T.muted)
                    if staff && !off { Ticks(read: mid <= readUpTo) }
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(off ? .clear : staff ? T.msgOut : T.surface))
            .overlay { if off { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(T.faint, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])) } }
            if !staff { if !off { trash(mid) }; Spacer(minLength: 24) }
        }
    }

    private func trash(_ mid: Int) -> some View {
        Button {
            confirm = AdminConfirm(title: "Удалить сообщение?", text: "У пользователя оно пропадёт из чата. У модераторов останется с пометкой, вернуть можно в любой момент.", button: "Удалить", destructive: true) {
                await mark(mid, remove: true)
            }
        } label: { Image(systemName: "trash").font(.system(size: 14, weight: .medium)).foregroundStyle(T.muted).frame(width: 36, height: 36).contentShape(Rectangle()) }
        .buttonStyle(.plain)
        .accessibilityLabel("Удалить сообщение")
    }
}

/// «Кто пишет»: человек, плашки, почта и телефон, объявления, жалобы, обращения; профиль и блокировка.
struct AdminWhoSheet: View {
    let u: JSONValue
    var seen: AdminSeen?
    @Binding var ask: ReasonAsk?
    @EnvironmentObject private var nav: Nav
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Avatar(name: u["name"].s, url: u["avatar"]?.string, size: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(u["name"].s).font(.on(19, .heavy)).foregroundStyle(T.text)
                        Text(u["guest"].b ? "Ещё без аккаунта" : "На Торгане с \(since(u["since"].double))\(u["city"].s.isEmpty ? "" : " · \(u["city"].s)")").font(.on(13)).foregroundStyle(T.muted)
                    }
                }
                FlowLayout(spacing: 6) {
                    if !u["rating"].s.isEmpty { chip("\(u["rating"].s)\(u["deals"].n > 0 ? " · \(u["deals"].n) \(Fmt.plural(u["deals"].n, "сделка", "сделки", "сделок"))" : "")", T.good) }
                    if u["guest"].b { chip(u["signup"]?["going"].b == true ? "Регистрация не закончена" : "Регистрации нет", T.text2) } else {
                    chip("Телефон \(u["phoneVerified"].b ? "подтверждён" : "не подтверждён")", u["phoneVerified"].b ? T.good : T.text2)
                    chip(u["plan"].s.isEmpty ? "Без тарифа" : u["plan"].s, u["plan"].s.isEmpty ? T.text2 : T.hot)
                    }
                    if !u["biz"].s.isEmpty { chip(u["biz"].s, T.good) }
                    if u["blocked"].b { chip("Заблокирован", T.danger) }
                }
                if u["guest"].b { guest } else {
                AdminKV(rows: [("В Торгане", AdminSeen.full(seen), nil), ("Почта", "\(u["email"].s)\(u["emailVerified"].b ? " · подтверждена" : " · не подтверждена")", nil)]
                        + (u["phone"].s.isEmpty ? [] : [("Телефон", phone(u["phone"].s), nil)])
                        + [("Объявления", listings(u["listings"]), nil),
                           ("Жалобы на объявления", u["complaints"].n > 0 ? "\(u["complaints"].n)" : "нет", u["complaints"].n > 0 ? T.danger : nil),
                           ("Обращений в поддержку", "\(max(1, u["asks"].n))", nil)])
                if !u["last"].arr.isEmpty {
                    Text("Объявления").font(.on(16, .heavy)).foregroundStyle(T.text)
                    ForEach(u["last"].arr.indices, id: \.self) { i in
                        let l = u["last"].arr[i]
                        Button { dismiss(); nav.push(.admin(.listing(l["id"].n))) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(l["title"].s.isEmpty ? "Без названия" : l["title"].s).font(.on(14.5, .bold)).foregroundStyle(T.text)
                                Text(status(l)).font(.on(13)).foregroundStyle(T.muted)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.sunken))
                        }
                        .buttonStyle(.plain)
                    }
                }
                Button("Профиль в модерации") { dismiss(); nav.push(.admin(.user(u["id"].n))) }.buttonStyle(TButton(kind: .soft))
                if !u["blocked"].b { Button("Заблокировать") { dismiss(); ask = AdminAsk.block(u["id"].n) }.buttonStyle(TButton(kind: .danger)) }
                }
            }
            .padding(20)
        }
        .background(T.bg.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    /// Пишет человек без аккаунта (не пришёл код): почта и ушло ли последнее письмо.
    @ViewBuilder private var guest: some View {
        let error = u["signup"]?["error"].s ?? "", letter = u["signup"]?["letter"].s ?? ""
        AdminKV(rows: [("В Торгане", AdminSeen.full(seen), nil), ("Почта", u["email"].s, nil),
                       ("Последнее письмо", !error.isEmpty ? "не ушло: \(error)" : ["sent": "отправлено", "pending": "отправляется", "failed": "не ушло"][letter] ?? "не отправляли", error.isEmpty ? nil : T.danger)])
        Text("Ответ придёт в этот чат и на почту. Частые причины: письмо в «Спаме» или опечатка в адресе — тогда пусть нажмёт «Изменить» на экране с кодом.")
            .font(.on(13)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
    }

    private func chip(_ t: String, _ tone: Color) -> some View {
        Text(t).font(.on(12, .bold)).foregroundStyle(tone).padding(.horizontal, 9).frame(height: 24).background(Capsule().fill(tone.opacity(0.12)))
    }
    private func since(_ ms: Double?) -> String {
        guard let ms else { return "" }
        let f = DateFormatter(); f.locale = Locale(identifier: "ru_RU"); f.dateFormat = "LLLL yyyy"
        return f.string(from: Date(timeIntervalSince1970: ms / 1000)).lowercased()
    }
    private func phone(_ p: String) -> String {
        let d = p.filter(\.isNumber)
        guard d.count == 11 else { return p }
        let a = Array(d)
        return "+7 \(String(a[1...3])) ••• •• \(String(a[9...10]))"
    }
    private func listings(_ l: JSONValue?) -> String {
        let total = l["total"].n
        guard total > 0 else { return "нет" }
        let all: [(String, Int)] = [("активных", l["active"].n), ("на проверке", l["pending"].n), ("на исправлении", l["rejected"].n), ("отклонено", l["declined"].n), ("других", l["other"].n)]
        let parts: [String] = all.filter { $0.1 > 0 }.map { "\($0.0) \($0.1)" }
        if parts.count == 1 { return AdminSupportText.ads(total) + (l["active"].n == total ? ", все активные" : " · \(parts[0])") }
        return "\(total): \(parts.joined(separator: " · "))"
    }
    private func status(_ l: JSONValue) -> String {
        let s = AdminStatus.label(l["status"].string, final: l["rejectFinal"].bool)
        if l["status"].s == "rejected", !l["reason"].s.isEmpty { return "\(s): \(l["reason"].s)" }
        if l["status"].s == "active" { return "\(s) · \(Fmt.number(l["views"].n)) \(Fmt.plural(l["views"].n, "просмотр", "просмотра", "просмотров"))" }
        return s
    }
}

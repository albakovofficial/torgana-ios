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
        x?["waiting"].b == true ? "ждёт \(ago(x?["waitSince"].double))" : x?["work"].b == true ? "в работе \(ago(x?["waitSince"].double))" : x?["closed"].b == true ? "закрыто" : "отвечено"
    }
    static func tone(_ x: JSONValue?) -> Color {
        if x?["waiting"].b == true { return now - (x?["waitSince"].double ?? now) >= 3_600_000 ? T.danger : T.warn }
        return x?["work"].b == true ? T.accent : x?["closed"].b == true ? T.muted : T.good
    }
    /// «закрылся сам», «помогли» — у закрытого; «закроется сам через 2 дн» — у отвеченного.
    static func tail(_ x: JSONValue?) -> String {
        if x?["closed"].b == true {
            let why = ["quiet": "закрылся сам", "user": "закрыл человек", "staff": "решено"][x?["why"]?.string ?? ""] ?? "закрыто"
            return x?["helped"]?.bool.map { "\(why), \($0 ? "помогли" : "не помогли")" } ?? why
        }
        guard x?["waiting"].b != true, x?["work"].b != true, let t = x?["closesAt"]?.double else { return "" }
        return "закроется сам через \(dur(t - now))"
    }
}

/// Состояние вопроса цветом: «ждёт 1 ч», «в работе 3 ч», «отвечено», «закрыто».
struct AdminSupportChip: View {
    let x: JSONValue?
    var body: some View {
        let tone = AdminSupportText.tone(x)
        Text(AdminSupportText.state(x)).font(.on(11.5, .bold)).foregroundStyle(tone).lineLimit(1).fixedSize()
            .padding(.horizontal, 8).frame(height: 22).background(Capsule().fill(tone.opacity(0.12)))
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
            Text(summary(d, waiting))
                .font(.on(14)).foregroundStyle(T.muted)
            search
            AdminTabs(items: [("waiting", "Ждут ответа", waiting), ("all", "Все", 0), ("closed", "Закрытые", 0)], current: filter) { k in filter = k; key += 1 }
            if d["items"].arr.isEmpty {
                EmptyState(icon: "bubble.left.and.bubble.right", title: query.isEmpty ? (filter == "waiting" ? "Никто не ждёт" : "Пусто") : "Ничего не нашлось",
                           text: filter == "waiting" ? "Все ответы даны — никто не ждёт." : filter == "closed" ? "Закрытых вопросов нет." : "Пользователи пишут в закреплённый диалог «Поддержка Торганы».")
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

    /// «1 ждёт ответа, 1 в работе, помогли 3 из 4»
    private func summary(_ d: JSONValue, _ all: Int) -> String {
        let work = d["work"].n, n = all - work, total = d["helped"]?["total"].n ?? 0, yes = d["helped"]?["yes"].n ?? 0
        return [n > 0 ? "\(n) \(Fmt.plural(n, "ждёт", "ждут", "ждут")) ответа" : work > 0 ? "" : "Все ответы даны", work > 0 ? "\(work) в работе" : "",
                total > 0 ? "помогли \(total < 10 ? "\(yes) из \(total)" : "\(Int((Double(yes) / Double(total) * 100).rounded()))% людей")" : ""].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private var search: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium)).foregroundStyle(T.muted)
            TextField("Имя, почта, номер или текст", text: $query).font(.on(16)).submitLabel(.search)
                .textInputAutocapitalization(.never).autocorrectionDisabled().onSubmit { key += 1 }
            if !query.isEmpty { Button { query = ""; key += 1 } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(T.faint) }.buttonStyle(QuietStyle()).accessibilityLabel("Очистить") }
        }
        .padding(.horizontal, 16).frame(height: 50)
        .background(Capsule().fill(T.raised))
    }

    private func row(_ x: JSONValue) -> some View {
        let meta = x["guest"].b ? "ещё без аккаунта" : x["waiting"].b || x["work"].b ? [x["rating"].s, x["biz"].s, AdminSupportText.ads(x["listings"].n)].filter { !$0.isEmpty }.joined(separator: " · ")
            : [Fmt.day(x[x["closed"].b ? "closedAt" : "updatedAt"].double ?? x["updatedAt"].double), AdminSupportText.tail(x)].filter { !$0.isEmpty }.joined(separator: " · ")
        return Button { nav.push(.admin(.supportThread(x["id"].n))) } label: {
            HStack(alignment: .top, spacing: 12) {
                AdminAvatar(name: x["user"]?["name"].s ?? "", url: x["user"]?["avatar"]?.string, size: 44, seen: AdminSeen(x["seen"]))
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(x["user"]?["name"].s ?? "").font(.on(15, .bold)).foregroundStyle(T.text).lineLimit(1)
                        if x["pro"].b { Text("Магазин Про").font(.on(11, .bold)).foregroundStyle(T.hot).padding(.horizontal, 7).frame(height: 20).background(Capsule().fill(T.hot.opacity(0.12))) }
                        Spacer(minLength: 4)
                        AdminSupportChip(x: x)
                    }
                    if x["no"].n > 0 { AdminSupportTopic(x: x) }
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

/// «№ 1003 · Обман»: обман — красным.
struct AdminSupportTopic: View {
    let x: JSONValue?
    var body: some View {
        let topic = x?["topic"]?.string ?? ""
        (Text("№ \(String(x?["no"].n ?? 0))\(topic.isEmpty ? "" : " · ")").foregroundStyle(T.text2) + Text(topic).foregroundStyle(x?["hot"].b == true ? T.danger : T.text2))
            .font(.on(13, .bold)).lineLimit(1)
    }
}

/// «Кто пишет»: человек, плашки, почта и телефон, объявления, жалобы, обращения; профиль и блокировка.
struct AdminWhoSheet: View {
    let u: JSONValue
    var seen: AdminSeen?
    /// Открытый сейчас вопрос — в «Другие вопросы» не попадает.
    var thread = 0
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
                           ("Вопросов в поддержку", "\(max(1, u["asks"].n))", nil)])
                let others = u["past"].arr.filter { $0["id"].n != thread }
                if !others.isEmpty {
                    Text("Другие вопросы").font(.on(16, .heavy)).foregroundStyle(T.text)
                    ForEach(others.indices, id: \.self) { i in
                        let p = others[i]
                        Button { dismiss(); nav.push(.admin(.supportThread(p["id"].n))) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                AdminSupportTopic(x: p)
                                Text("\(Fmt.day(p["at"].double)) · \(["waiting": "ждёт ответа", "work": "разбираемся", "answered": "отвечено"][p["state"].s] ?? "закрыт")").font(.on(13)).foregroundStyle(T.muted)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.sunken))
                        }
                        .buttonStyle(.plain)
                    }
                }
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

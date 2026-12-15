import SwiftUI

// «Настройки» → «Уведомления» (renderNotifyAdmin сайта): «Мне» — push модератору с пробными, письма о новом;
// «Тексты» — все push людям и модераторам: стандартный текст, свой, пробное себе.
struct AdminNotifyView: View {
    @State private var tab = "me"
    @State private var aud = "user"

    var body: some View {
        AdminPage(title: "Уведомления", icon: "bell.fill", tone: .gray, load: {
            async let cur: JSONValue = API.shared.get("/api/admin/me/notify")
            async let texts: JSONValue = API.shared.get("/api/admin/push/texts")
            let (a, b) = try await (cur, texts)
            return .object(["cur": a, "d": b])
        }) { all, ctx in
            AdminTabs(items: [("me", "Мне", 0), ("texts", "Тексты", 0)], current: tab) { tab = $0 }
            let d = all["d"] ?? .null
            if tab == "me" { NotifyMe(cur: all["cur"] ?? .null, d: d, ctx: ctx) } else { texts(d, ctx) }
        }
    }

    @ViewBuilder private func texts(_ d: JSONValue, _ ctx: AdminPageCtx) -> some View {
        Text("Тексты по умолчанию уже стоят везде. Меняйте только то, что хотите сказать иначе, — «Стандартный» вернёт исходный текст. Слова в {скобках} подставятся сами.")
            .font(.on(13.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
        AdminChips(items: [("user", "Пользователям"), ("admin", "Модераторам")], value: $aud)
        let admin = aud == "admin"
        let groups = (admin ? d["kinds"] : d["groups"]).arr
        ForEach(groups.indices, id: \.self) { i in
            let g = groups[i]
            let items = d["items"].arr.filter { $0["admin"].b == admin && $0["group"].s == g["k"].s }
            if !items.isEmpty {
                AdminPanel(title: g["name"].s, sub: g["sub"].s.isEmpty ? nil : g["sub"].s) {
                    ForEach(items.indices, id: \.self) { j in
                        PushTextEditor(x: items[j], samples: d["samples"] ?? .null, canTest: d["apple"].b && d["devices"].n > 0, ctx: ctx)
                        if j < items.count - 1 { Divider().overlay(T.line) }
                    }
                }
            }
        }
    }
}

/// «Мне»: состояние iPhone, push по видам с пробными, письма о новом — как часто и о чём.
private struct NotifyMe: View {
    let d: JSONValue
    let ctx: AdminPageCtx
    @EnvironmentObject private var nav: Nav
    @State private var push: Set<String>
    @State private var mode: String
    @State private var kinds: Set<String>
    private static let modes = [("instant", "Сразу", "Одним письмом в течение минуты после нового"), ("hourly", "Раз в час", "Сводка всего нового за час"), ("off", "Не присылать", "Смотрю сам на сайте")]
    private static let mailKinds = [("pending", "Новые объявления на проверку", "И изменённые — после правки они снова в очереди"), ("reports", "Жалобы на объявления", ""),
                                    ("support", "Сообщения в поддержку", "Только те, что ещё никто не прочитал")]

    init(cur: JSONValue, d: JSONValue, ctx: AdminPageCtx) {
        self.d = d; self.ctx = ctx
        _push = State(initialValue: Set(cur["push"].arr.map(\.s))); _mode = State(initialValue: cur["mode"].s); _kinds = State(initialValue: Set(cur["kinds"].arr.map(\.s)))
    }

    private var canTest: Bool { d["apple"].b && d["devices"].n > 0 }
    private func firstKey(_ k: String) -> String { d["items"].arr.first { $0["admin"].b && $0["group"].s == k }?["key"].s ?? "" }

    var body: some View {
        if !d["apple"].b {
            AdminState(kind: .bad, title: "Push не подключены", sub: "Сначала вставьте ключ Apple — без него уведомления не уходят никому")
            Button("Подключить") { nav.push(.admin(.apns)) }.buttonStyle(TButton(kind: .dark, height: 42))
        } else if d["devices"].n == 0 {
            AdminState(kind: .bad, title: "На вашем iPhone уведомления не включены", sub: "Профиль → ⚙ → Уведомления → «Включить уведомления»")
        } else {
            AdminState(kind: .ok, title: "iPhone подключён", sub: "Push приходят на \(d["devices"].n) \(Fmt.plural(d["devices"].n, "устройство", "устройства", "устройств"))")
            AdminSave(title: "Все пробные", kind: .soft) { await ctx.act("/api/admin/push/test", ["all": .bool(true)], ok: "Отправлено — проверьте iPhone") }
        }
        AdminPanel(title: "Push модератору", sub: "Сразу, на iPhone с приложением. Ваши собственные действия не присылаем.") {
            ForEach(d["kinds"].arr.indices, id: \.self) { i in
                let k = d["kinds"].arr[i]
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(k["name"].s).font(.on(15, .semibold)).foregroundStyle(T.text)
                        if !k["sub"].s.isEmpty { Text(k["sub"].s).font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
                    }
                    Spacer(minLength: 6)
                    Button("Пробное") { Task { await ctx.act("/api/admin/push/test", ["key": .string(firstKey(k["k"].s))], ok: "Отправлено — проверьте iPhone") } }
                        .buttonStyle(TButton(kind: .line, height: 32, full: false)).font(.on(13, .semibold)).disabled(!canTest)
                    Toggle("", isOn: Binding(get: { push.contains(k["k"].s) }, set: { v in
                        if v { push.insert(k["k"].s) } else { push.remove(k["k"].s) }
                        Task { await ctx.act("PUT", "/api/admin/me/notify", ["push": .array(push.sorted().map { .string($0) })], ok: "Сохранено") }
                    })).labelsHidden().tint(T.accentFill)
                }
            }
        }
        AdminPanel(title: "Письма о новом", sub: AppState.shared.config?.mail == true ? "На \(AppState.shared.me?.email ?? "вашу почту"). У каждого модератора — свои настройки." : "Почта ещё не подключена — письма начнут приходить после настройки в разделе «Почта».") {
            ForEach(Self.modes, id: \.0) { k, t, sub in
                Button { mode = k; save() } label: {
                    HStack(spacing: 10) {
                        Image(systemName: mode == k ? "largecircle.fill.circle" : "circle").foregroundStyle(mode == k ? T.accentFill : T.faint).font(.system(size: 20))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(t).font(.on(15, .semibold)).foregroundStyle(T.text)
                            Text(sub).font(.on(12.5)).foregroundStyle(T.muted)
                        }
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Divider().overlay(T.line)
            ForEach(Self.mailKinds, id: \.0) { k, t, sub in
                AdminToggle(title: t, sub: sub.isEmpty ? nil : sub, on: Binding(get: { kinds.contains(k) }, set: { v in if v { kinds.insert(k) } else { kinds.remove(k) }; save() }))
                    .disabled(mode == "off").opacity(mode == "off" ? 0.5 : 1)
            }
        }
    }

    private func save() {
        Task { await ctx.act("PUT", "/api/admin/me/notify", ["mode": .string(mode), "kinds": .array(kinds.sorted().map { .string($0) })], ok: mode == "off" ? "Письма о новом отключены" : "Сохранено") }
    }
}

/// Текст одного push: как увидит человек (с примером подстановок), заголовок и текст, слова-подстановки, сохранить,
/// прислать себе, вернуть стандартный.
private struct PushTextEditor: View {
    let x: JSONValue
    let samples: JSONValue
    let canTest: Bool
    let ctx: AdminPageCtx
    @State private var open = false
    @State private var title: String
    @State private var text: String

    init(x: JSONValue, samples: JSONValue, canTest: Bool, ctx: AdminPageCtx) {
        self.x = x; self.samples = samples; self.canTest = canTest; self.ctx = ctx
        _title = State(initialValue: x["title"].s.isEmpty ? x["defTitle"].s : x["title"].s)
        _text = State(initialValue: x["body"].s.isEmpty ? x["defBody"].s : x["body"].s)
    }

    private var own: Bool { !x["title"].s.isEmpty || !x["body"].s.isEmpty }

    private func fill(_ t: String) -> String {
        var out = t
        for k in samples.keys { out = out.replacingOccurrences(of: "{\(k)}", with: samples[k].s) }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(.easeOut(duration: 0.2)) { open.toggle() } } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(x["name"].s).font(.on(15, .semibold)).foregroundStyle(T.text).multilineTextAlignment(.leading)
                        Text(x["sample"]?["title"].s ?? "").font(.on(12.5)).foregroundStyle(T.muted).lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    if own { AdminBadge(text: "свой текст", ok: true) }
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.faint)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                HStack(alignment: .top, spacing: 10) {
                    BrandMark(width: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(fill(title.isEmpty ? x["defTitle"].s : title)).font(.on(14, .bold)).foregroundStyle(T.text)
                        Text(fill(text.isEmpty ? x["defBody"].s : text)).font(.on(13.5)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.surface))
                AdminField(label: "Заголовок", text: $title)
                AdminField(label: "Текст", text: $text, lines: 3)
                if !x["vars"].arr.isEmpty {
                    Text("Подставится само — нажмите, чтобы вставить:").font(.on(12.5)).foregroundStyle(T.muted)
                    FlowLayout(spacing: 6) {
                        ForEach(x["vars"].arr.map(\.s), id: \.self) { v in
                            Button("{\(v)}") { text += "{\(v)}" }.font(.on(13, .semibold)).foregroundStyle(T.accent)
                                .padding(.horizontal, 10).frame(height: 30).background(Capsule().fill(T.accentSoft)).buttonStyle(.plain)
                        }
                    }
                }
                AdminSave(kind: .accent) { await ctx.act("PUT", "/api/admin/push/texts/\(x["key"].s)", ["title": .string(title), "body": .string(text)], ok: "Текст сохранён") }
                HStack(spacing: 8) {
                    AdminSave(title: "Прислать себе", kind: .soft) { await ctx.act("/api/admin/push/test", ["key": .string(x["key"].s)], ok: "Отправлено — проверьте iPhone") }.disabled(!canTest)
                    AdminSave(title: "Стандартный", kind: .line) {
                        await ctx.act("PUT", "/api/admin/push/texts/\(x["key"].s)", ["title": .string(""), "body": .string("")], ok: "Вернули стандартный текст")
                        title = x["defTitle"].s; text = x["defBody"].s
                    }
                    .disabled(!own)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

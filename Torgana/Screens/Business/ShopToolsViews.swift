import SwiftUI

// 1.1 (тарифы 2.0): инструменты «Магазина Про» для чатов — сотрудники и быстрые ответы (автоответ и шаблоны).
// Те же запросы, что у сайта: /api/my/staff, /api/my/autoreply, /api/my/replies. Здесь ничего не продаётся —
// только настройка того, что уже подключено на сайте (правило App Store 3.1.1).

// MARK: - Сотрудники

struct StaffView: View {
    @EnvironmentObject private var app: AppState
    @State private var list: StaffList?
    @State private var email = ""
    @State private var busy = false
    @State private var removing: StaffList.Item?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let list {
                counter(list)
                SettingsGroup {
                    ForEach(Array(list.items.enumerated()), id: \.element.id) { i, s in row(s, first: i == 0) }
                    if list.items.count < list.max { invite(first: list.items.isEmpty) }
                }
                rights
                Label {
                    Text("Покупатель видит название магазина. Кто именно ответил, видите только вы и сотрудники — подпись под сообщением.")
                        .font(.on(13.5)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                } icon: { Image(systemName: "eye").foregroundStyle(T.accent) }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.accentSoft))
            } else { LoadingView() }
        }
        .task { await load() }
        .confirmationDialog("Убрать сотрудника?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
            Button("Убрать", role: .destructive) { if let s = removing { Task { await remove(s) } } }
        } message: { Text("Чаты магазина перестанут быть ему видны.") }
    }

    private func counter(_ l: StaffList) -> some View {
        HStack(spacing: 10) {
            GeometryReader { g in
                Capsule().fill(T.sunken).overlay(alignment: .leading) {
                    Capsule().fill(Tone.green.gradient).frame(width: g.size.width * CGFloat(l.items.filter { $0.status == "active" }.count) / CGFloat(max(1, l.max)))
                }
            }
            .frame(height: 8)
            Text("\(l.items.filter { $0.status == "active" }.count) из \(l.max)").font(.on(13.5, .bold)).foregroundStyle(T.text)
        }
    }

    private func row(_ s: StaffList.Item, first: Bool) -> some View {
        HStack(spacing: 12) {
            Avatar(name: s.user.name, url: s.user.avatar, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(s.user.name).font(.on(15.5, .medium)).foregroundStyle(T.text).lineLimit(1)
                Text(sub(s)).font(.on(12.5)).foregroundStyle(T.muted).lineLimit(2)
            }
            Spacer(minLength: 6)
            let ok = s.status == "active"
            Text(ok ? "В чатах" : "Приглашён").font(.on(12, .bold)).foregroundStyle(ok ? T.good : RowStatus.Tone.wait.ink)
                .padding(.horizontal, 9).frame(height: 24).background(Capsule().fill(ok ? T.goodSoft : T.warnSoft)).fixedSize()
            Menu {
                Button("Убрать", systemImage: "person.badge.minus", role: .destructive) { removing = s }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 15, weight: .semibold)).foregroundStyle(T.muted).frame(width: 32, height: 40)
            }
            .accessibilityLabel("Действия: \(s.user.name)")
        }
        .padding(.leading, 16).padding(.trailing, 8).frame(minHeight: 64)
        .overlay(alignment: .top) { if !first { T.line.opacity(0.7).frame(height: 1).padding(.leading, 68) } }
    }

    private func sub(_ s: StaffList.Item) -> String {
        let mail = s.user.email ?? ""
        if s.status != "active" { return "\(mail) · ждём, когда примет" }
        if let at = s.lastAt { return "\(mail) · ответ \(Fmt.dayTime(at))" }
        return "\(mail) · ещё не отвечал"
    }

    private func invite(first: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Почта аккаунта сотрудника на Торгане", text: $email)
                .keyboardType(.emailAddress).textContentType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                .submitLabel(.send).onSubmit { Task { await invite() } }
                .modifier(InputBox())
            Button { Task { await invite() } } label: {
                if busy { ProgressView() } else { Label("Пригласить по почте", systemImage: "plus") }
            }
            .buttonStyle(TButton(kind: .tint, height: 46)).disabled(busy || !email.contains("@"))
        }
        .padding(14)
        .overlay(alignment: .top) { if !first { T.line.opacity(0.7).frame(height: 1) } }
    }

    private var rights: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Что может сотрудник").font(.on(15.5, .bold)).foregroundStyle(T.text)
            can(true, "Отвечать покупателям в чатах магазина")
            can(true, "Пользоваться шаблонами ответов")
            can(true, "Видеть объявления и витрину")
            can(false, "Тариф, платежи, витрина и предложения цены — только у вас")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(radius: 20, padding: 16)
    }

    private func can(_ ok: Bool, _ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: ok ? "checkmark" : "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(ok ? T.good : T.muted)
                .frame(width: 24, height: 24).background(Circle().fill(ok ? T.goodSoft : T.surface))
            Text(text).font(.on(14.5)).foregroundStyle(ok ? T.text : T.muted).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func load() async {
        do { list = try await API.shared.get("/api/my/staff") }
        catch is CancellationError {} catch { app.fail(error, "Не удалось загрузить") }
    }
    private func invite() async {
        let e = email.trimmingCharacters(in: .whitespaces)
        guard e.contains("@"), !busy else { return }
        busy = true
        defer { busy = false }
        do {
            list = try await API.shared.post("/api/my/staff", ["email": e])
            email = ""
            Haptic.success()
            app.show("Приглашение отправлено")
            await BizStore.shared.load()
        } catch { app.fail(error) }
    }
    private func remove(_ s: StaffList.Item) async {
        do {
            list = try await API.shared.send("DELETE", "/api/my/staff/\(s.id)", body: Optional<[String: String]>.none)
            await BizStore.shared.load()
        } catch { app.fail(error) }
    }
}

// MARK: - Быстрые ответы: автоответ и шаблоны

struct RepliesView: View {
    let pro: Bool
    @EnvironmentObject private var app: AppState
    @State private var auto: AutoReply?
    @State private var replies: [String] = []
    @State private var place = ""
    @State private var savedPlace = ""
    @FocusState private var placeFocused: Bool
    @State private var limit = 30
    @State private var newReply = ""
    @State private var saving = false

    private static let week = ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if auto != nil {
                autoBlock
                templates
            } else { LoadingView() }
        }
        .task { await load() }
    }

    // Автоответ: включить, текст, часы работы по дням и часовой пояс.
    @ViewBuilder private var autoBlock: some View {
        if pro, let a = auto {   // только в «Магазине Про»: у остальных о нём ни слова (App Store 3.1.1)
            SettingsGroup(title: "Автоответ") {
                HStack(spacing: 12) {
                    Image(systemName: "moon.fill").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 32, height: 32).background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Tone.purple.gradient))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Автоответ, пока закрыто").font(.on(15.5, .medium)).foregroundStyle(T.text)
                        Text("один раз, если пишут в нерабочее время").font(.on(12.5)).foregroundStyle(T.muted)
                    }
                    Spacer(minLength: 6)
                    Toggle("Автоответ", isOn: Binding(get: { a.on }, set: { v in auto?.on = v; Task { await saveAuto() } }))
                        .labelsHidden().tint(T.good)
                }
                .padding(.horizontal, 16).frame(minHeight: 62)
            }
            if a.on {
                LabeledField(label: "Текст автоответа") {
                    TextField("Текст", text: Binding(get: { a.text }, set: { auto?.text = $0 }), axis: .vertical).lineLimit(2...6).modifier(InputBox(multiline: true))
                }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(0..<7, id: \.self) { i in day(i, a) }
                }
                .panel(radius: 20, padding: 0)
                Picker("Часовой пояс", selection: Binding(get: { a.tz }, set: { auto?.tz = $0 })) {
                    ForEach((a.zones ?? [:]).sorted { $0.value.count < $1.value.count || ($0.value.count == $1.value.count && $0.value < $1.value) }, id: \.key) { k, v in Text(v).tag(k) }
                }
                .pickerStyle(.menu).tint(T.accent)
                .frame(maxWidth: .infinity, alignment: .leading)
                Button { Task { await saveAuto(toast: true) } } label: { if saving { ProgressView().tint(.white) } else { Text("Сохранить автоответ") } }
                    .buttonStyle(TButton(kind: .accent, height: 50)).disabled(saving)
            }
        }
    }

    private func day(_ i: Int, _ a: AutoReply) -> some View {
        let h = a.hours.indices.contains(i) ? a.hours[i] : nil
        return HStack(spacing: 10) {
            Text(Self.week[i]).font(.on(15, .semibold)).foregroundStyle(T.text).frame(width: 30, alignment: .leading)
            Toggle("Работаем", isOn: Binding(get: { h != nil }, set: { v in auto?.hours[i] = v ? [540, 1200] : nil })).labelsHidden().tint(T.good)
            Spacer(minLength: 4)
            if let h {
                time(Binding(get: { h[0] }, set: { auto?.hours[i] = [$0, max(h[1], $0 + 30)] }))
                Text("—").foregroundStyle(T.muted)
                time(Binding(get: { h[1] }, set: { auto?.hours[i] = [min(h[0], $0 - 30), $0] }))
            } else {
                Text("выходной").font(.on(14)).foregroundStyle(T.muted)
            }
        }
        .padding(.horizontal, 14).frame(minHeight: 52)
        .overlay(alignment: .top) { if i > 0 { T.line.opacity(0.7).frame(height: 1).padding(.leading, 14) } }
    }

    /// Минуты от полуночи ↔ системный выбор времени.
    private func time(_ m: Binding<Int>) -> some View {
        DatePicker("", selection: Binding(get: {
            Calendar.current.date(bySettingHour: min(23, m.wrappedValue / 60), minute: m.wrappedValue >= 1440 ? 59 : m.wrappedValue % 60, second: 0, of: Date()) ?? Date()
        }, set: { d in
            let c = Calendar.current.dateComponents([.hour, .minute], from: d)
            let v = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            m.wrappedValue = v == 1439 ? 1440 : v
        }), displayedComponents: .hourAndMinute)
        .labelsHidden()
        .environment(\.locale, Locale(identifier: "ru_RU"))   // 24 часа, как на сайте
    }

    // Шаблоны: по одному, появляются над полем ввода в чатах магазина — у владельца и сотрудников.
    private var templates: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsGroup(title: "Шаблоны · \(replies.count) из \(limit)") {
                ForEach(Array(replies.enumerated()), id: \.offset) { i, r in
                    HStack(spacing: 12) {
                        Image(systemName: "text.bubble.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                            .frame(width: 32, height: 32).background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Tone.teal.gradient))
                        Text(r).font(.on(14.5)).foregroundStyle(T.text).lineLimit(2)
                        Spacer(minLength: 4)
                        Button { replies.remove(at: i); Task { await saveReplies() } } label: {
                            Image(systemName: "trash").font(.system(size: 15)).foregroundStyle(T.muted).frame(width: 36, height: 40)
                        }
                        .buttonStyle(.plain).accessibilityLabel("Удалить шаблон")
                    }
                    .padding(.leading, 16).padding(.trailing, 6).frame(minHeight: 56)
                    .overlay(alignment: .top) { if i > 0 { T.line.opacity(0.7).frame(height: 1).padding(.leading, 60) } }
                }
                if replies.count < limit {
                    HStack(spacing: 10) {
                        TextField("Новый шаблон", text: $newReply, axis: .vertical).lineLimit(1...4).font(.on(15))
                            .submitLabel(.done).onSubmit { add() }
                        Button { add() } label: { Image(systemName: "plus.circle.fill").font(.system(size: 26)).foregroundStyle(T.accent) }
                            .buttonStyle(.plain).disabled(newReply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty).accessibilityLabel("Добавить шаблон")
                    }
                    .padding(.horizontal, 16).frame(minHeight: 54)
                    .overlay(alignment: .top) { if !replies.isEmpty { T.line.opacity(0.7).frame(height: 1) } }
                }
            }
            Text("Шаблоны появляются над клавиатурой в любом чате магазина — у вас и у сотрудников.")
                .font(.on(12.5)).foregroundStyle(T.muted).padding(.horizontal, 6)
            SettingsGroup(title: "Место встречи") {
                HStack(spacing: 12) {
                    Image(systemName: "mappin.and.ellipse").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 32, height: 32).background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Tone.blue.gradient))
                    TextField("Например: м. Таганская, выход 2", text: $place).font(.on(15))
                        .focused($placeFocused).submitLabel(.done).onSubmit { placeFocused = false }
                        .onChange(of: placeFocused) { _, f in if !f { Task { await savePlace() } } }
                }
                .padding(.horizontal, 16).frame(minHeight: 56)
            }
            Text("В чате появится кнопка «Место встречи» — вставит адрес в сообщение. Пустое поле — кнопки нет.")
                .font(.on(12.5)).foregroundStyle(T.muted).padding(.horizontal, 6)
        }
    }

    private func add() {
        let v = newReply.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty, !replies.contains(v) else { return }
        replies.append(v); newReply = ""
        Task { await saveReplies() }
    }

    private func load() async {
        do {
            async let a: AutoReply = API.shared.get("/api/my/autoreply")
            async let r: ReplyList = API.shared.get("/api/my/replies")
            let (x, y) = try await (a, r)
            auto = x; replies = y.items; limit = y.max ?? 30; place = y.place ?? ""; savedPlace = place
        } catch is CancellationError {} catch { app.fail(error, "Не удалось загрузить") }
    }

    private struct AutoBody: Encodable { let on: Bool; let text: String; let hours: [[Int]?]; let tz: String }
    private func saveAuto(toast: Bool = false) async {
        guard let a = auto else { return }
        saving = true
        defer { saving = false }
        do {
            auto = try await API.shared.send("PUT", "/api/my/autoreply", body: AutoBody(on: a.on, text: a.text, hours: a.hours, tz: a.tz))
            if toast { Haptic.success(); app.show("Автоответ сохранён") }
            await BizStore.shared.load()
        } catch { app.fail(error); await load() }
    }
    private func savePlace() async {
        guard place.trimmingCharacters(in: .whitespacesAndNewlines) != savedPlace else { return }
        do {
            let r: ReplyList = try await API.shared.send("PUT", "/api/my/replies", body: ["place": place.trimmingCharacters(in: .whitespacesAndNewlines)])
            place = r.place ?? ""; savedPlace = place; Haptic.success(); app.show("Место встречи сохранено")
        } catch { app.fail(error) }
    }
    private func saveReplies() async {
        do {
            let r: ReplyList = try await API.shared.send("PUT", "/api/my/replies", body: ["items": replies])
            replies = r.items
        } catch { app.fail(error); await load() }
    }
}

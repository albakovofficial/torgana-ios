import SwiftUI

// Общие части разделов модерации: чтение ответа сервера без жёсткой схемы (настройки, сводка, деньги — ответы
// большие и меняются вместе с сайтом), экран «загрузить → показать», поля форм, плитки цифр, строки «ключ — значение».

extension JSONValue {
    var arr: [JSONValue] { if case .array(let a) = self { return a } else { return [] } }
    var double: Double? { if case .number(let n) = self { return n } else { return nil } }
    /// Строка, число как строка; иначе пусто.
    var s: String {
        switch self {
        case .string(let v): return v
        case .number(let n): return n == n.rounded() ? String(Int(n)) : String(n)
        default: return ""
        }
    }
    var n: Int { int ?? Int(string ?? "") ?? 0 }
    var b: Bool { bool ?? false }
    var isNull: Bool { if case .null = self { return true } else { return false } }
    var keys: [String] { if case .object(let o) = self { return o.keys.sorted() } else { return [] } }
}

extension Optional where Wrapped == JSONValue {
    var arr: [JSONValue] { self?.arr ?? [] }
    var s: String { self?.s ?? "" }
    var n: Int { self?.n ?? 0 }
    var b: Bool { self?.b ?? false }
    var double: Double? { self?.double }
    var string: String? { self?.string }
    var bool: Bool? { self?.bool }
    subscript(key: String) -> JSONValue? { self?[key] ?? nil }
    var present: Bool { if let v = self, !v.isNull { return true } else { return false } }
}

/// Экран раздела: обложка, загрузка ответа, ошибка с повтором, «потянуть — обновить», окно с причиной и подтверждение.
struct AdminPage<Content: View>: View {
    let title: String
    var icon = "shield.fill"
    var tone: Tone = .blue
    var poll: Double? = nil
    let load: () async throws -> JSONValue
    @ViewBuilder let content: (JSONValue, AdminPageCtx) -> Content

    @State private var data: JSONValue?
    @State private var error: String?
    @State private var ask: ReasonAsk?
    @State private var confirm: AdminConfirm?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageCover(title: title, icon: icon, tone: tone)
                if let data {
                    content(data, AdminPageCtx(ask: $ask, confirm: $confirm, reload: { await reload() }))
                } else if let error {
                    LoadFailed(error: error) { await reload() }
                } else {
                    SkeletonRows(count: 4, image: 44)
                }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .sitePage()
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await reload() }
        .task(id: poll ?? 0) {   // опрос можно включить позже (копия базы идёт) — задача перезапустится
            await reload()
            guard let poll else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(poll))
                if !Task.isCancelled { await reload() }
            }
        }
        .sheet(item: $ask) { a in ReasonSheet(ask: a) { await reload() } }
        .adminConfirm($confirm)
    }

    private func reload() async {
        do { data = try await load(); error = nil }
        catch { if !error.isCancellation && data == nil { self.error = error.userMessage("Не загрузилось") } }
    }
}

/// Что экран раздела даёт своему содержимому: окно с причиной, подтверждение, перезагрузка.
struct AdminPageCtx {
    let ask: Binding<ReasonAsk?>
    let confirm: Binding<AdminConfirm?>
    let reload: @MainActor () async -> Void

    /// Запрос с итогом во всплывашке, после успеха — перезагрузка.
    @MainActor func act(_ url: String, _ body: [String: JSONValue] = [:], ok: String) async { await act(method: "POST", url, body, ok: ok) }

    @MainActor func act(_ method: String, _ url: String, _ body: [String: JSONValue] = [:], ok: String) async { await act(method: method, url, body, ok: ok) }

    @MainActor private func act(method: String, _ url: String, _ body: [String: JSONValue], ok: String) async {
        do {
            if method == "POST" { _ = try await API.shared.post(url, body, as: JSONValue.self) }
            else { let _: JSONValue = try await API.shared.send(method, url, body: body) }
            Haptic.success(); AppState.shared.show(ok)
            await reload()
        } catch { if !error.isCancellation { AppState.shared.show(error.userMessage(), bad: true) } }
    }
}

/// Панель раздела: заголовок, пояснение, содержимое.
struct AdminPanel<Content: View>: View {
    var title: String? = nil
    var sub: String? = nil
    var badge: (String, Bool)? = nil
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if title != nil || badge != nil {
                HStack(alignment: .firstTextBaseline) {
                    if let title { Text(title).font(.on(18, .heavy)).foregroundStyle(T.text) }
                    Spacer(minLength: 8)
                    if let badge { AdminBadge(text: badge.0, ok: badge.1) }
                }
            }
            if let sub { Text(sub).font(.on(14)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(radius: 22, padding: 16)
    }
}

struct AdminBadge: View {
    let text: String
    var ok = false
    var body: some View {
        Text(text).font(.on(12, .bold)).foregroundStyle(ok ? T.good : T.text2)
            .padding(.horizontal, 10).frame(height: 24).background(Capsule().fill(ok ? T.goodSoft : T.surface))
    }
}

/// Поле формы: подпись, поле (обычное, пароль, многострочное), подсказка.
struct AdminField: View {
    let label: String
    @Binding var text: String
    var placeholder = ""
    var help: String? = nil
    var secure = false
    var lines: Int? = nil
    var keyboard: UIKeyboardType = .default
    var mono = false
    var disabled = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.on(13.5, .semibold)).foregroundStyle(T.text2)
            Group {
                if secure { SecureField(placeholder, text: $text) }
                else if let lines { TextField(placeholder, text: $text, axis: .vertical).lineLimit(lines...lines + 6) }
                else { TextField(placeholder, text: $text) }
            }
            .font(mono ? .system(size: 13, design: .monospaced) : .on(16))
            .keyboardType(keyboard).textInputAutocapitalization(.never).autocorrectionDisabled()
            .disabled(disabled).opacity(disabled ? 0.6 : 1)
            .modifier(InputBox(multiline: lines != nil))
            if let help { Text(help).font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

/// Переключатель с подписью и пояснением (switch сайта).
struct AdminToggle: View {
    let title: String
    var sub: String? = nil
    @Binding var on: Bool
    var body: some View {
        Toggle(isOn: $on) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.on(15, .semibold)).foregroundStyle(T.text)
                if let sub { Text(sub).font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .tint(T.accentFill)
    }
}

/// Выбор из списка (select сайта): подпись и меню.
struct AdminPick: View {
    let label: String
    let options: [(String, String)]
    @Binding var value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.on(13.5, .semibold)).foregroundStyle(T.text2)
            Menu {
                ForEach(options, id: \.0) { k, t in Button(t) { value = k } }
            } label: {
                HStack {
                    Text(options.first { $0.0 == value }?.1 ?? "—").font(.on(16)).foregroundStyle(T.text).lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.muted)
                }
                .modifier(InputBox())
            }
        }
    }
}

/// Плитки цифр (stats сайта): два в ряд, в ряду — одной высоты.
struct AdminTiles: View {
    let items: [(String, String)]
    var body: some View {
        PairGrid(items: items) { value, label in
            VStack(alignment: .leading, spacing: 4) {
                Text(value).font(.on(22, .heavy)).foregroundStyle(T.text).lineLimit(1).minimumScaleFactor(0.6)
                Text(label).font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            }
            .padding(14).frame(maxWidth: .infinity, minHeight: 84, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.sunken))
        }
    }
}

/// Строки «ключ — значение».
struct AdminKV: View {
    let rows: [(String, String, Color?)]
    var body: some View {
        VStack(spacing: 8) {
            ForEach(rows.indices, id: \.self) { i in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(rows[i].0).font(.on(14)).foregroundStyle(T.muted)
                    Spacer(minLength: 8)
                    Text(rows[i].1).font(.on(14, .semibold)).foregroundStyle(rows[i].2 ?? T.text).multilineTextAlignment(.trailing)
                }
            }
        }
    }
}

/// Адрес с кнопкой «Скопировать».
struct AdminCopyRow: View {
    let text: String
    var body: some View {
        HStack(spacing: 10) {
            Text(text).font(.system(size: 13, design: .monospaced)).foregroundStyle(T.text).lineLimit(3).textSelection(.enabled)
            Spacer(minLength: 0)
            Button("Скопировать") { UIPasteboard.general.string = text; Haptic.success(); AppState.shared.show("Скопировано") }
                .buttonStyle(TButton(kind: .soft, height: 34, full: false)).font(.on(13, .semibold))
        }
        .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.sunken))
    }
}

/// Шаги «как подключить»: номер и текст (ссылки — в markdown).
struct AdminSteps: View {
    let steps: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(steps.indices, id: \.self) { i in
                HStack(alignment: .top, spacing: 10) {
                    Text("\(i + 1)").font(.on(12.5, .heavy)).foregroundStyle(T.accent)
                        .frame(width: 24, height: 24).background(Circle().fill(T.accentSoft))
                    Text(AdminText.md(steps[i])).font(.on(14)).foregroundStyle(T.text2).tint(T.accent).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// Состояние (копия, письмо, проверка): значок, жирная строка, пояснение.
struct AdminState: View {
    enum Kind { case ok, bad, run, plain }
    let kind: Kind
    let title: String
    var sub: String = ""
    var body: some View {
        let tone: Color = kind == .ok ? T.good : kind == .bad ? T.danger : kind == .run ? T.accent : T.text2
        HStack(alignment: .top, spacing: 10) {
            Group {
                if kind == .run { ProgressView().controlSize(.small) }
                else { Image(systemName: kind == .ok ? "checkmark.circle.fill" : kind == .bad ? "exclamationmark.triangle.fill" : "clock").font(.system(size: 18, weight: .semibold)) }
            }
            .foregroundStyle(tone).frame(width: 22)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.on(14.5, .bold)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                if !sub.isEmpty { Text(sub).font(.on(13)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 0)
        }
        .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(tone.opacity(0.08)))
    }
}

/// Предупреждение (banner warn / danger сайта).
struct AdminBanner: View {
    let text: String
    var danger = false
    /// Как в карточке пользователя: жирный заголовок и пояснение, красным.
    init(title: String, text: String? = nil) { self.text = "**\(title)**" + (text.map { " " + $0 } ?? ""); danger = true }
    init(text: String, danger: Bool = false) { self.text = text; self.danger = danger }
    var body: some View {
        Text(AdminText.md(text)).font(.on(14)).foregroundStyle(danger ? T.danger : T.warn).tint(T.accent)
            .fixedSize(horizontal: false, vertical: true)
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(danger ? T.dangerSoft : T.warnSoft))
    }
}

/// Капсулы выбора (chip / seg сайта): выбранная — кобальтовая, как во всём приложении.
struct AdminChips: View {
    let items: [(String, String)]
    @Binding var value: String
    var onChange: (() -> Void)? = nil
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(items, id: \.0) { k, t in
                    Button { value = k; Haptic.select(); onChange?() } label: {
                        Text(t).font(.on(14, .semibold)).foregroundStyle(value == k ? .white : T.text2)
                            .padding(.horizontal, 14).frame(height: 36).background(Capsule().fill(value == k ? T.accentFill : T.surface))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .scrollClipDisabled()
    }
}

/// Вкладки раздела (seg adm-tabs сайта): выбранная — белая на сером; число у вкладки по желанию.
/// Полоса вкладок: выбранная не прячется за краем — при открытии и смене прокручивается на виду (adminSubNav сайта).
struct AdminTabStrip<Content: View>: View {
    let current: String
    @ViewBuilder let content: Content
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 4) { content }.padding(4) }
                .background(Capsule().fill(T.sunken))
                .clipShape(Capsule())
                .task(id: current) { try? await Task.sleep(for: .milliseconds(120)); withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(current, anchor: .center) } }
        }
    }
}

/// Кнопки в несколько строк, каждая строка — во всю ширину.
struct FillRows: Layout {
    var spacing: CGFloat = 8

    private func rows(_ width: CGFloat, _ subviews: Subviews) -> [[(LayoutSubview, CGSize)]] {
        var out: [[(LayoutSubview, CGSize)]] = [[]]
        var x: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0, x + s.width > width + 0.5 { out.append([]); x = 0 }
            out[out.count - 1].append((v, s))
            x += s.width + spacing
        }
        return out.filter { !$0.isEmpty }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.map { $0.sizeThatFits(.unspecified).width }.reduce(0, +)
        let r = rows(width, subviews)
        return CGSize(width: width, height: r.map { $0.map(\.1.height).max() ?? 0 }.reduce(0, +) + spacing * CGFloat(max(0, r.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for r in rows(max(proposal.width ?? bounds.width, bounds.width), subviews) {
            let h = r.map(\.1.height).max() ?? 0
            let extra = max(0, bounds.width - r.map(\.1.width).reduce(0, +) - spacing * CGFloat(r.count - 1)) / CGFloat(r.count)
            var x = bounds.minX
            for (v, s) in r {
                v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: s.width + extra, height: h))
                x += s.width + extra + spacing
            }
            y += h + spacing
        }
    }
}

/// Разделы модерации кнопками в две строки (29.12, выбор владельца): ничего не прячется за краем.
struct AdminTabRows: View {
    let items: [(String, String, Int)]
    let current: String
    let pick: (String) -> Void

    var body: some View {
        FillRows {
            ForEach(items, id: \.0) { k, t, n in
                let on = k == current
                Button { if !on { Haptic.select(); pick(k) } } label: {
                    HStack(spacing: 8) {
                        Text(t).font(.on(15.5, on ? .bold : .semibold)).foregroundStyle(on ? .white : T.text).lineLimit(1)
                        if n > 0 {
                            Text("\(n)").font(.on(13, .heavy)).foregroundStyle(on ? Color(hex: 0x2A47C9) : T.accent)
                                .padding(.horizontal, 6).frame(minWidth: 22, minHeight: 22).background(Capsule().fill(on ? .white : T.accentSoft))
                        }
                    }
                    .padding(.horizontal, 16).frame(maxWidth: .infinity).frame(height: 48)
                    .background { if on { Capsule().fill(T.accentFill) } else { Capsule().fill(T.raisedSm) } }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

struct AdminTabs: View {
    let items: [(String, String, Int)]
    let current: String
    let pick: (String) -> Void
    var body: some View {
        AdminTabStrip(current: current) {
            ForEach(items, id: \.0) { k, t, n in
                let on = k == current
                Button { if !on { Haptic.select(); pick(k) } } label: {
                    HStack(spacing: 6) {
                        Text(t).font(.on(14, .semibold))
                        if n > 0 { Text("\(n)").font(.on(13, .heavy)).foregroundStyle(T.muted) }
                    }
                    .foregroundStyle(on ? T.text : T.text2)
                    .padding(.horizontal, 14).frame(height: 38)
                    .background(Capsule().fill(on ? T.card : .clear).shadow(color: .black.opacity(on ? 0.08 : 0), radius: 5, y: 2))
                }
                .buttonStyle(.plain)
                .id(k)
            }
        }
    }
}

enum AdminText {
    /// Текст с **жирным** и [ссылками](https://…); не разобрался — как есть.
    static func md(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }
    static func rub(_ n: Int) -> String { "\(Fmt.number(n)) ₽" }
    /// «3 ч 20 мин», «45 мин», «2 дн 4 ч» — как fmtDur сайта.
    static func dur(_ ms: Double?) -> String {
        guard let ms else { return "—" }
        let m = max(1, Int(ms / 60000))
        if m < 60 { return "\(m) мин" }
        if m < 1440 { return m % 60 == 0 ? "\(m / 60) ч" : "\(m / 60) ч \(m % 60) мин" }
        let h = (m % 1440) / 60
        return h == 0 ? "\(m / 1440) дн" : "\(m / 1440) дн \(h) ч"
    }
    /// «12 МБ», «1,4 ГБ».
    static func bytes(_ b: Double) -> String {
        if b >= 1_073_741_824 { return String(format: "%.1f ГБ", b / 1_073_741_824).replacingOccurrences(of: ".", with: ",") }
        if b >= 1_048_576 { return "\(Int((b / 1_048_576).rounded())) МБ" }
        return "\(max(1, Int((b / 1024).rounded()))) КБ"
    }
}

/// Кнопка «Сохранить»: крутилка, пока идёт запрос.
struct AdminSave: View {
    var title = "Сохранить"
    var kind: TButton.Kind = .dark
    let action: () async -> Void
    @State private var busy = false
    var body: some View {
        Button { Task { busy = true; await action(); busy = false } } label: {
            if busy { ProgressView().tint(kind == .soft || kind == .line ? T.text : .white) } else { Text(title) }
        }
        .buttonStyle(TButton(kind: kind, height: 46)).disabled(busy)
    }
}

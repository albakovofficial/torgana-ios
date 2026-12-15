import SwiftUI

// Пульт модерации (/admin сайта на телефоне): обложка «Модерация» со счётчиком, лента «Ждут решения» с фильтрами
// и решением прямо в карточке, под ней — разделы списком.
struct AdminHub: View {
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var app: AppState
    @State private var tasks: [InboxTask]?
    @State private var error: String?
    @State private var filter = ""
    @State private var ask: ReasonAsk?
    @State private var busy: UUID?

    private static let filters = [("", "Все"), ("people", "Люди"), ("listings", "Объявления"), ("biz", "Бизнес")]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageCover(title: "Модерация", sub: tasks.map { waitText($0.count) }, icon: "shield.fill", tone: .blue)
                if let tasks {
                    inbox(tasks)
                } else if let error {
                    LoadFailed(error: error) { await load() }
                } else {
                    SkeletonRows(count: 4, image: 44)
                }
                sections.padding(.top, 10)
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .sitePage()
        .refreshable { await load() }
        .task { await load() }
        .sheet(item: $ask) { a in ReasonSheet(ask: a) { await load() } }
    }

    private func waitText(_ n: Int) -> String { n == 0 ? "Всё разобрано" : "\(n) \(Fmt.plural(n, "ждёт", "ждут", "ждут")) решения" }

    private func load() async {
        do { tasks = try await InboxBuilder.load(); error = nil }
        catch { if !error.isCancellation { self.error = error.userMessage("Не получилось загрузить задачи") } }
    }

    // MARK: лента

    @ViewBuilder private func inbox(_ all: [InboxTask]) -> some View {
        let list = all.filter { filter.isEmpty || $0.kind.group == filter }
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Ждут решения").font(.on(22, .heavy)).foregroundStyle(T.text)
                if !all.isEmpty { Text("\(all.count)").font(.on(22, .heavy)).foregroundStyle(T.accent) }
            }
            Text("Сначала споры и вызовы поддержки, потом объявления и бизнес").font(.on(13.5)).foregroundStyle(T.muted)
        }
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Self.filters, id: \.0) { k, t in
                    let n = k.isEmpty ? all.count : all.filter { $0.kind.group == k }.count
                    Chip(title: "\(t) · \(n)", on: filter == k) { filter = k; Haptic.select() }
                }
            }
        }
        .scrollClipDisabled()
        if list.isEmpty {
            EmptyState(icon: "checkmark.circle", title: "Всё разобрано", text: "Новые задачи появятся здесь сами.")
        } else {
            VStack(spacing: 10) { ForEach(list) { card($0) } }
        }
    }

    private func card(_ x: InboxTask) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ToneTile(icon: x.kind.icon, tone: x.kind.tone, size: 40)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(x.kind.title).font(.on(11.5, .bold)).foregroundStyle(x.kind.tone.color)
                        .padding(.horizontal, 8).frame(height: 22).background(Capsule().fill(x.kind.tone.color.opacity(0.12)))
                    Spacer(minLength: 0)
                    if x.at > 0 { Text(adminAgo(x.at)).font(.on(12.5)).foregroundStyle(T.muted) }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(x.title).font(.on(15.5, .bold)).foregroundStyle(T.text).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                    if !x.meta.isEmpty { Text(x.meta).font(.on(13)).foregroundStyle(T.muted).lineLimit(3) }
                }
                if let f = x.flag, !f.isEmpty {
                    Label(f, systemImage: "exclamationmark.triangle.fill").font(.on(13, .semibold)).foregroundStyle(x.warn ? T.warn : T.danger)
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill((x.warn ? T.warn : T.danger).opacity(0.1)))
                }
                let note = [x.note, x.quote].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
                if !note.isEmpty {
                    Text(note).font(.on(13.5)).foregroundStyle(T.text2).lineLimit(5).padding(10).frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(T.surface))
                }
                // Кнопки в ряд; не помещаются — столбиком (как перенос кнопок на сайте).
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { ForEach(x.actions) { a in button(a) } }
                    VStack(alignment: .leading, spacing: 8) { ForEach(x.actions) { a in button(a) } }
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.card))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(T.line, lineWidth: 1))
    }

    @ViewBuilder private func button(_ a: InboxAction) -> some View {
        if a.kind == .link {
            Button { if let p = a.path { nav.open(path: p) } } label: {
                Text(a.title).font(.on(14, .semibold)).foregroundStyle(T.accent).frame(height: 38).padding(.horizontal, 4)
            }
            .buttonStyle(.plain)
        } else {
            let kind: TButton.Kind = a.kind == .accent ? .accent : a.kind == .danger ? .red : .soft
            Button { run(a) } label: { if busy == a.id { ProgressView() } else { Text(a.title) } }
                .buttonStyle(TButton(kind: kind, height: 38, full: false)).disabled(busy != nil)
        }
    }

    private func run(_ a: InboxAction) {
        if let r = a.ask { ask = r; return }
        if let p = a.path { nav.open(path: p); return }
        guard let url = a.post else { return }
        busy = a.id
        Task { await AdminAct.post(url, a.body, ok: a.ok) { await load() }; busy = nil }
    }

    // MARK: разделы

    private var sections: some View {
        SettingsGroup(title: "Разделы") {
            row("Объявления", "проверка, жалобы, апелляции, все статусы", "tag.fill", .blue) { nav.open(path: "/admin?status=pending") }
            Divider().overlay(T.line).padding(.leading, 66)
            row("Люди", "поиск, блокировка, сделки, чаты, поддержка", "person.2.fill", .blue) { nav.push(.admin(.users(.all))) }
            Divider().overlay(T.line).padding(.leading, 66)
            row("Статистика", "сводка и откуда приходят", "chart.bar.fill", .blue) { nav.open(path: "/admin?status=dash") }
            Divider().overlay(T.line).padding(.leading, 66)
            row("Настройки", "деньги, журнал, почта, приложение", "gearshape.fill", .gray) { nav.open(path: "/admin?status=settings") }
        }
    }

    private func row(_ title: String, _ sub: String, _ icon: String, _ tone: Tone, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ToneTile(icon: icon, tone: tone, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.on(15.5, .bold)).foregroundStyle(T.text)
                    Text(sub).font(.on(13)).foregroundStyle(T.muted).lineLimit(2)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.faint)
            }
            .padding(.horizontal, 14).padding(.vertical, 12).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

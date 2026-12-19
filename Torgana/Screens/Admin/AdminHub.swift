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

    // Как пульт сайта на телефоне (admin-inbox.js, app.css .inb-*): фильтры-капсулы, карточки без значка,
    // плашка вида и «сколько ждёт», кнопки по две в ряд, ссылка — под ними по центру.
    @ViewBuilder private func inbox(_ all: [InboxTask]) -> some View {
        let list = all.filter { filter.isEmpty || $0.kind.group == filter }
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Self.filters, id: \.0) { k, t in
                    let n = k.isEmpty ? all.count : all.filter { $0.kind.group == k }.count
                    Button { filter = k; Haptic.select() } label: {
                        HStack(spacing: 6) {
                            Text(t).font(.on(14, .semibold))
                            Text("\(n)").font(.on(14, .bold)).opacity(0.65)
                        }
                        .foregroundStyle(filter == k ? T.onInk : T.text2)
                        .padding(.horizontal, 14).frame(height: 36)
                        .background(Capsule().fill(filter == k ? T.ink : T.surface))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .scrollClipDisabled()
        if list.isEmpty {
            EmptyState(icon: "checkmark.circle", title: "Всё разобрано", text: "Новые задачи появятся здесь сами.")
        } else {
            let batches = AdminBatch.of(list.compactMap { $0.pending }.filter { $0.uid > 0 }.map { (id: $0.id, uid: $0.uid, name: $0.author) })
            VStack(spacing: 12) {
                ForEach(list) { x in
                    if let p = x.pending {
                        if let b = batches[p.id] { AdminBatchCard(batch: b, ask: $ask) }   // 1.106.0: пачка от одного автора
                        AdminPendingRow(id: p.id, title: x.title, photo: p.photo, price: p.price, meta: p.meta, flags: p.flags, checks: p.checks, edited: p.edited, ask: $ask) { await load() }
                    } else { card(x) }
                }
            }
        }
    }

    private func card(_ x: InboxTask) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(x.kind.title).font(.on(12, .bold)).foregroundStyle(x.kind.tone.color)
                    .padding(.horizontal, 9).frame(height: 24).background(Capsule().fill(x.kind.tone.color.opacity(0.12)))
                if x.at > 0 { Text(adminAgo(x.at)).font(.on(12.5)).foregroundStyle(T.muted) }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(x.title).font(.on(16, .bold)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                if !x.meta.isEmpty { Text(x.meta).font(.on(13.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
            }
            if let f = x.flag, !f.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle").font(.system(size: 13, weight: .bold)).padding(.top, 1)
                    Text(f).font(.on(13.5, .semibold)).fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(x.warn ? T.warn : T.danger)
                .padding(.horizontal, 12).padding(.vertical, 9).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill((x.warn ? T.warn : T.danger).opacity(0.1)))
            }
            let note = [x.note, x.quote].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
            if !note.isEmpty {
                Text(note).font(.on(13.5)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12).padding(.vertical, 9).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(T.surface))
            }
            AdminActionsView(list: x.actions, ask: $ask) { await load() }.padding(.top, 2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.card))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(T.line, lineWidth: 1))
    }

    // MARK: разделы

    private var sections: some View {
        SettingsGroup(title: "Разделы") {
            row("Объявления", "проверка, жалобы, апелляции, все статусы", "tag.fill", .blue) { nav.push(.admin(.listings(.pending))) }
            Divider().overlay(T.line).padding(.leading, 66)
            row("Люди", "поиск, блокировка, сделки, чаты, поддержка", "person.2.fill", .blue) { nav.push(.admin(.users(.all))) }
            Divider().overlay(T.line).padding(.leading, 66)
            row("Статистика", "сводка, посещаемость, откуда приходят", "chart.bar.fill", .blue) { nav.push(.admin(.stats("dash"))) }
            Divider().overlay(T.line).padding(.leading, 66)
            row("Настройки", "деньги, журнал, почта, приложение", "gearshape.fill", .gray) { nav.push(.admin(.settings)) }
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

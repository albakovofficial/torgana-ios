import SwiftUI

// «Ждут решения» списком (admin-inbox.js сайта на телефоне): отборы, карточки задач и решение прямо в них.
// С пульта сюда ведут капсулы «Объявления 7», «Поддержка 2» и «Все N списком».

/// Отборы ленты: ключ группы задач и название. «people» из старых push — это «Сделки».
enum InboxFilter {
    static let all = [("", "Все"), ("listings", "Объявления"), ("support", "Поддержка"), ("deals", "Сделки"), ("biz", "Бизнес")]
    static func key(_ f: String?) -> String { f == "people" ? "deals" : all.contains { $0.0 == f } ? f ?? "" : "" }
}

struct AdminTasksView: View {
    @State var filter: String
    @State private var tasks: [InboxTask]?
    @State private var error: String?
    @State private var ask: ReasonAsk?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                AdminHead(title: "Ждут решения", sub: tasks.map { $0.isEmpty ? "Всё разобрано" : "Сначала самые срочные" })
                if let tasks { list(tasks) }
                else if let error { LoadFailed(error: error) { await load() } }
                else { SkeletonRows(count: 4, image: 44) }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .sitePage()
        .refreshable { await load() }
        .task { await load() }
        .sheet(item: $ask) { a in ReasonSheet(ask: a) { await load() } }
    }

    private func load() async {
        do { tasks = try await InboxBuilder.load(); error = nil }
        catch { if !error.isCancellation { self.error = error.userMessage("Не получилось загрузить задачи") } }
    }

    @ViewBuilder private func list(_ all: [InboxTask]) -> some View {
        let list = all.filter { filter.isEmpty || $0.kind.group == filter }
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(InboxFilter.all, id: \.0) { k, t in
                    let n = k.isEmpty ? all.count : all.filter { $0.kind.group == k }.count
                    Button { filter = k; Haptic.select() } label: {
                        HStack(spacing: 6) {
                            Text(t).font(.on(14, .semibold))
                            Text("\(n)").font(.on(14, .bold)).opacity(0.65)
                        }
                        .foregroundStyle(filter == k ? .white : T.text2)
                        .padding(.horizontal, 14).frame(height: 36)
                        .background { if filter == k { Capsule().fill(T.accentFill) } else { Capsule().fill(T.raisedSm) } }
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
                    } else { AdminTaskCard(task: x, ask: $ask) { await load() } }
                }
            }
        }
    }
}

/// Карточка задачи: значок вида, плашка, сколько ждёт, что случилось и решения.
struct AdminTaskCard: View {
    let task: InboxTask
    @Binding var ask: ReasonAsk?
    let reload: @MainActor () async -> Void

    var body: some View {
        let x = task
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                SoftIcon(icon: x.kind.icon, tone: x.kind.soft, size: 40)
                Text(x.kind.title).font(.on(15, .bold)).foregroundStyle(x.kind.soft.ink).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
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
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(T.sunken))
            }
            AdminActionsView(list: x.actions, ask: $ask, reload: reload).padding(.top, 2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raised))
    }
}

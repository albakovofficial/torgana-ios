import SwiftUI

// Пульт модерации (решение владельца 31.12, вариант А1 — как /admin сайта на телефоне): поиск, сколько ждёт решения
// и «Разобрать», разделы «живыми плитками», продажи и самая срочная задача. Весь список — AdminTasksView.
struct AdminHub: View {
    @EnvironmentObject private var nav: Nav
    @State private var tasks: [InboxTask]?
    @State private var tiles: JSONValue?
    @State private var error: String?
    @State private var ask: ReasonAsk?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                AdminHead(title: "Модерация", sub: AdminHello.text())
                if let tasks, let tiles {
                    AdminSearch().zIndex(1)
                    AdminWaiting(tasks: tasks)
                    AdminHomeTiles(d: tiles)
                    if let first = tasks.first { urgent(first, of: tasks.count) }
                } else if let error {
                    LoadFailed(error: error) { await load() }
                } else {
                    SkeletonRows(count: 4, image: 44)
                }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .scrollDismissesKeyboard(.interactively)
        .shotBottom()
        .sitePage()
        .refreshable { await load() }
        .task { await load() }
        .sheet(item: $ask) { a in ReasonSheet(ask: a) { await load() } }
    }

    private func load() async {
        do {
            async let list = InboxBuilder.load()
            async let sum: JSONValue = API.shared.get("/api/admin/tiles")
            let (a, b) = try await (list, sum)
            tasks = a; tiles = b; error = nil
        } catch { if !error.isCancellation { self.error = error.userMessage("Не получилось загрузить модерацию") } }
    }

    @ViewBuilder private func urgent(_ x: InboxTask, of n: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Самое срочное").font(.on(19, .heavy)).foregroundStyle(T.text)
            Spacer()
            if n > 1 { Button("Все \(n) списком") { nav.push(.admin(.tasks(""))) }.font(.on(15, .semibold)).foregroundStyle(T.accent).buttonStyle(QuietStyle()) }
        }
        .padding(.horizontal, 4).padding(.top, 8)
        if let p = x.pending {
            AdminPendingRow(id: p.id, title: x.title, photo: p.photo, price: p.price, meta: p.meta, flags: p.flags, checks: p.checks, edited: p.edited, ask: $ask) { await load() }
        } else {
            AdminTaskCard(task: x, ask: $ask) { await load() }
        }
    }
}

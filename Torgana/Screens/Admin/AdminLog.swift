import SwiftUI

/// «Журнал действий»: кто, когда и почему — с фильтром по модератору и виду, «Показать ещё».
struct AdminLogView: View {
    @State private var admin = ""
    @State private var type = ""
    @State private var items: [AdminLogItem] = []
    @State private var admins: [(String, String)] = [("", "Все модераторы")]
    @State private var more = false
    @State private var loaded = false
    @State private var error: String?

    private struct Page: Decodable {
        let items: [AdminLogItem]
        let admins: [AdminBrief]
        let more: Bool?
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                PageCover(title: "Журнал действий", icon: "list.bullet", tone: .gray)
                AdminPick(label: "Модератор", options: admins, value: Binding(get: { admin }, set: { admin = $0; Task { await load(reset: true) } }))
                AdminChips(items: [("", "Все"), ("listings", "Объявления"), ("users", "Пользователи"), ("support", "Поддержка")], value: $type) { Task { await load(reset: true) } }
                if loaded {
                    AdminLogList(items: items, empty: "Здесь появятся решения модераторов: кто, когда и почему.")
                    if more { AdminSave(title: "Показать ещё", kind: .soft) { await load(reset: false) } }
                } else if let error {
                    LoadFailed(error: error) { await load(reset: true) }
                } else {
                    SkeletonRows(count: 6, image: 10)
                }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .sitePage()
        .refreshable { await load(reset: true) }
        .task { if !loaded { await load(reset: true) } }
    }

    private func load(reset: Bool) async {
        do {
            let p: Page = try await API.shared.get("/api/admin/log", query: ["admin": admin, "type": type, "offset": String(reset ? 0 : items.count)])
            items = reset ? p.items : items + p.items
            admins = [("", "Все модераторы")] + p.admins.map { (String($0.id), $0.name) }
            more = p.more == true; loaded = true; error = nil
        } catch { if !error.isCancellation && !loaded { self.error = error.userMessage("Не загрузилось") } }
    }
}

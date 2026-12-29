import SwiftUI

/// Нашлось мало — поиск не обрывается (как moreLike сайта, search.js): ниже объявления того же раздела,
/// а если не нашлось ничего или раздел пуст — свежие.
struct SearchMore: View {
    @ObservedObject var feed: Feed
    let query: SearchQuery
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @State private var items: [ListingCard] = []
    @State private var category = ""
    private static let few = 4

    /// Что показываем: пусто — ничего не добавляем (нашлось достаточно или ещё грузится).
    private var key: String {
        guard let n = feed.total, n <= Self.few, !feed.loading, feed.error == nil else { return "" }
        return "\(query.city)|" + (feed.items.isEmpty ? "0" : feed.items.map { String($0.id) }.joined(separator: ","))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !key.isEmpty, !items.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).font(.on(20, .heavy)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button("Все") { nav.push(.search(target)) }.font(.on(15, .bold)).foregroundStyle(T.accent).buttonStyle(QuietStyle())
                }
                ListingGrid(items: items)
            }
        }
        .task(id: key) { await load() }
    }

    private var title: String { app.config?.category(category).map { "Ещё в разделе «\($0.name)»" } ?? "Свежие объявления" }
    private var target: SearchQuery { var q = SearchQuery(); q.category = category; if category.isEmpty { q.sort = "new" }; return q }

    private func load() async {
        items = []
        guard !key.isEmpty else { return }
        let seen = Set(feed.items.map(\.id))
        let cat = feed.items.first?.category ?? ""
        if !cat.isEmpty {
            var p = ["category": cat]
            if !query.city.isEmpty { p["city"] = query.city }
            let found = await pull(p, seen)
            if !found.isEmpty { category = cat; items = found; return }
        }
        let fresh = await pull(["sort": "new"], seen)
        if Task.isCancelled { return }
        category = ""; items = fresh
    }

    private func pull(_ p: [String: String], _ seen: Set<Int>) async -> [ListingCard] {
        let page: ListingsPage? = try? await API.shared.get("/api/listings", query: p.merging(["limit": "12"]) { a, _ in a })
        return Array((page?.items ?? []).filter { !seen.contains($0.id) }.prefix(8))
    }
}

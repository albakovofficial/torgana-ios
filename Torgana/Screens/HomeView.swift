import SwiftUI

// Главная: поиск, разделы, свежие объявления в городе (как главная сайта).
struct HomeView: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @Environment(\.scenePhase) private var phase
    @StateObject private var feed = Feed()
    @State private var category: String?
    @State private var cityPicker = false

    private var seeAll: some View {
        Button("Смотреть все") { nav.push(.search(query)) }
            .font(.on(15, .semibold)).foregroundStyle(T.text).frame(height: 44)
    }

    var body: some View {
        TabScroll(tab: .home) {
            VStack(alignment: .leading, spacing: 0) {
                searchBar.padding(.top, 4)
                categories.padding(.top, 14)
                // Не помещается в строку (крупный шрифт) — «Смотреть все» под заголовком, без обрезанных слов.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center) {
                        Text(title).font(.on(22, .bold)).foregroundStyle(T.text).fixedSize()
                        Spacer()
                        seeAll.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(title).font(.on(22, .bold)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                        seeAll
                    }
                }
                .padding(.top, 16)
                FeedView(feed: feed).padding(.top, 14)
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .refreshable { await feed.reload(query) }
        .task(id: query) { await feed.reload(query); app.feedReady = true }
        // Как на сайте: вернулись на главную (с другой вкладки, из объявления, из фона) — свежие объявления сверху.
        // Раньше лента обновлялась только при смене города/раздела или потягиванием, и одобренное в модерации не появлялось.
        .onAppear { feed.freshen() }
        .onChange(of: phase) { _, p in if p == .active { feed.freshen() } }
        .sitePage()
        .sheet(isPresented: $cityPicker) { OptionPicker(title: "Город", options: app.config?.cities ?? [], value: $app.city, any: "Вся Россия") }
    }

    private var query: SearchQuery {
        var q = SearchQuery()
        q.city = app.city
        q.category = category ?? ""
        return q
    }

    private var title: String { app.config?.category(category)?.name ?? "Все объявления" }

    // Поиск — первым на экране (шапки нет, решение 7.12); справа — колокольчик, у гостя — вход.
    private var searchBar: some View {
        HStack(spacing: 10) {
            SearchCapsule(city: app.city, onField: {
                var q = query
                q.focus = true
                nav.push(.search(q))
            }, onCity: { cityPicker = true }, onGo: { nav.push(.search(query)) })
            if app.me != nil {
                BellButton()
            } else {
                Button { app.menuOpen = true } label: {
                    Image(systemName: "person").font(.system(size: 18, weight: .semibold)).foregroundStyle(T.accent)
                        .frame(width: 50, height: 50).background(Circle().fill(T.accentSoft))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Войти и меню")
            }
        }
    }

    private var categories: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip(title: "Все", icon: "list.bullet", on: category == nil) { Haptic.select(); category = nil }
                ForEach(app.config?.categories ?? []) { c in
                    Chip(title: c.name, icon: CatIcon.of(c.id), on: category == c.id) {
                        Haptic.select()
                        category = category == c.id ? nil : c.id
                    }
                }
            }
            .padding(.horizontal, 20)
        }
        .padding(.horizontal, -20)
    }
}

// Лента с подгрузкой: 24 объявления, следующие — при прокрутке до конца.
@MainActor
final class Feed: ObservableObject {
    @Published var items: [ListingCard] = []
    @Published var total: Int?
    @Published var loading = false
    /// Загружается заново (другой запрос, фильтр, город) — старое приглушено, пока не придёт новое.
    @Published var refreshing = false
    @Published var error: String?
    private var query = SearchQuery()
    private var done = false
    private var gen = 0
    private var retried = false
    private var loadedAt = Date.distantPast

    func reload(_ q: SearchQuery) async {
        query = q
        gen += 1
        done = false
        retried = false
        error = nil
        if items.isEmpty { loading = true } else { refreshing = true }
        await load(reset: true, gen: gen)
        refreshing = false
    }

    func retry() { Task { await reload(query) } }

    /// Тихо подтянуть первую страницу, если лента старше 15 секунд: новое — сверху, изменённое — на месте,
    /// пролистанное дальше остаётся. Без приглушения и скелетона.
    func freshen() {
        guard !items.isEmpty, !loading, Date().timeIntervalSince(loadedAt) > 15 else { return }
        let g = gen
        var params = query.params
        params["limit"] = "24"
        params["offset"] = "0"
        Task {
            guard let page: ListingsPage = try? await API.shared.get("/api/listings", query: params), g == gen else { return }
            loadedAt = Date()
            total = page.total
            if items.count <= 24 {
                items = page.items
                done = page.items.count < 24
            } else {
                let fresh = Dictionary(page.items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
                let old = Set(items.map(\.id))
                items = page.items.filter { !old.contains($0.id) } + items.map { fresh[$0.id] ?? $0 }
            }
        }
    }

    func more() {
        guard !loading, !done, error == nil else { return }
        let g = gen
        Task { await load(reset: false, gen: g) }
    }

    private func load(reset: Bool, gen g: Int) async {
        loading = true
        defer { if g == gen { loading = false } }
        var params = query.params
        params["limit"] = "24"
        params["offset"] = String(reset ? 0 : items.count)
        do {
            let page: ListingsPage = try await API.shared.get("/api/listings", query: params)
            guard g == gen else { return }
            items = reset ? page.items : items + page.items.filter { n in !items.contains { $0.id == n.id } }
            total = page.total
            done = page.items.count < 24
            if reset { loadedAt = Date() }
        } catch is CancellationError {
            return
        } catch {
            guard g == gen else { return }
            // Первая загрузка не удалась (сеть просыпается после фона, лифт) — тихо пробуем ещё раз через 1,5 с.
            if reset && items.isEmpty && !retried {
                retried = true
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                if g == gen { await load(reset: true, gen: g) }
                return
            }
            if reset { items = [] }
            self.error = error.userMessage()
        }
    }
}

struct FeedView: View {
    @ObservedObject var feed: Feed
    var emptyIcon = "square.grid.2x2"
    var emptyTitle = "Здесь появятся первые объявления"
    var emptyText = "Разместите своё — это бесплатно и займёт пару минут."
    var seller = true

    var body: some View {
        if feed.items.isEmpty {
            if feed.loading { SkeletonGrid() }
            else if let e = feed.error { LoadFailed(error: e) { feed.retry() } }
            else { EmptyState(icon: emptyIcon, title: emptyTitle, text: emptyText) }
        } else {
            ListingGrid(items: feed.items, seller: seller) { feed.more() }
                .opacity(feed.refreshing ? 0.45 : 1)
                .animation(.easeOut(duration: 0.2), value: feed.refreshing)
            if feed.loading { ProgressView().tint(T.accent).frame(maxWidth: .infinity).padding(.vertical, 20) }
        }
    }
}

// Выбор из длинного списка с поиском: город, марка и модель машины.
struct OptionPicker: View {
    let title: String
    let options: [String]
    @Binding var value: String
    /// Строка «без выбора» вверху списка («Вся Россия»).
    var any: String? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var q = ""

    var body: some View {
        NavigationStack {
            List {
                if q.isEmpty, let any { row(any, value: "") }
                ForEach(filtered, id: \.self) { row($0, value: $0) }
            }
            .listStyle(.plain)
            .searchable(text: $q, placement: .navigationBarDrawer(displayMode: .always), prompt: title)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }
        }
        .presentationDragIndicator(.visible)
    }

    private var filtered: [String] {
        let k = { (x: String) in x.lowercased().replacingOccurrences(of: "-", with: "").replacingOccurrences(of: " ", with: "") }
        let t = k(q.trimmingCharacters(in: .whitespaces))
        return t.isEmpty ? options : options.filter { k($0).contains(t) }
    }

    private func row(_ title: String, value: String) -> some View {
        Button {
            self.value = value
            Haptic.select()
            dismiss()
        } label: {
            HStack {
                Text(title).font(.on(17)).foregroundStyle(T.text)
                Spacer()
                if self.value == value { Image(systemName: "checkmark").foregroundStyle(T.accent).font(.system(size: 15, weight: .bold)) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

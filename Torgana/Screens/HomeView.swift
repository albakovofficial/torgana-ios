import SwiftUI

// Главная (16.12, вариант Б «Подборки»; 20.12 — мягкий стиль: знак и колокольчик сверху, вдавленный поиск), вкладки «Для вас / Рядом / Новые / Даром»,
// разделы плитками (нажатие — страница раздела, SectionTop.swift), «Продайте ненужное», «Рядом с вами» и лента без строки продавца. Части — HomeParts.swift.
struct HomeView: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @Environment(\.scenePhase) private var phase
    @StateObject private var feed = Feed(keep: true)
    @StateObject private var near = Feed(keep: true)
    @StateObject private var nearby = NearModel()   // вкладка «Рядом» — своя страница (NearView)
    @State private var cityPicker = false
    private var tab: HomeTab { nav.homeTab }

    var body: some View {
        TabScroll(tab: .home) {
            VStack(alignment: .leading, spacing: 0) {
                header.padding(.top, 2)
                searchBar.padding(.top, 14)
                HomeTabs(tab: $nav.homeTab).padding(.top, 14)
                if tab == .near { NearView(m: nearby) { cityPicker = true }.padding(.top, 18) } else { feedPart }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .refreshable {
            if tab == .near { await nearby.load(city: app.city); return }
            await feed.reload(query)
            if showNear { await near.reload(nearQuery) }
        }
        .task(id: tab == .near ? nil : query) {
            if tab != .near {
                if feed.restore(query) { app.feedReady = true }   // лента с прошлого раза — заставке ждать нечего
                await feed.reload(query)
            }
            app.feedReady = true
        }
        .task(id: showNear ? nearQuery : nil) { if showNear { await near.reload(nearQuery) } }
        // Как на сайте: вернулись на главную (с другой вкладки, из объявления, из фона) — свежие объявления сверху.
        .onAppear { feed.freshen() }
        .onChange(of: phase) { _, p in if p == .active { feed.freshen() } }
        .sitePage()
        .sheet(isPresented: $cityPicker) { OptionPicker(title: "Город", options: app.cities, value: $app.city, any: "Вся Россия") }
    }

    @ViewBuilder private var feedPart: some View {
        HomeCategories(categories: app.config?.categories ?? []).padding(.top, 20)
            .zIndex(1)   // поверх баннера: нажатия рядом с плитками достаются плиткам
        HomeSellBanner { nav.open(path: "/new") }.padding(.top, 12)
        if app.me != nil { ReviewAskBanner() }   // 21.12: «Оцените продавца» — сделка без отзыва
        if showNear {
            HomeNearRow(feed: near) { var q = SearchQuery(); q.city = app.city; q.sort = "new"; nav.push(.search(q)) }
                .padding(.top, 22)
        }
        Text(title).font(.on(22, .heavy)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
            .padding(.top, 22)
        FeedView(feed: feed, emptyIcon: "square.grid.2x2", emptyTitle: emptyTitle, emptyText: emptyText)
            .padding(.top, 14)   // 16.12, карточка C: продавец и оценка — и на главной
    }

    private var showNear: Bool { tab == .forYou && !app.city.isEmpty }

    private var query: SearchQuery {
        var q = SearchQuery()
        q.city = app.city
        if tab == .new { q.sort = "new" }
        if tab == .free { q.max = "0" }
        return q
    }

    private var nearQuery: SearchQuery {
        var q = SearchQuery()
        q.city = app.city
        q.sort = "new"
        return q
    }

    /// Пусто — по разделу, «Даром» и городу, как на сайте (было одно «Здесь появятся первые объявления» на всё).
    private var emptyTitle: String {
        let where_ = app.city.isEmpty ? "" : " в городе \(app.city)"
        if tab == .free { return "Даром пока ничего нет" + where_ }
        return app.city.isEmpty ? "Здесь появятся первые объявления" : "В городе \(app.city) пока нет объявлений"
    }
    private var emptyText: String {
        if tab == .free { return "Отдаёте что-то бесплатно? Поставьте цену 0 ₽ — объявление появится здесь." }
        return "Разместите своё — это бесплатно и займёт пару минут."
    }

    private var title: String {
        let city = app.city.isEmpty ? "" : " · \(app.city)"
        switch tab {
        case .forYou, .near: return "Для вас"
        case .new: return "Новые" + city
        case .free: return "Даром" + city
        }
    }

    // Мягкий стиль (20.12): сверху знак «торгана» и колокольчик (у гостя — вход), ниже — вдавленный поиск во всю ширину.
    private var header: some View {
        HStack(spacing: 10) {
            BrandWordmark(size: 28)
            Spacer(minLength: 8)
            if app.me != nil {
                BellButton(size: 48)
            } else {
                Button { app.menuOpen = true } label: {
                    Image(systemName: "person").font(.system(size: 18, weight: .semibold)).foregroundStyle(T.accent)
                        .frame(width: 48, height: 48).background(Circle().fill(T.raisedSm))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Войти и меню")
            }
        }
    }

    private var searchBar: some View {
        SearchCapsule(city: app.city, onField: {
            var q = query
            q.focus = true
            nav.push(.search(q))
        }, onCity: { cityPicker = true }, onGo: { nav.push(.search(query)) })
    }
}

// Лента с подгрузкой: 24 объявления, следующие — при прокрутке до конца.
// keep — первая страница запоминается на диске и при следующем запуске видна сразу (главная).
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
    private let keep: Bool
    /// На экране — лента с прошлого раза, сервер ещё не ответил: не приглушаем, при ошибке оставляем и пробуем снова.
    private(set) var old = false

    init(keep: Bool = false) { self.keep = keep }

    private static func first(_ q: SearchQuery) -> [String: String] { q.params.merging(["limit": "24", "offset": "0"]) { _, b in b } }

    /// Показать первую страницу с прошлого раза, если экран ещё пуст. true — есть что показать.
    @discardableResult
    func restore(_ q: SearchQuery) -> Bool {
        guard keep, items.isEmpty, let page: ListingsPage = Kept.read("/api/listings", Self.first(q)), !page.items.isEmpty else { return !items.isEmpty }
        items = page.items
        total = page.total
        old = true
        return true
    }

    func reload(_ q: SearchQuery) async {
        query = q
        gen += 1
        done = false
        retried = false
        error = nil
        // Приглушить старое — только если новое не пришло за 0,3 с: быстрый ответ без мелькания (видео владельца 17.12).
        let g = gen
        restore(q)
        if items.isEmpty { loading = true } else if !old {
            Task { try? await Task.sleep(for: .milliseconds(300)); if g == gen && loading { refreshing = true } }
        }
        await load(reset: true, gen: gen)
        if g == gen { refreshing = false }
    }

    func retry() { Task { await reload(query) } }

    /// Тихо подтянуть первую страницу, если лента старше 15 секунд: новое — сверху, изменённое — на месте,
    /// пролистанное дальше остаётся. Без приглушения и скелетона.
    func freshen() {
        guard !items.isEmpty, !loading, Date().timeIntervalSince(loadedAt) > 15 else { return }
        let g = gen
        let params = Self.first(query)
        Task {
            guard let page: ListingsPage = try? await API.shared.get("/api/listings", query: params, keep: keep), g == gen else { return }
            loadedAt = Date()
            old = false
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
        guard !loading, !done, !old, error == nil else { return }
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
            let page: ListingsPage = try await API.shared.get("/api/listings", query: params, keep: keep && reset)
            guard g == gen else { return }
            old = false
            items = reset ? page.items : items + page.items.filter { n in !items.contains { $0.id == n.id } }
            total = page.total
            done = page.items.count < 24
            if reset { loadedAt = Date() }
        } catch is CancellationError {
            return
        } catch {
            guard g == gen else { return }
            if old {
                Task { [weak self] in try? await Task.sleep(for: .seconds(5)); await self?.again(g) }
                return
            }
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

    private func again(_ g: Int) async { if g == gen, old { await load(reset: true, gen: g) } }
}

struct FeedView: View {
    @ObservedObject var feed: Feed
    var emptyIcon = "square.grid.2x2"
    var emptyTitle = "Здесь появятся первые объявления"
    var emptyText = "Разместите своё — это бесплатно и займёт пару минут."
    var seller = true
    var emptyButton: String? = nil
    var onEmpty: (() -> Void)? = nil

    var body: some View {
        if feed.items.isEmpty {
            if feed.loading { SkeletonGrid() }
            else if let e = feed.error { LoadFailed(error: e) { feed.retry() } }
            else { EmptyState(icon: emptyIcon, title: emptyTitle, text: emptyText, button: emptyButton, action: onEmpty) }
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

    // 21.12, мягкий стиль: своя шапка с мягкой кнопкой, вдавленный поиск, список в приподнятой панели.
    var body: some View {
        VStack(spacing: 0) {
            SoftSheetHeader(title: title, left: ("Закрыть", { dismiss() }))
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .semibold)).foregroundStyle(T.muted)
                TextField(title, text: $q).font(.on(16)).autocorrectionDisabled().submitLabel(.search)
                if !q.isEmpty {
                    Button { q = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(T.faint) }
                        .buttonStyle(QuietStyle()).accessibilityLabel("Очистить")
                }
            }
            .modifier(InputBox())
            .padding(.horizontal, 16).padding(.bottom, 12)
            ScrollView {
                LazyVStack(spacing: 0) {
                    let rows = allRows
                    ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                        if i > 0 { SoftDivider() }
                        row(r.0, value: r.1)
                    }
                    if rows.isEmpty {
                        Text("Ничего не нашлось").font(.on(15)).foregroundStyle(T.muted).padding(.vertical, 18)
                    }
                }
                .padding(.horizontal, 16).panel(radius: 22, padding: 0)
                .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(T.bg.ignoresSafeArea())
        .presentationBackground(T.bg)
        .presentationDragIndicator(.visible)
    }

    /// «Вся Россия» (без выбора) — первой, пока не ищут; дальше города.
    private var allRows: [(String, String)] {
        var r: [(String, String)] = []
        if q.isEmpty, let any { r.append((any, "")) }
        r += filtered.map { ($0, $0) }
        return r
    }

    private var filtered: [String] {
        let k = { (x: String) in x.lowercased().replacingOccurrences(of: "-", with: "").replacingOccurrences(of: " ", with: "") }
        let t = k(q.trimmingCharacters(in: .whitespaces))
        guard !t.isEmpty else { return options }
        // Сначала те, что начинаются с набранного: городов больше тысячи.
        return options.filter { k($0).hasPrefix(t) } + options.filter { !k($0).hasPrefix(t) && k($0).contains(t) }
    }

    private func row(_ title: String, value: String) -> some View {
        Button {
            self.value = value
            Haptic.select()
            dismiss()
        } label: {
            HStack {
                Text(title).font(.on(16.5, self.value == value ? .semibold : .regular)).foregroundStyle(T.text)
                Spacer()
                if self.value == value { Image(systemName: "checkmark").foregroundStyle(T.accent).font(.system(size: 15, weight: .bold)) }
            }
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

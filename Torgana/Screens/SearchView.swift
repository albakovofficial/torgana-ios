import SwiftUI

// Запрос поиска — те же параметры, что у адреса /search на сайте (q, category, sub, city, min, max, sort, a_<поле>…).
struct SearchQuery: Hashable {
    var q = ""
    var category = ""
    var sub = ""
    var city = ""
    var min = ""
    var max = ""
    var sort = ""            // "" — рекомендуемые, new — сначала новые, cheap, expensive (SortSheet.swift)
    var delivery = false
    var bargain = false
    var exchange = false
    var trusted = false
    /// Объявления одного продавца (страница продавца и витрина магазина).
    var user = ""
    var attrs: [String: String] = [:]
    /// Открыть поиск сразу с клавиатурой.
    var focus = false
    /// 23.12 (вариант А): страница раздела — плитка с главной; сверху шапка, «Быстрый подбор», подборки (SectionTop.swift).
    var section = false

    init() {}

    init(params p: [String: String]) {
        q = p["q"] ?? ""
        category = p["category"] ?? ""
        sub = p["sub"] ?? ""
        city = p["city"] ?? ""
        min = p["min"] ?? ""
        max = p["max"] ?? ""
        sort = p["sort"] ?? ""
        delivery = p["delivery"] == "1"
        bargain = p["bargain"] == "1"
        exchange = p["exchange"] == "1"
        trusted = p["trusted"] == "1"
        user = p["user"] ?? ""
        for (k, v) in p where k.hasPrefix("a_") { attrs[k] = v }
    }

    var params: [String: String] {
        var p: [String: String] = [:]
        if !q.isEmpty { p["q"] = q }
        if !category.isEmpty { p["category"] = category }
        if !sub.isEmpty { p["sub"] = sub }
        if !city.isEmpty { p["city"] = city }
        if !min.isEmpty { p["min"] = min }
        if !max.isEmpty { p["max"] = max }
        if !sort.isEmpty { p["sort"] = sort }
        if delivery { p["delivery"] = "1" }
        if bargain { p["bargain"] = "1" }
        if exchange { p["exchange"] = "1" }
        if trusted { p["trusted"] = "1" }
        if !user.isEmpty { p["user"] = user }
        for (k, v) in attrs where !v.isEmpty { p[k] = v }
        return p
    }

    /// Сколько фильтров включено (для значка на кнопке «Фильтры»).
    var filterCount: Int {
        [!sub.isEmpty, !min.isEmpty || !max.isEmpty, delivery, bargain, exchange, trusted].filter { $0 }.count + attrs.values.filter { !$0.isEmpty }.count
    }

    // focus не влияет на выдачу
    static func == (a: SearchQuery, b: SearchQuery) -> Bool { a.params == b.params }
    func hash(into h: inout Hasher) { h.combine(params) }
}

struct SearchView: View {
    @State var query: SearchQuery
    @EnvironmentObject private var app: AppState
    @StateObject private var feed = Feed()
    @State private var text = ""
    @State private var filters = false
    @State private var cityPicker = false
    @State private var sortOpen = false
    @FocusState private var focused: Bool

    init(query: SearchQuery) {
        _query = State(initialValue: query)
        _text = State(initialValue: query.q)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    BackButton()
                    SearchCapsule(text: $text, focus: $focused, city: query.city, onCity: { cityPicker = true }, onGo: { query.q = text.trimmingCharacters(in: .whitespaces) })
                }
                .padding(.top, 4)
                if query.section, let c = app.config?.category(query.category) {
                    SectionTop(category: c, city: query.city, total: feed.total).padding(.top, 14)
                } else {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(title).font(.on(24, .bold)).foregroundStyle(T.text).lineLimit(2)
                    if let total = feed.total {
                        Text("\(Fmt.number(total)) \(Fmt.plural(total, "объявление", "объявления", "объявлений"))").font(.on(14)).foregroundStyle(T.muted)
                            .contentTransition(.numericText()).animation(.snappy, value: total)
                    }
                }
                .padding(.top, 16)
                }
                HStack(spacing: 6) {
                    SoftPill(action: { filters = true }) {
                        HStack(spacing: 6) {
                            Image(systemName: "slider.horizontal.3").font(.system(size: 14, weight: .semibold))
                            Text("Фильтры")
                            if query.filterCount > 0 {
                                Text("\(query.filterCount)").font(.on(11, .bold)).foregroundStyle(.white)
                                    .frame(minWidth: 18, minHeight: 18).background(Capsule().fill(T.accentFill))
                            }
                        }
                    }
                    Button { sortOpen = true } label: {
                        HStack(spacing: 4) {
                            Text(SortOption.of(query.sort).title)
                            Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
                        }
                        .font(.on(14, .semibold)).foregroundStyle(T.text)
                        .frame(maxWidth: .infinity).frame(height: 40)
                        .background(Capsule().fill(T.sunken))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Сортировка: \(SortOption.of(query.sort).title)")
                }
                .padding(.top, 12)
                // 21.12 «Полка раскрывается»: подразделы плашками вместо строки, которую надо листать вбок
                if !query.section, let c = app.config?.category(query.category), let subs = app.config?.subs(c.id), !subs.isEmpty {
                    SubShelf(category: c, subs: subs, selected: subBinding, first: 5).padding(.top, 16)
                }
                FeedView(feed: feed, emptyIcon: "magnifyingglass", emptyTitle: "Ничего не нашлось", emptyText: "Попробуйте другие слова, уберите фильтры или выберите всю Россию.")
                    .padding(.top, 20)
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .scrollDismissesKeyboard(.immediately)
        .sitePage()
        .refreshable { await feed.reload(query) }
        .task(id: query) { await feed.reload(query) }
        .onAppear {
            if query.focus { focused = true; query.focus = false }
            // снимки CI: «-sheet filters|city» — экран поиска с открытой шторкой
            if let k = UserDefaults.standard.string(forKey: "sheet"), ["filters", "city"].contains(k) {
                Task { try? await Task.sleep(for: .milliseconds(700)); if k == "filters" { filters = true } else { cityPicker = true } }
            }
        }
        .sheet(isPresented: $filters) { FiltersSheet(query: $query) }
        .sheet(isPresented: $cityPicker) { OptionPicker(title: "Город", options: app.config?.cities ?? [], value: $query.city, any: "Вся Россия") }
        .sheet(isPresented: $sortOpen) { SortSheet(sort: $query.sort) }
    }

    /// Как на сайте: «запрос» в кавычках-ёлочках, иначе раздел.
    /// Другой подраздел — характеристики прежнего сбрасываем (у подразделов свои поля).
    private var subBinding: Binding<String> {
        Binding(get: { query.sub }, set: { v in if v != query.sub { query.sub = v; query.attrs = [:] } })
    }

    private var title: String {
        if !query.q.isEmpty { return "«\(query.q)»" }
        if !query.sub.isEmpty, let s = app.config?.subs(query.category).first(where: { $0.id == query.sub }) { return s.name }
        return app.config?.category(query.category)?.name ?? "Все объявления"
    }
}

// Фильтры: раздел, подраздел, цена, характеристики подраздела, доставка/торг/обмен.
struct FiltersSheet: View {
    @Binding var query: SearchQuery
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var draft: SearchQuery

    init(query: Binding<SearchQuery>) {
        _query = query
        _draft = State(initialValue: query.wrappedValue)
    }

    // 21.12, мягкий стиль (владелец: «сделай фильтры нашим дизайном»): шапка с мягкими кнопками, панели из тёплого
    // материала, вдавленные поля цены и мягкие переключатели вместо системной формы.
    var body: some View {
        let cats = app.config?.categories ?? []
        let subs = app.config?.subs(draft.category) ?? []
        VStack(spacing: 0) {
            SoftSheetHeader(title: "Фильтры", left: ("Сбросить", reset), right: ("Показать", { query = draft; dismiss() }))
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SoftSectionTitle(text: "Раздел")
                    VStack(spacing: 0) {
                        SoftMenuRow(label: "Раздел", value: cats.first { $0.id == draft.category }?.name ?? "Все разделы") {
                            Picker("Раздел", selection: $draft.category) {
                                Text("Все разделы").tag("")
                                ForEach(cats) { Text($0.name).tag($0.id) }
                            }
                        }
                        if !subs.isEmpty {
                            SoftDivider()
                            SoftMenuRow(label: "Подраздел", value: subs.first { $0.id == draft.sub }?.name ?? "Все") {
                                Picker("Подраздел", selection: $draft.sub) {
                                    Text("Все").tag("")
                                    ForEach(subs) { Text($0.name).tag($0.id) }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16).panel(radius: 22, padding: 0)
                    .onChange(of: draft.category) { _, _ in draft.sub = ""; draft.attrs = [:] }
                    .onChange(of: draft.sub) { _, _ in draft.attrs = [:] }

                    SoftSectionTitle(text: "Цена, ₽")
                    HStack(spacing: 10) {
                        TextField("от", text: $draft.min).keyboardType(.numberPad).modifier(InputBox())
                        TextField("до", text: $draft.max).keyboardType(.numberPad).modifier(InputBox())
                    }

                    if let sub = subs.first(where: { $0.id == draft.sub }), let fields = sub.fields,
                       case let shown = fields.filter({ ($0.type == "select" || $0.type == "number") && $0.nofilter != true }), !shown.isEmpty {
                        SoftSectionTitle(text: "Характеристики")
                        VStack(spacing: 0) {
                            ForEach(Array(shown.enumerated()), id: \.element.key) { i, f in
                                if i > 0 { SoftDivider() }
                                if f.type == "select" {
                                    SoftMenuRow(label: f.label, value: draft.attrs["a_\(f.key)"].flatMap { $0.isEmpty ? nil : $0 } ?? "Любой") {
                                        Picker(f.label, selection: attr("a_\(f.key)")) {
                                            Text("Любой").tag("")
                                            ForEach(f.options ?? [], id: \.self) { Text($0).tag($0) }
                                        }
                                    }
                                } else {
                                    HStack(spacing: 8) {
                                        Text(f.label + (f.unit.map { ", \($0)" } ?? "")).font(.on(16)).foregroundStyle(T.text)
                                        Spacer(minLength: 8)
                                        TextField("от", text: attr("a_\(f.key)_min")).keyboardType(.decimalPad).frame(width: 64).modifier(InputBox())
                                        TextField("до", text: attr("a_\(f.key)_max")).keyboardType(.decimalPad).frame(width: 64).modifier(InputBox())
                                    }
                                    .padding(.vertical, 8)
                                }
                            }
                        }
                        .padding(.horizontal, 16).panel(radius: 22, padding: 0)
                    }

                    SoftSectionTitle(text: "Дополнительно")
                    VStack(spacing: 0) {
                        toggle("С доставкой", $draft.delivery)
                        SoftDivider()
                        toggle("Торг уместен", $draft.bargain)
                        SoftDivider()
                        toggle("Возможен обмен", $draft.exchange)
                        SoftDivider()
                        toggle("Рейтинг от 4,5", $draft.trusted)   // 21.12: по отзывам
                    }
                    .padding(.horizontal, 16).panel(radius: 22, padding: 0)
                }
                .padding(.horizontal, 16).padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(T.bg.ignoresSafeArea())
        .presentationBackground(T.bg)
        .presentationDragIndicator(.visible)
    }

    private func toggle(_ title: String, _ on: Binding<Bool>) -> some View {
        Toggle(isOn: on) { Text(title).font(.on(16)).foregroundStyle(T.text) }
            .toggleStyle(SoftToggle())
            .padding(.vertical, 11)
    }

    private func attr(_ key: String) -> Binding<String> {
        Binding(get: { draft.attrs[key] ?? "" }, set: { draft.attrs[key] = $0 })
    }

    private func reset() {
        let keep = draft
        draft = SearchQuery()
        draft.q = keep.q
        draft.city = keep.city
        draft.category = keep.category
        draft.sort = keep.sort
    }
}

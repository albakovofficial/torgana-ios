import SwiftUI

// Страница раздела (23.12, вариант А — выбор владельца; на сайте — section-page.js): плитка на главной открывает раздел.
// Сверху — шапка с объёмной картинкой и числом объявлений, «Быстрый подбор» (поля — из /api/config sectionPicks,
// общие с сайтом; там же все подразделы — полки на странице нет, 23.12), ниже — «Все объявления» (SearchView).
// Подборок нет (23.12, владелец): повторяли сортировку и фильтры и отодвигали объявления вниз.
// 24.12 (владелец): по умолчанию «Все подразделы»; подбор сразу правит ленту ниже (query) — выбрали «Автомобили»,
// ниже только автомобили, и появляются их поля (марка, год…). Поля — с сервера, для каждого подраздела свои.
struct SectionTop: View {
    let category: Category
    @Binding var query: SearchQuery
    let total: Int?
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @State private var st: [String: String] = [:]
    @State private var found: Int?
    @State private var seq = 0
    /// Число в шапке — по всему разделу, а не по выбранному в подборе.
    @State private var sectionTotal: Int?

    private var cfg: SectionPicks { app.config?.sectionPicks?[category.id] ?? .fallback }
    private var subs: [Subcategory] { app.config?.subs(category.id) ?? [] }
    private var sub: String { st["sub"] ?? "" }
    private var city: String { query.city }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            hero
            pick.padding(.top, 14)
            Text(subs.first { $0.id == sub }?.name ?? "Все объявления").font(.on(20, .heavy)).foregroundStyle(T.text).padding(.top, 22)
                .contentTransition(.opacity).animation(.smooth, value: sub)
        }
        .onAppear { pull(); keepTotal(total) }
        .onChange(of: total) { _, t in keepTotal(t) }
        // поменяли в «Фильтрах» — подбор показывает то же
        .onChange(of: query) { _, _ in pull() }
        .task(id: st) { await count() }
    }

    // MARK: - Шапка

    private var hero: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(category.name).font(.on(26, .heavy)).foregroundStyle(T.text).kerning(-0.4).lineLimit(1).minimumScaleFactor(0.8)
                Text("\(sectionTotal.map { "\(Fmt.number($0)) \(Fmt.plural($0, "объявление", "объявления", "объявлений"))" } ?? " ") · \(city.isEmpty ? "Вся Россия" : city)")
                    .font(.on(13.5, .semibold)).foregroundStyle(T.muted)
                    .contentTransition(.numericText()).animation(.snappy, value: sectionTotal)
            }
            Spacer(minLength: 8)
            if UIImage(named: "Cat-\(category.id)") != nil {
                Image("Cat-\(category.id)").resizable().scaledToFit().frame(width: 92, height: 74)
            }
        }
        .padding(.leading, 20).padding(.trailing, 14).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(T.raisedSm))
    }

    // MARK: - Быстрый подбор

    private var pick: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Быстрый подбор").font(.on(17, .heavy)).foregroundStyle(T.text).padding(.leading, 4)
            // нажали горящую вкладку — снова все подразделы
            if let tabs = cfg.tabs { Seg(items: tabs.compactMap { t in t.count == 2 ? (t[1], t[0]) : nil }, value: Binding(get: { sub }, set: { setSub($0 == sub ? "" : $0) })) }
            let fields = cfg.fields.filter { $0.when == nil || $0.when == sub }
            // «Что ищете» — во всю ширину, дальше по два в ряд; последнее без пары — тоже во всю ширину.
            if let f = fields.first { field(f) }
            let rest = Array(fields.dropFirst())
            ForEach(Array(stride(from: 0, to: rest.count, by: 2)), id: \.self) { i in
                HStack(alignment: .top, spacing: 8) {
                    field(rest[i]).frame(maxWidth: .infinity)
                    if i + 1 < rest.count { field(rest[i + 1]).frame(maxWidth: .infinity) }
                }
                .id(rest[i].key ?? rest[i].type)
            }
            Button { open(params) } label: {
                Text(buttonTitle).font(.on(16, .heavy)).foregroundStyle(T.onInk)
                    .frame(maxWidth: .infinity).frame(height: 52)
                    .background(Capsule().fill(T.ink))
                    .contentTransition(.numericText())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(T.raisedSm))
        .animation(.smooth(duration: 0.3), value: sub)
    }

    private var buttonTitle: String {
        guard let n = found else { return "Показать объявления" }
        return n > 0 ? "Показать \(Fmt.number(n)) \(Fmt.plural(n, "объявление", "объявления", "объявлений"))" : "Пока ничего нет — показать раздел"
    }

    @ViewBuilder private func field(_ f: SectionPicks.Field) -> some View {
        let label = f.label ?? ""
        switch f.type {
        case "sub":
            menu(label, value: subs.first { $0.id == sub }?.name, any: "Все подразделы", options: subs.map { ($0.id, $0.name) }) { setSub($0) }
        case "attr":
            if let k = f.key, let opts = subs.first(where: { $0.id == sub })?.fields?.first(where: { $0.key == k })?.options {
                menu(label, value: st[k].flatMap { $0.isEmpty ? nil : $0 }, any: "Любой", options: opts.map { ($0, $0) }) { st[k] = $0 }
            }
        default:
            let key = f.type == "attrMin" ? (f.key ?? "") : f.type
            number(label, key: key, placeholder: f.type == "attrMin" ? "любой" : "₽")
        }
    }

    private func menu(_ label: String, value: String?, any: String, options: [(String, String)], set: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.on(12, .bold)).foregroundStyle(T.faint).padding(.leading, 4)
            Menu {
                Button(any) { set("") }
                ForEach(options, id: \.0) { o in Button(o.1) { set(o.0) } }
            } label: {
                HStack(spacing: 6) {
                    Text(value ?? any).font(.on(15.5, value == nil ? .medium : .semibold)).foregroundStyle(value == nil ? T.muted : T.text).lineLimit(1)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold)).foregroundStyle(T.faint)
                }
                .padding(.horizontal, 14).frame(height: 50)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.raisedSm))
            }
            .accessibilityLabel("\(label): \(value ?? any)")
        }
    }

    private func number(_ label: String, key: String, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.on(12, .bold)).foregroundStyle(T.faint).padding(.leading, 4)
            TextField(placeholder, text: Binding(get: { st[key] ?? "" }, set: { st[key] = String($0.filter(\.isNumber).prefix(10)) }))
                .keyboardType(.numberPad).font(.on(15.5, .semibold)).foregroundStyle(T.text)
                .padding(.horizontal, 14).frame(height: 50)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.sunken))
                .accessibilityLabel(label)
        }
    }

    private func keepTotal(_ t: Int?) {
        if let t, query.sub.isEmpty, query.min.isEmpty, query.max.isEmpty, query.attrs.isEmpty { sectionTotal = t }
    }

    private func setSub(_ id: String) {
        guard id != sub else { return }
        for f in cfg.fields where f.type == "attr" || f.type == "attrMin" { if let k = f.key { st[k] = nil } }
        st["sub"] = id
    }

    /// Состояние подбора → параметры поиска (как у фильтров: sub, min, max, a_<ключ>, a_<ключ>_min).
    private var params: [String: String] {
        var p = ["category": category.id]
        if !city.isEmpty { p["city"] = city }
        if !sub.isEmpty { p["sub"] = sub }
        for f in cfg.fields where f.when == nil || f.when == sub {
            switch f.type {
            case "attr": if let k = f.key, let v = st[k], !v.isEmpty { p["a_\(k)"] = v }
            case "attrMin": if let k = f.key, let v = st[k], !v.isEmpty { p["a_\(k)_min"] = v }
            case "max", "min": if let v = st[f.type], !v.isEmpty { p[f.type] = v }
            default: break
            }
        }
        return p
    }

    private struct Count: Decodable { let total: Int? }

    /// Число на кнопке — живое: поменяли поле, через четверть секунды пересчитали.
    private func count() async {
        seq += 1
        let n = seq
        try? await Task.sleep(for: .milliseconds(250))
        guard n == seq, !Task.isCancelled else { return }
        var q = params
        q["limit"] = "1"
        apply()
        if let r: Count = try? await API.shared.get("/api/listings", query: q), n == seq {
            withAnimation(.snappy) { found = r.total }
        }
    }

    /// Ключ поля подбора в адресе поиска (a_brand, a_year_min, max…).
    private func paramKey(_ f: SectionPicks.Field) -> String? {
        switch f.type {
        case "attr": return f.key.map { "a_\($0)" }
        case "attrMin": return f.key.map { "a_\($0)_min" }
        case "max", "min": return f.type
        default: return nil
        }
    }

    /// Подбор → лента ниже: те же подраздел, цена и характеристики, что и на кнопке. Чего в подборе нет
    /// (пробег, доставка из «Фильтров»), остаётся; сменили подраздел — его характеристики сбрасываются.
    private func apply() {
        let p = params
        var nq = query
        let managed = Set(cfg.fields.compactMap(paramKey))
        nq.attrs = nq.sub == sub ? nq.attrs.filter { !managed.contains($0.key) } : [:]
        nq.sub = sub
        for (k, v) in p where k.hasPrefix("a_") { nq.attrs[k] = v }
        for f in cfg.fields where f.type == "max" || f.type == "min" {
            if f.type == "max" { nq.max = p["max"] ?? "" } else { nq.min = p["min"] ?? "" }
        }
        if nq != query { query = nq }
    }

    /// Лента → подбор: то, что выбрано в поиске (в том числе в «Фильтрах»).
    private func pull() {
        var n: [String: String] = ["sub": query.sub]
        for f in cfg.fields where f.when == nil || f.when == query.sub {
            switch f.type {
            case "attr": if let k = f.key, let v = query.attrs["a_\(k)"] { n[k] = v }
            case "attrMin": if let k = f.key, let v = query.attrs["a_\(k)_min"] { n[k] = v }
            case "max": if !query.max.isEmpty { n["max"] = query.max }
            case "min": if !query.min.isEmpty { n["min"] = query.min }
            default: break
            }
        }
        let cur = st.filter { !$0.value.isEmpty }
        if cur != n.filter({ !$0.value.isEmpty }) { st = n }
    }

    private func open(_ p: [String: String]) {
        Haptic.tap()
        var base = ["category": category.id]
        if !city.isEmpty { base["city"] = city }
        nav.push(.search(SearchQuery(params: base.merging(p) { _, new in new })))
    }
}

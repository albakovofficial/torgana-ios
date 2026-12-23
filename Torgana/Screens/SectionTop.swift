import SwiftUI

// Страница раздела (23.12, вариант А — выбор владельца; на сайте — section-page.js): плитка на главной открывает раздел.
// Сверху — шапка с объёмной картинкой и числом объявлений, «Быстрый подбор» (поля — из /api/config sectionPicks,
// общие с сайтом), подразделы полкой, подборки, ниже — «Все объявления» (обычная лента поиска, SearchView).
struct SectionTop: View {
    let category: Category
    let city: String
    let total: Int?
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @State private var st: [String: String] = [:]
    @State private var found: Int?
    @State private var seq = 0

    private var cfg: SectionPicks { app.config?.sectionPicks?[category.id] ?? .fallback }
    private var subs: [Subcategory] { app.config?.subs(category.id) ?? [] }
    private var sub: String { st["sub"] ?? "" }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            hero
            pick.padding(.top, 14)
            if !subs.isEmpty {
                SubShelf(category: category, subs: subs, selected: Binding(get: { "" }, set: { open(["sub": $0]) }), first: 5).padding(.top, 16)
            }
            picks
            Text("Все объявления").font(.on(20, .heavy)).foregroundStyle(T.text).padding(.top, 22)
        }
        .onAppear {
            guard st.isEmpty else { return }
            st["sub"] = cfg.tabs?.first?[safe: 1] ?? cfg.fields.first { $0.type == "sub" }?.def ?? ""
        }
        .task(id: st) { await count() }
    }

    // MARK: - Шапка

    private var hero: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(category.name).font(.on(26, .heavy)).foregroundStyle(T.text).kerning(-0.4).lineLimit(1).minimumScaleFactor(0.8)
                Text("\(total.map { "\(Fmt.number($0)) \(Fmt.plural($0, "объявление", "объявления", "объявлений"))" } ?? " ") · \(city.isEmpty ? "Вся Россия" : city)")
                    .font(.on(13.5, .semibold)).foregroundStyle(T.muted)
                    .contentTransition(.numericText()).animation(.snappy, value: total)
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
            if let tabs = cfg.tabs { Seg(items: tabs.compactMap { t in t.count == 2 ? (t[1], t[0]) : nil }, value: Binding(get: { sub }, set: { setSub($0) })) }
            let fields = cfg.fields.filter { $0.when == nil || $0.when == sub }
            // Поля по два в ряд; нечётное число — первое во всю ширину.
            let odd = fields.count % 2 == 1
            if odd, let f = fields.first { field(f) }
            let rest = odd ? Array(fields.dropFirst()) : fields
            ForEach(Array(stride(from: 0, to: rest.count, by: 2)), id: \.self) { i in
                HStack(alignment: .top, spacing: 8) {
                    field(rest[i]).frame(maxWidth: .infinity)
                    if i + 1 < rest.count { field(rest[i + 1]).frame(maxWidth: .infinity) }
                }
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
        if let r: Count = try? await API.shared.get("/api/listings", query: q), n == seq {
            withAnimation(.snappy) { found = r.total }
        }
    }

    private func open(_ p: [String: String]) {
        Haptic.tap()
        var base = ["category": category.id]
        if !city.isEmpty { base["city"] = city }
        nav.push(.search(SearchQuery(params: base.merging(p) { _, new in new })))
    }

    // MARK: - Подборки

    private var picks: some View {
        let items: [(String, String, String, [String: String])] = cfg.picks.compactMap { k in
            switch k {
            case "near": return app.city.isEmpty ? nil : ("mappin.and.ellipse", "Рядом", "в городе \(app.city)", ["city": app.city])
            case "new": return ("clock", "Новые", "сначала свежие", ["sort": "new"])
            case "delivery": return ("shippingbox", "С доставкой", "по всей России", ["delivery": "1"])
            case "trusted": return ("star", "Рейтинг 4,5+", "надёжные продавцы", ["trusted": "1"])
            case "bargain": return ("tag", "Торг уместен", "можно договориться", ["bargain": "1"])
            default: return nil
            }
        }
        return Group {
            if !items.isEmpty {
                Text("Подборки").font(.on(20, .heavy)).foregroundStyle(T.text).padding(.top, 22)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(items, id: \.1) { it in
                            Button { open(it.3) } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Image(systemName: it.0).font(.system(size: 17, weight: .semibold)).foregroundStyle(T.accent)
                                        .frame(width: 38, height: 38).background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(T.surface))
                                        .padding(.bottom, 8)
                                    Text(it.1).font(.on(14.5, .heavy)).foregroundStyle(T.text)
                                    Text(it.2).font(.on(12.5, .semibold)).foregroundStyle(T.muted).lineLimit(2)
                                }
                                .frame(width: 112, alignment: .leading).padding(14)
                                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raisedSm))
                            }
                            .buttonStyle(AuthPressStyle())
                        }
                    }
                    .padding(.vertical, 6).padding(.horizontal, 20)
                }
                .padding(.horizontal, -20).padding(.top, 4)
            }
        }
    }
}

private extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

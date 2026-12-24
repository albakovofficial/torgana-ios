import SwiftUI

// Страница раздела (24.12, вариант А — выбор владельца; на сайте — section-page.js). Сверху — название, число и город,
// под ними все подразделы плитками (название, сколько объявлений, картинка), под плитками одна строка кнопок: «Фильтры»,
// цена, главные характеристики выбранного подраздела, доставка, сортировка. Ниже сразу лента (SearchView).
// Всё правит query — нажали, лента перечиталась.
struct SectionTop: View {
    let category: Category
    @Binding var query: SearchQuery
    let total: Int?
    let onFilters: () -> Void
    let onSort: () -> Void
    let onCity: () -> Void
    @EnvironmentObject private var app: AppState
    @State private var tiles: Tiles?
    @State private var pick: Pick?

    private struct Tiles: Decodable { let total: Int; let subs: [Sub]; struct Sub: Decodable { let id: String; let n: Int } }
    private enum Pick: Identifiable {
        case price, field(FieldDef)
        var id: String { switch self { case .price: "price"; case .field(let f): f.key } }
    }
    private static let noDelivery: Set<String> = ["realty", "jobs", "services"]

    private var subs: [Subcategory] { app.config?.subs(category.id) ?? [] }
    private var sub: Subcategory? { subs.first { $0.id == query.sub } }
    private var priceName: String { category.id == "jobs" ? "Зарплата" : "Цена" }
    /// Характеристики в строку кнопок — не больше четырёх, остальные в «Фильтрах» (как на сайте, chipFields).
    private var fields: [FieldDef] {
        Array((sub?.fields ?? []).filter { $0.nofilter != true && $0.key != "color" && ($0.type == "select" || $0.type == "number") }.prefix(4))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            head
            tileRow.padding(.top, 14)
            chips.padding(.top, 12)
        }
        .task(id: tileParams) {
            if let d: Tiles = try? await API.shared.get("/api/sections/tiles", query: tileParams) { tiles = d }
        }
        .sheet(item: $pick) { p in
            switch p {
            case .price: RangeSheet(title: priceName, unit: "₽", whole: true, lo: query.min, hi: query.max) { query.min = $0; query.max = $1 }
            case .field(let f) where f.type == "number":
                RangeSheet(title: f.short, unit: f.unit, lo: attr(f, "_min"), hi: attr(f, "_max")) { lo, hi in
                    query.attrs["a_\(f.key)_min"] = lo
                    query.attrs["a_\(f.key)_max"] = hi
                }
            case .field(let f):
                OptionPicker(title: f.short, options: f.options ?? [], value: Binding(get: { attr(f) }, set: { query.attrs["a_\(f.key)"] = $0 }), any: "Не важно")
            }
        }
    }

    // MARK: - Название, число, город

    private var head: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(!query.q.isEmpty ? "«\(query.q)»" : sub?.name ?? category.name)
                .font(.on(26, .heavy)).foregroundStyle(T.text).kerning(-0.4).lineLimit(2).minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 10) {
                Text(total.map { "\(Fmt.number($0)) \(Fmt.plural($0, "объявление", "объявления", "объявлений"))" } ?? " ")
                    .foregroundStyle(T.muted).contentTransition(.numericText()).animation(.snappy, value: total)
                Button(action: onCity) {
                    HStack(spacing: 5) {
                        Image(systemName: "mappin.and.ellipse").font(.system(size: 13, weight: .medium))
                        Text(query.city.isEmpty ? "Вся Россия" : query.city).font(.on(14, .semibold)).lineLimit(1)
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .heavy))
                    }
                    .foregroundStyle(T.accent).frame(minHeight: 32).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Город: \(query.city.isEmpty ? "Вся Россия" : query.city)")
            }
            .font(.on(14))
        }
    }

    // MARK: - Плитки подразделов

    /// Числа на плитках — с теми же фильтрами, кроме подраздела и его характеристик.
    private var tileParams: [String: String] {
        query.params.filter { !$0.key.hasPrefix("a_") && $0.key != "sub" && $0.key != "sort" }
    }

    /// Пустые подразделы — в конце, порядок остальных прежний.
    private var ordered: [Subcategory] {
        guard let tiles else { return subs }
        let filled = Set(tiles.subs.filter { $0.n > 0 }.map(\.id))
        return subs.filter { filled.contains($0.id) } + subs.filter { !filled.contains($0.id) }
    }

    private var tileRow: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 8) {
                    tile("", "Все", full: "Все: \(category.name)", n: tiles?.total, pic: SectionPic.category(category.id))
                    ForEach(ordered) { s in
                        tile(s.id, SubName.short[s.id] ?? s.name, full: s.name, n: tiles.map { t in t.subs.first { $0.id == s.id }?.n ?? 0 }, pic: SectionPic.sub(s.id))
                    }
                }
                .padding(.horizontal, 20)
            }
            .frame(height: 112)
            .scrollClipDisabled()
            .padding(.horizontal, -20)
            // выбранная плитка всегда видна: ссылка сразу на подраздел, числа переставили плитки
            .onAppear { if !query.sub.isEmpty { proxy.scrollTo(query.sub, anchor: .center) } }
            .onChange(of: tiles?.total) { _, _ in if !query.sub.isEmpty { proxy.scrollTo(query.sub, anchor: .center) } }
        }
    }

    private func tile(_ id: String, _ name: String, full: String, n: Int?, pic: UIImage?) -> some View {
        Button {
            guard id != query.sub else { return }
            Haptic.select()
            query.sub = id
            query.attrs = [:]   // у подразделов свои характеристики
        } label: {
            SectionTile(name: name, pic: pic, count: .some(n), on: id == query.sub, width: 150, height: 112)
        }
        .buttonStyle(.plain)
        .id(id)
        .accessibilityLabel(full)
        .accessibilityValue(n.map { "\($0) \(Fmt.plural($0, "объявление", "объявления", "объявлений"))" } ?? "")
        .accessibilityAddTraits(id == query.sub ? .isSelected : [])
    }

    // MARK: - Строка кнопок

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FiltersPill(count: query.filterCount, action: onFilters)
                chip(range(query.min, query.max, "₽"), name: priceName) { pick = .price }
                ForEach(fields) { f in chip(value(f), name: f.short) { pick = .field(f) } }
                if !Self.noDelivery.contains(category.id) {
                    chip(query.delivery ? "С доставкой" : nil, name: "С доставкой", icon: "truck.box", arrow: false) { query.delivery.toggle() }
                }
                chip(nil, name: SortOption.of(query.sort).title, spoken: "Сортировка", action: onSort)
            }
            .padding(.horizontal, 20)
        }
        .scrollClipDisabled()
        .padding(.horizontal, -20)
        .animation(.smooth(duration: 0.25), value: query)
    }

    private func chip(_ value: String?, name: String, icon: String? = nil, arrow: Bool = true, spoken: String? = nil, action: @escaping () -> Void) -> some View {
        let on = value != nil
        return Button { Haptic.select(); action() } label: {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.system(size: 14, weight: .medium)) }
                Text(value ?? name).font(.on(14, .semibold)).lineLimit(1)
                if arrow { Image(systemName: "chevron.down").font(.system(size: 10, weight: .heavy)).foregroundStyle(on ? T.accent : T.muted) }
            }
            .foregroundStyle(on ? T.accent : T.text)
            .padding(.horizontal, 13).frame(height: 40)
            .background { if on { Capsule().fill(T.accentSoft).strokeBorder(T.accent, lineWidth: 1.5) } else { Capsule().fill(T.raisedSm) } }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken ?? name)
        .accessibilityValue(spoken != nil ? name : value ?? "")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func attr(_ f: FieldDef, _ end: String = "") -> String { query.attrs["a_\(f.key)\(end)"] ?? "" }

    private func value(_ f: FieldDef) -> String? {
        if f.type == "number" { return range(attr(f, "_min"), attr(f, "_max"), f.unit).map { "\(f.short): \($0)" } }
        let v = attr(f)
        return v.isEmpty ? nil : f.spoken(v)
    }

    /// «от 5 000 ₽», «до 90 ₽», «5–90 м²»; пусто — nil. Числа до 10 000 — без пробела (годы).
    private func range(_ lo: String, _ hi: String, _ unit: String?) -> String? {
        guard !(lo.isEmpty && hi.isEmpty) else { return nil }
        let num = { (s: String) -> String in if let n = Int(s), n >= 10000 { Fmt.number(n) } else { s.replacingOccurrences(of: ".", with: ",") } }
        let t = !lo.isEmpty && !hi.isEmpty ? "\(num(lo))–\(num(hi))" : lo.isEmpty ? "до \(num(hi))" : "от \(num(lo))"
        return unit.map { "\(t) \($0)" } ?? t
    }
}

private extension FieldDef {
    /// «Что продаёте» покупателю не подходит — «Тип».
    var short: String { label.hasPrefix("Что продаёте") || label.hasPrefix("Что делаете") ? "Тип" : label }
    /// Значение на кнопке: «3-комн.», «размер M» (как attrText сайта).
    func spoken(_ v: String) -> String {
        switch key {
        case "rooms": v == "Студия" ? "студия" : "\(v)-комн."
        case "size": "размер \(v)"
        case "shoeSize": "\(v) размер"
        case "guests": "до \(v) гостей"
        case "owners": "владельцев: \(v)"
        default: v
        }
    }
}

/// «Фильтры» с числом включённых — на странице раздела и в поиске.
struct FiltersPill: View {
    let count: Int
    let action: () -> Void
    var body: some View {
        SoftPill(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "slider.horizontal.3").font(.system(size: 14, weight: .semibold))
                Text("Фильтры")
                if count > 0 {
                    Text("\(count)").font(.on(11, .bold)).foregroundStyle(.white)
                        .frame(minWidth: 18, minHeight: 18).background(Capsule().fill(T.accentFill))
                }
            }
        }
    }
}

/// Шторка «от — до»: цена, пробег, площадь…
struct RangeSheet: View {
    let title: String
    let unit: String?
    var whole = false          // цена — без копеек
    @State var lo: String
    @State var hi: String
    let onPick: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss

    init(title: String, unit: String?, whole: Bool = false, lo: String, hi: String, onPick: @escaping (String, String) -> Void) {
        self.title = title
        self.unit = unit
        self.whole = whole
        _lo = State(initialValue: lo)
        _hi = State(initialValue: hi)
        self.onPick = onPick
    }

    var body: some View {
        VStack(spacing: 14) {
            Text(unit.map { "\(title), \($0)" } ?? title).font(.on(18, .bold)).foregroundStyle(T.text).padding(.top, 24)
            HStack(spacing: 10) { field("От", $lo); field("До", $hi) }
            HStack(spacing: 10) {
                if !lo.isEmpty || !hi.isEmpty { Button("Сбросить") { onPick("", ""); dismiss() }.buttonStyle(TButton(kind: .soft, height: 50)) }
                Button("Применить", action: apply).buttonStyle(TButton(kind: .dark, height: 50))
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .background(T.bg.ignoresSafeArea())
        .presentationBackground(T.bg)
        .presentationDetents([.height(230)])
        .presentationDragIndicator(.visible)
    }

    private func field(_ name: String, _ v: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(name).font(.on(13)).foregroundStyle(T.muted).padding(.leading, 4)
            TextField("", text: v).keyboardType(whole ? .numberPad : .decimalPad).modifier(InputBox()).accessibilityLabel("\(title) \(name.lowercased())")
        }
    }

    private func apply() {
        let clean = { (s: String) -> String in
            let t = s.replacingOccurrences(of: ",", with: ".").filter { $0.isNumber || ($0 == "." && !whole) }
            return Double(t) == nil ? "" : t
        }
        var a = clean(lo), b = clean(hi)
        if let x = Double(a), let y = Double(b), x > y { swap(&a, &b) }
        onPick(a, b)
        dismiss()
    }
}

/// Короткие названия подразделов для плиток (те же, что на сайте, — SHORT в section-page.js).
enum SubName {
    static let short: [String: String] = [
        "moto": "Мото", "trucks": "Грузовики", "water": "Водный", "parts": "Запчасти", "flats": "Купить квартиру", "flats_rent": "Снять квартиру",
        "houses": "Дома и дачи", "land": "Участки", "garages": "Гаражи", "commercial": "Коммерческая", "abroad": "За рубежом", "tablets": "Планшеты",
        "computers": "Компьютеры", "audio": "Аудио и видео", "games": "Игры, приставки", "office": "Оргтехника", "gadgets": "Часы и гаджеты", "women": "Женская",
        "men": "Мужская", "kids_wear": "Детская одежда", "kids": "Игрушки", "bags": "Сумки", "jewelry": "Украшения", "furniture": "Мебель", "appliances": "Техника",
        "build": "Стройка", "kitchen": "Кухня", "garden": "Сад и дача", "food": "Продукты", "tickets": "Билеты", "books": "Книги", "music": "Музыка",
        "hunting": "Охота, рыбалка", "envelopes": "Конверты", "badges": "Значки, медали", "models": "Модели", "letters": "Фото, письма", "autographs": "Автографы",
        "plastic_cards": "Карточки", "sport_cards": "Спорткарточки", "labels": "Этикетки", "lighters": "Зажигалки", "other_pets": "Другие", "pet_goods": "Товары",
        "equipment": "Оборудование", "repair": "Ремонт", "beauty_s": "Красота", "moving": "Грузчики", "it": "IT и дизайн", "education": "Обучение",
        "household": "Уборка и быт", "events": "Праздники", "auto_s": "Авто-услуги", "tech_repair": "Ремонт техники", "photo_s": "Фото и видео", "nanny": "Няни, сиделки",
        "pets_s": "Для питомцев", "garden_s": "Сад", "business_s": "Деловые", "security": "Охрана", "food_s": "Кейтеринг", "print": "Полиграфия", "courier": "Курьеры",
        "production": "Производство", "rental": "Прокат", "other_s": "Другие"
    ]
}

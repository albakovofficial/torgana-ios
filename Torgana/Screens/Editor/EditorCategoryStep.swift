import SwiftUI

// MARK: - Шаг 1 «Что продаёте?» (21.12, владелец: «очень удобно и понятно»)
// Пишете своими словами — сверху подсказки раздела («айфон» → Электроника · Телефоны); ниже — плитки разделов,
// под выбранной выдвигается полка подразделов. Выбрали подраздел — сразу следующий шаг.
struct EditorCategoryStep: View {
    @ObservedObject var m: EditorModel
    @EnvironmentObject private var app: AppState
    @State private var q = ""
    @FocusState private var focused: Bool

    var body: some View {
        let found = CatGuess.suggest(q, config: app.config)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .semibold)).foregroundStyle(T.faint)
                TextField("Например: айфон, диван, няня", text: $q).font(.on(17, .semibold)).focused($focused)
                    .autocorrectionDisabled().submitLabel(.search)
                    .onSubmit { if let f = found.first { choose(f.cat, f.sub) } }
                if !q.isEmpty {
                    Button { q = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(T.faint) }.buttonStyle(.plain)
                        .accessibilityLabel("Стереть")
                }
            }
            .padding(.horizontal, 18).frame(height: 54)
            .background(Capsule().fill(T.sunken))
            if !q.trimmingCharacters(in: .whitespaces).isEmpty {
                label(found.isEmpty ? "Ничего похожего — выберите раздел ниже" : "Подходит лучше всего")
                if !found.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(found.enumerated()), id: \.offset) { i, f in suggestion(f.cat, f.sub, best: i == 0, last: i == found.count - 1) }
                    }
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raised))
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
            }
            label(q.isEmpty ? "Или выберите раздел" : "Все разделы")
            EditorCategoryTiles(m: m) { m.go(1) }
        }
    }

    private func label(_ t: String) -> some View {
        Text(t).font(.on(13, .bold)).foregroundStyle(T.muted).padding(.leading, 4).padding(.top, 18).padding(.bottom, 8)
    }

    private func suggestion(_ c: Category, _ s: Subcategory, best: Bool, last: Bool) -> some View {
        Button { choose(c, s) } label: {
            HStack(spacing: 12) {
                CatIcon.badge(c.id, size: 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text(s.name).font(.on(15.5, .bold)).foregroundStyle(best ? T.accent : T.text).lineLimit(2)
                    Text(c.name).font(.on(12.5, .medium)).foregroundStyle(T.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(best ? T.accent : T.faint)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(best ? T.accentSoft : Color.clear)
            .overlay(alignment: .bottom) { if !last { T.line.frame(height: 1).padding(.leading, 68) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func choose(_ c: Category, _ s: Subcategory) {
        Haptic.select()
        focused = false
        m.pick(category: c.id)
        m.pick(sub: s.id)
        m.go(1)
    }
}

/// Плитки разделов «на полке» по три в ряд; под рядом выбранного — полка подразделов (SubShelf).
/// Выбрали подраздел (или раздел без подразделов) — `onDone`.
struct EditorCategoryTiles: View {
    @ObservedObject var m: EditorModel
    @EnvironmentObject private var app: AppState
    let onDone: () -> Void
    private static let short = ["home": "Дом и дача", "collectibles": "Коллекции"]

    var body: some View {
        let cats = app.config?.categories ?? []
        let rows = stride(from: 0, to: cats.count, by: 3).map { Array(cats[$0..<min($0 + 3, cats.count)]) }
        VStack(spacing: 2) {
            ForEach(rows.indices, id: \.self) { r in
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(0..<3, id: \.self) { i in
                        if i < rows[r].count { tile(rows[r][i]) } else { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                    }
                }
                if let c = rows[r].first(where: { $0.id == m.category }), !m.subs.isEmpty {
                    SubShelf(category: c, subs: m.subs, selected: Binding(get: { m.sub }, set: { pickSub($0) }), home: true,
                             column: rows[r].firstIndex(of: c), first: 100, cols: 3, allItem: false, note: "Выберите подраздел")
                        .padding(.top, 14).padding(.bottom, 10)
                        .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
                }
            }
        }
        .animation(.smooth(duration: 0.3), value: m.category)
    }

    private func tile(_ c: Category) -> some View {
        Button {
            m.pick(category: c.id)
            if m.subs.isEmpty { onDone() }
        } label: {
            ShelfTile(id: c.id, name: Self.short[c.id] ?? c.name, on: m.category == c.id, mark: .ink, tile: 84)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityLabel(c.name)
        .accessibilityAddTraits(m.category == c.id ? .isSelected : [])
    }

    /// Подраздел выбран — видно отметку, и через мгновение следующий шаг.
    private func pickSub(_ id: String) {
        m.pick(sub: id)
        Task { @MainActor in try? await Task.sleep(for: .milliseconds(250)); onDone() }
    }
}

/// Подсказка раздела по словам продавца: совпадения со словами названий подразделов и частые слова-синонимы.
/// Без сети и мгновенно; разделы и подразделы — с сервера (/api/config), синонимы — только к тем, что там есть.
enum CatGuess {
    struct Hit { let cat: Category; let sub: Subcategory }

    /// Начало слова → подраздел. Начала короткие, чтобы ловить падежи: «дивана», «диваны».
    private static let words: [String: String] = [
        "айфон": "phones", "iphone": "phones", "телефон": "phones", "смартфон": "phones", "самсунг": "phones", "samsung": "phones", "xiaomi": "phones", "сяоми": "phones", "redmi": "phones",
        "ноутбук": "laptops", "макбук": "laptops", "macbook": "laptops", "ipad": "tablets", "айпад": "tablets", "планшет": "tablets", "читалк": "tablets", "kindle": "tablets",
        "компьютер": "computers", "видеокарт": "computers", "процессор": "computers", "монитор": "computers", "клавиатур": "computers", "мыш": "computers",
        "наушник": "audio", "колонк": "audio", "телевизор": "audio", "airpods": "audio", "проигрыват": "audio",
        "playstation": "games", "плейстейшн": "games", "ps5": "games", "ps4": "games", "xbox": "games", "приставк": "games", "nintendo": "games", "джойстик": "games",
        "фотоаппарат": "photo", "камер": "photo", "объектив": "photo", "принтер": "office", "часы": "gadgets", "apple watch": "gadgets", "чехол": "gadgets", "зарядк": "gadgets",
        "диван": "furniture", "кресл": "furniture", "шкаф": "furniture", "стол": "furniture", "стул": "furniture", "кроват": "furniture", "комод": "furniture", "матрас": "furniture",
        "холодильник": "appliances", "стиральн": "appliances", "пылесос": "appliances", "микроволнов": "appliances", "плит": "appliances", "посудомо": "appliances", "кофемашин": "appliances",
        "посуд": "kitchen", "кастрюл": "kitchen", "сковород": "kitchen", "рассад": "garden", "цвет": "garden", "семен": "garden", "мед": "food",
        "плитк": "build", "ламинат": "build", "дрел": "build", "перфоратор": "build", "инструмент": "build", "краск": "build", "двер": "build", "окн": "build",
        "куртк": "women", "плать": "women", "юбк": "women", "пальто": "women", "костюм": "men", "рубашк": "men", "кроссовк": "shoes", "ботинк": "shoes", "туфл": "shoes", "сапог": "shoes",
        "коляск": "kids", "игрушк": "kids", "автокресл": "kids", "лего": "kids", "lego": "kids", "сумк": "bags", "рюкзак": "bags", "кольц": "jewelry", "серьг": "jewelry", "цепочк": "jewelry", "духи": "beauty", "косметик": "beauty",
        "машин": "cars", "автомобил": "cars", "лада": "cars", "тойот": "cars", "мотоцикл": "moto", "скутер": "moto", "квадроцикл": "moto", "грузовик": "trucks", "трактор": "trucks", "экскаватор": "trucks",
        "лодк": "water", "катер": "water", "шин": "parts", "колес": "parts", "диск": "parts", "запчаст": "parts", "аккумулятор": "parts",
        "квартир": "flats", "однушк": "flats", "двушк": "flats", "студи": "flats", "снять": "flats_rent", "аренд": "flats_rent", "посуточн": "daily", "комнат": "rooms",
        "дом": "houses", "дач": "houses", "коттедж": "houses", "участок": "land", "земл": "land", "гараж": "garages", "офис": "commercial", "помещени": "commercial", "склад": "commercial",
        "ваканси": "vacancies", "требуется": "vacancies", "работ": "vacancies", "резюме": "resumes", "ищу работу": "resumes", "подработк": "parttime",
        "ремонт квартир": "repair", "строител": "repair", "сантехник": "repair", "электрик": "repair", "маникюр": "beauty_s", "массаж": "beauty_s", "парикмахер": "beauty_s",
        "грузчик": "moving", "переезд": "moving", "газел": "moving", "сайт": "it", "дизайн": "it", "репетитор": "education", "курс": "education", "уборк": "household", "клининг": "household",
        "ведущ": "events", "аниматор": "events", "фотограф": "photo_s", "видеосъ": "photo_s", "няня": "nanny", "нян": "nanny", "сиделк": "nanny", "выгул": "pets_s", "передерж": "pets_s", "груминг": "pets_s",
        "ремонт телефон": "tech_repair", "ремонт ноутбук": "tech_repair", "ремонт техник": "tech_repair", "бухгалтер": "business_s", "юрист": "business_s", "охран": "security", "кейтеринг": "food_s", "торт": "food_s",
        "курьер": "courier", "доставк": "courier", "печать": "print", "визитк": "print", "прокат": "rental",
        "велосипед": "bikes", "самокат": "sport", "лыж": "sport", "тренажер": "sport", "палатк": "sport", "билет": "tickets", "книг": "books", "гитар": "music", "пианино": "music", "синтезатор": "music",
        "удочк": "hunting", "спиннинг": "hunting", "монет": "coins", "марк": "stamps", "пластинк": "vinyl", "винил": "vinyl", "картин": "paintings", "антиквар": "antiques",
        "собак": "dogs", "щен": "dogs", "кошк": "cats", "кот": "cats", "котен": "cats", "попуга": "birds", "аквариум": "aquarium", "рыбк": "aquarium", "корм": "pet_goods", "лежанк": "pet_goods",
        "бизнес": "ready", "оборудовани": "equipment"
    ]

    static func suggest(_ text: String, config: AppConfig?, limit: Int = 3) -> [Hit] {
        let q = norm(text)
        guard q.count >= 2, let config else { return [] }
        let tokens = q.split(separator: " ").map(String.init).filter { $0.count >= 2 }
        var score: [String: Int] = [:]   // id подраздела → очки
        for (w, sub) in words {
            let hit = w.contains(" ") ? q.contains(w) : tokens.contains { $0.hasPrefix(w) || (w.hasPrefix($0) && $0.count >= 3) }
            if hit { score[sub, default: 0] += 2 + min(w.count, 10) / 2 }   // длиннее слово — точнее
        }
        var all: [String: Hit] = [:]
        for c in config.categories {
            for s in config.subs(c.id) {
                all[s.id] = Hit(cat: c, sub: s)
                let name = norm(s.name).split { !$0.isLetter && !$0.isNumber }.map(String.init)
                for t in tokens where t.count >= 3 {
                    if name.contains(where: { $0.hasPrefix(t) || (t.hasPrefix($0) && $0.count >= 4) }) { score[s.id, default: 0] += 3 }
                }
                if tokens.contains(where: { norm(c.name).hasPrefix($0) && $0.count >= 3 }) { score[s.id, default: 0] += 1 }
            }
        }
        return score.filter { all[$0.key] != nil && $0.value > 1 }
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(limit).compactMap { all[$0.key] }
    }

    private static func norm(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: "ё", with: "е").trimmingCharacters(in: .whitespaces)
    }
}

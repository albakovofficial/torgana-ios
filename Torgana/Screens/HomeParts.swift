import SwiftUI

// 16.12, главная — вариант Б «Подборки» (значки разделов — цветные плитки из варианта А), как на сайте (home.js):
// вкладки «Для вас / Рядом / Новые / Даром», разделы плитками, баннер «Продайте ненужное», «Рядом с вами» рядом карточек.

enum HomeTab: String, CaseIterable {
    case forYou = "", near, new, free
    var title: String {
        switch self { case .forYou: "Для вас"; case .near: "Рядом"; case .new: "Новые"; case .free: "Даром" }
    }
}

struct HomeTabs: View {
    @Binding var tab: HomeTab
    /// «Рядом» без выбранного города — сначала выбрать город.
    var onNearWithoutCity: (() -> Void)? = nil
    var city: String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(HomeTab.allCases, id: \.self) { t in
                    let on = tab == t
                    Button {
                        Haptic.select()
                        if t == .near && city.isEmpty { onNearWithoutCity?() } else { tab = t }
                    } label: {
                        Text(t.title).font(.on(14.5, .bold)).foregroundStyle(on ? T.bg : T.text)
                            .padding(.horizontal, 16).frame(height: 38)
                            .background(Capsule().fill(on ? T.text : T.card))
                            .shadow(color: Color(hex: 0x1F5AF0).opacity(on ? 0 : 0.07), radius: 9, y: 4)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 4)
        }
        .padding(.horizontal, -20)
    }
}

enum CatTone {
    static func of(_ id: String) -> Tone {
        switch id {
        case "transport", "hobby": .blue
        case "realty": .teal
        case "jobs", "animals": .yellow
        case "services", "collectibles": .purple
        case "electronics", "business": .gray
        case "personal": .red
        case "home": .green
        default: .blue
        }
    }
}

/// 18.12 «На полке»: разделы серыми плитками с объёмной картинкой (`ShelfTile`). 20.12 (владелец): над ними «Все разделы»,
/// справа «Ещё N ⌄» — раскрывает остальные на месте, «Свернуть ⌃» — обратно; видно 8 разделов, плитки «Все» нет.
struct HomeCategories: View {
    @Binding var category: String?
    let categories: [Category]
    @State private var open = false
    private static let first = 8
    private static let short = ["realty": "Жильё", "electronics": "Техника", "personal": "Вещи", "home": "Для дома",
                                "hobby": "Хобби", "collectibles": "Коллекции", "business": "Бизнес"]

    var body: some View {
        let shown = open ? categories : Array(categories.prefix(Self.first))
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Все разделы").font(.on(19, .heavy)).foregroundStyle(T.text)
                Spacer(minLength: 8)
                if categories.count > Self.first { moreButton }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .bottom), count: 4), spacing: 4) {
                ForEach(shown) { c in shelf(c) }
            }
        }
        .onAppear { if let c = category, (categories.firstIndex { $0.id == c } ?? 0) >= Self.first { open = true } }
    }

    private var moreButton: some View {
        Button {
            Haptic.select()
            withAnimation(.smooth(duration: 0.32)) { open.toggle() }
        } label: {
            HStack(spacing: 6) {
                Text(open ? "Свернуть" : "Ещё \(categories.count - Self.first)").font(.on(14, .bold))
                Image(systemName: "chevron.down").font(.system(size: 12, weight: .heavy)).rotationEffect(.degrees(open ? 180 : 0))
            }
            .foregroundStyle(T.text).padding(.leading, 14).padding(.trailing, 12).frame(height: 36)
            .background(Capsule().fill(T.surface))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(open ? "Свернуть разделы" : "Показать все разделы")
    }

    private func shelf(_ c: Category) -> some View {
        let on = category == c.id
        return Button {
            Haptic.select()
            if category != c.id { category = c.id }   // тот же раздел — ленту не перезагружать
        } label: {
            ShelfTile(id: c.id, name: Self.short[c.id] ?? c.name, on: on)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(c.name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// «Продайте ненужное — Разместить».
struct HomeSellBanner: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Продайте ненужное").font(.on(18, .heavy))
                    Text("Бесплатно и за пару минут").font(.on(13.5)).opacity(0.85)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Label("Разместить", systemImage: "plus").font(.on(14.5, .heavy)).foregroundStyle(T.accent)
                    .labelStyle(TightLabel())
                    .padding(.horizontal, 16).frame(height: 42).background(Capsule().fill(.white))
            }
            .foregroundStyle(.white)
            .padding(16)
            .background(
                ZStack(alignment: .topTrailing) {
                    T.grad
                    Circle().fill(.white.opacity(0.1)).frame(width: 170, height: 170).offset(x: 30, y: -50)
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            // Круг-украшение выступает вверх за карточку — без этого нажатие над баннером (у «Свернуть») открывало подачу.
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(CardPress())
    }
}

/// «Рядом с вами»: свежие в выбранном городе, рядом карточек с прокруткой вбок.
struct HomeNearRow: View {
    @ObservedObject var feed: Feed
    let onAll: () -> Void

    var body: some View {
        if feed.items.count >= 3 {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Рядом с вами").font(.on(21, .heavy)).foregroundStyle(T.text)
                    Spacer()
                    Button("Все ›", action: onAll).font(.on(14, .bold)).foregroundStyle(T.accent)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(feed.items.prefix(10)) { item in
                            NavigationLink(value: Route.listing(item.id)) { ListingCardView(item: item, seller: false) }
                                .buttonStyle(CardPress())
                                .frame(width: 168)
                        }
                    }
                    .padding(.horizontal, 20).padding(.bottom, 6)
                }
                .padding(.horizontal, -20)
            }
        }
    }
}

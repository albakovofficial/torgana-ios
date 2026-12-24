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
        // Мягкий стиль: вдавленная дорожка, выбранная вкладка — приподнята.
        HStack(spacing: 4) {
            ForEach(HomeTab.allCases, id: \.self) { t in
                let on = tab == t
                Button {
                    Haptic.select()
                    if t == .near && city.isEmpty { onNearWithoutCity?() } else { tab = t }
                } label: {
                    Text(t.title).font(.on(14, on ? .bold : .semibold)).foregroundStyle(on ? T.text : T.muted)
                        .lineLimit(1).minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity).frame(height: 38)
                        .background(Capsule().fill(T.raisedSm).opacity(on ? 1 : 0))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Capsule().fill(T.sunken))
        .animation(.smooth(duration: 0.25), value: tab)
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

/// 18.12 «На полке»: разделы серыми плитками с объёмной картинкой (`ShelfTile`), над ними «Все разделы»;
/// 24.12 — две строки со свайпом вправо вместо «Ещё N ⌄».
/// 23.12 (вариант А, выбор владельца): нажали раздел — открывается страница раздела (SectionTop: шапка, «Быстрый подбор»,
/// лента), как на сайте.
struct HomeCategories: View {
    let categories: [Category]
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    private static let short = ["realty": "Жильё", "electronics": "Техника", "personal": "Вещи", "home": "Для дома",
                                "hobby": "Хобби", "collectibles": "Коллекции", "business": "Бизнес"]

    // 24.12 (владелец): разделы — в две строки, видно четыре столбца и край пятого, остальные — свайпом вправо
    // (раньше кнопка «Ещё N»). Как на сайте (home.js, .hb-shelves).
    var body: some View {
        let half = (categories.count + 1) / 2
        let rows = [Array(categories.prefix(half)), Array(categories.dropFirst(half))]
        VStack(alignment: .leading, spacing: 0) {
            Text("Все разделы").font(.on(19, .heavy)).foregroundStyle(T.text)
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(rows.indices, id: \.self) { r in
                        HStack(alignment: .bottom, spacing: 8) {
                            ForEach(rows[r]) { c in tile(c) }
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 8)
            }
            .scrollClipDisabled()
            .padding(.horizontal, -20)
        }
    }

    private func tile(_ c: Category) -> some View {
        Button {
            Haptic.select()
            var q = SearchQuery()
            q.category = c.id
            q.city = app.city
            q.section = true
            nav.push(.search(q))
        } label: {
            ShelfTile(id: c.id, name: Self.short[c.id] ?? c.name, on: false)
        }
        .buttonStyle(.plain)
        .containerRelativeFrame(.horizontal) { w, _ in min((w - 64) / 4.35, 120) }
        .accessibilityLabel(c.name)
        .accessibilityHint("Открыть раздел")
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
                    Text("Бесплатно и за пару минут").font(.on(13.5)).foregroundStyle(T.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Label("Разместить", systemImage: "plus").font(.on(14.5, .heavy)).foregroundStyle(.white)
                    .labelStyle(TightLabel())
                    .padding(.horizontal, 16).frame(height: 42).background(Capsule().fill(T.accentRaised))
            }
            .foregroundStyle(T.text)
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.raised))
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

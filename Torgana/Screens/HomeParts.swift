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

    var body: some View {
        // Мягкий стиль: вдавленная дорожка, выбранная вкладка — приподнята.
        HStack(spacing: 4) {
            ForEach(HomeTab.allCases, id: \.self) { t in
                let on = tab == t
                Button {
                    Haptic.select()
                    tab = t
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

/// Разделы на главной (24.12, владелец; на сайте — .hb-shelves): широкие плитки в две строки, остальные — свайпом вправо.
/// Ширина плитки — по длине названия, обе строки заполнены до края. Нажали — страница раздела (SectionTop).
struct HomeCategories: View {
    let categories: [Category]
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    private static let short = ["realty": "Жильё", "electronics": "Техника", "personal": "Вещи", "home": "Для дома",
                                "hobby": "Хобби", "collectibles": "Коллекции", "business": "Бизнес"]
    private static let row: CGFloat = 900, gap: CGFloat = 8

    var body: some View {
        let half = (categories.count + 1) / 2
        VStack(alignment: .leading, spacing: 12) {
            Text("Все разделы").font(.on(19, .heavy)).foregroundStyle(T.text)
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: Self.gap) {
                    line(Array(categories.prefix(half)))
                    line(Array(categories.dropFirst(half)))
                }
                .padding(.horizontal, 20)
            }
            .scrollClipDisabled()
            .padding(.horizontal, -20)
        }
    }

    private func line(_ list: [Category]) -> some View {
        let weight = { (c: Category) -> CGFloat in CGFloat(9 + (Self.short[c.id] ?? c.name).count) }
        let unit = (Self.row - Self.gap * CGFloat(max(0, list.count - 1))) / max(1, list.map(weight).reduce(0, +))
        return HStack(spacing: Self.gap) { ForEach(list) { c in tile(c, width: (weight(c) * unit).rounded(.down)) } }
    }

    private func tile(_ c: Category, width: CGFloat) -> some View {
        Button {
            Haptic.select()
            var q = SearchQuery()
            q.category = c.id
            q.city = app.city
            nav.push(.search(q))
        } label: {
            SectionTile(name: Self.short[c.id] ?? c.name, pic: SectionPic.category(c.id), width: width, height: 108)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(c.name)
        .accessibilityHint("Открыть раздел")
    }
}

/// «Продайте ненужное — Разместить».
struct HomeSellBanner: View {
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        // Крупный шрифт — кнопка под словами, а не вместо них.
        let row = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 14))
        Button(action: action) {
            row {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Продайте ненужное").font(.on(18, .heavy)).lineLimit(1).minimumScaleFactor(0.7)
                    Text("Бесплатно и за пару минут").font(.on(13.5)).foregroundStyle(T.muted).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Label("Разместить", systemImage: "plus").font(.on(14.5, .heavy)).foregroundStyle(.white)
                    .labelStyle(TightLabel())
                    .fixedSize().padding(.horizontal, 16).frame(height: 42).background(Capsule().fill(T.accentRaised))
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

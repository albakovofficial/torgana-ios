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

/// 18.12 «На полке»: разделы серыми плитками с объёмной картинкой (`ShelfTile`). 20.12 (владелец): над ними «Все разделы»,
/// справа «Ещё N ⌄» — раскрывает остальные на месте, «Свернуть ⌃» — обратно; видно 8 разделов, плитки «Все» нет.
/// 21.12 «Полка раскрывается»: нажали раздел — под рядом его плитки выдвигается полка подразделов (`SubShelf`).
struct HomeCategories: View {
    @Binding var category: String?
    @Binding var sub: String
    let categories: [Category]
    let config: AppConfig?
    @State private var open = false
    @State private var shelf = false
    private static let first = 8
    private static let cols = 4
    private static let short = ["realty": "Жильё", "electronics": "Техника", "personal": "Вещи", "home": "Для дома",
                                "hobby": "Хобби", "collectibles": "Коллекции", "business": "Бизнес"]

    var body: some View {
        let shown = open ? categories : Array(categories.prefix(Self.first))
        let rows = stride(from: 0, to: shown.count, by: Self.cols).map { Array(shown[$0..<min($0 + Self.cols, shown.count)]) }
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Все разделы").font(.on(19, .heavy)).foregroundStyle(T.text)
                Spacer(minLength: 8)
                if categories.count > Self.first { moreButton }
            }
            VStack(spacing: 4) {
                ForEach(rows.indices, id: \.self) { r in
                    HStack(alignment: .bottom, spacing: 8) {
                        ForEach(0..<Self.cols, id: \.self) { i in
                            if i < rows[r].count { tile(rows[r][i]) } else { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                        }
                    }
                    if shelf, let c = rows[r].first(where: { $0.id == category }), let subs = config?.subs(c.id), !subs.isEmpty {
                        SubShelf(category: c, subs: subs, selected: $sub, home: true, column: rows[r].firstIndex(of: c),
                                 onClose: { withAnimation(.smooth(duration: 0.3)) { shelf = false } })
                            .padding(.top, 14).padding(.bottom, 8)
                            .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
                    }
                }
            }
        }
        .onAppear {
            if let c = category, (categories.firstIndex { $0.id == c } ?? 0) >= Self.first { open = true }
            if UserDefaults.standard.string(forKey: "sheet") == "subs" { category = "services"; shelf = true }   // снимок CI «/#sheet-subs»
        }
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
            .background(Capsule().fill(T.sunken))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(open ? "Свернуть разделы" : "Показать все разделы")
    }

    private func tile(_ c: Category) -> some View {
        let on = category == c.id
        return Button {
            Haptic.select()
            withAnimation(.smooth(duration: 0.3)) {
                if category != c.id { category = c.id; sub = ""; shelf = true }   // другой раздел — лента его и полка подразделов
                else { shelf.toggle() }                                            // тот же — полку открыть или свернуть
            }
        } label: {
            ShelfTile(id: c.id, name: Self.short[c.id] ?? c.name, on: on)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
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

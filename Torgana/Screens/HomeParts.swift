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

/// 18.12 «На полке»: разделы серыми плитками с объёмной картинкой (Cat-<id> в Assets, свои 3D-рендеры) — предмет стоит
/// на плитке и выглядывает за её верх, название снизу. Свёрнуто: 7 разделов и «Все» сеткой 4×2; «Все» раскрывает остальные.
struct HomeCategories: View {
    @Binding var category: String?
    let categories: [Category]
    @State private var open = false
    private static let first = 7
    private static let short = ["realty": "Жильё", "electronics": "Техника", "personal": "Вещи", "home": "Для дома",
                                "hobby": "Хобби", "collectibles": "Коллекции", "business": "Бизнес"]

    var body: some View {
        let shown = open ? categories : Array(categories.prefix(Self.first))
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .bottom), count: 4), spacing: 4) {
            ForEach(shown) { c in shelf(c.id, Self.short[c.id] ?? c.name, full: c.name) }
            if open { fold } else { shelf(nil, "Все", full: "Все разделы") }
        }
        .onAppear { if let c = category, (categories.firstIndex { $0.id == c } ?? 0) >= Self.first { open = true } }
    }

    private func toggle(_ v: Bool) { withAnimation(.smooth(duration: 0.32)) { open = v } }

    private func shelf(_ id: String?, _ name: String, full: String) -> some View {
        let on = id != nil && category == id
        return Button {
            Haptic.select()
            if category != id { category = id }   // тот же раздел — ленту не перезагружать
            toggle(id == nil)   // «Все» — раскрыть остальные разделы, раздел — выбрать и свернуть
        } label: {
            tileBody(on: on) {
                VStack(spacing: 4) {
                    pic(id).frame(height: 66, alignment: .bottom)
                    Text(name).font(.on(12.5, .semibold)).foregroundStyle(on ? T.accent : T.text).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(full)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(id == nil ? "Показать все разделы" : "")
    }

    private var fold: some View {
        Button { Haptic.select(); toggle(false) } label: {
            tileBody(on: false) {
                VStack(spacing: 10) {
                    Image(systemName: "chevron.up").font(.system(size: 22, weight: .bold)).foregroundStyle(T.accent)
                    Text("Свернуть").font(.on(12.5, .bold)).foregroundStyle(T.accent)
                }
                .padding(.bottom, 4)
            }
        }
        .buttonStyle(.plain)
    }

    /// Серая плитка высотой 78, над ней 22 — место, куда выглядывает картинка.
    private func tileBody(on: Bool, @ViewBuilder _ content: () -> some View) -> some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.surface).frame(height: 78)
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(T.accent, lineWidth: on ? 2 : 0))
            content().padding(.horizontal, 4).padding(.bottom, 8)
        }
        .frame(height: 100, alignment: .bottom)
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    @ViewBuilder private func pic(_ id: String?) -> some View {
        let name = "Cat-\(id ?? "all")"
        if UIImage(named: name) != nil {
            Image(name).resizable().scaledToFit().padding(.horizontal, 4)
        } else {   // раздел без картинки — прежний значок плиткой
            ToneTile(icon: id.map(CatIcon.of) ?? "square.grid.2x2.fill", tone: id.map(CatTone.of) ?? .blue, size: 50)
        }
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

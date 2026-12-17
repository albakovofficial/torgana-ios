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

/// Разделы цветными плитками; nil — «Все». «Все» раскрывает все разделы сеткой по 4 прямо на главной
/// (17.12, вариант B «Раскрыть на месте»); выбрали раздел или «Свернуть» — снова ряд.
struct HomeCategories: View {
    @Binding var category: String?
    let categories: [Category]
    @State private var open = false

    var body: some View {
        if open { grid } else { row }
    }

    // Выбранный раздел всегда виден в ряду: после выбора в сетке ряд прокручивается к нему.
    private var row: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 4) {
                    tile(nil, "Все", "square.grid.2x2.fill", .blue, size: 52).id("all")
                    ForEach(categories) { c in tile(c.id, c.name, CatIcon.of(c.id), CatTone.of(c.id), size: 52).id(c.id) }
                }
                .padding(.horizontal, 16).padding(.vertical, 6)
            }
            .onAppear { proxy.scrollTo(category ?? "all", anchor: .center) }
            .onChange(of: category) { _, c in withAnimation(.easeInOut(duration: 0.3)) { proxy.scrollTo(c ?? "all", anchor: .center) } }
        }
        .padding(.horizontal, -20)
    }

    private var grid: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Все категории").font(.on(17, .heavy)).foregroundStyle(T.text)
                Spacer()
                Text("\(categories.count) " + Fmt.plural(categories.count, "раздел", "раздела", "разделов")).font(.on(12.5)).foregroundStyle(T.muted)
            }
            .padding(.horizontal, 4)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4, alignment: .top), count: 4), spacing: 14) {
                ForEach(categories) { c in tile(c.id, c.name, CatIcon.of(c.id), CatTone.of(c.id), size: 54) }
                Button { toggle(false) } label: {
                    VStack(spacing: 7) {
                        Image(systemName: "chevron.up").font(.system(size: 20, weight: .bold)).foregroundStyle(T.accent)
                            .frame(width: 54, height: 54).background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(T.accentSoft))
                        Text("Свернуть").font(.on(11.5, .bold)).foregroundStyle(T.accent)
                    }
                    .padding(.top, 4)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12).padding(.top, 16).padding(.bottom, 14)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(T.card).shadow(color: Color(hex: 0x1F5AF0).opacity(0.08), radius: 17, y: 10))
        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))   // пустое место в карточке — ничего не открывает
        .transition(.opacity)
    }

    private func toggle(_ v: Bool) { withAnimation(.smooth(duration: 0.32)) { open = v } }

    private func tile(_ id: String?, _ name: String, _ icon: String, _ tone: Tone, size: CGFloat) -> some View {
        let on = category == id && !(open && id == nil)
        return Button {
            Haptic.select()
            if category != id { category = id }   // тот же раздел — ленту не перезагружать
            toggle(id == nil)   // «Все» — раскрыть все разделы, раздел — выбрать и свернуть
        } label: {
            VStack(spacing: 7) {
                ToneTile(icon: icon, tone: tone, size: size)
                    .shadow(color: Color(hex: 0x1F5AF0).opacity(0.16), radius: 7, y: 6)
                    .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous).strokeBorder(T.accent.opacity(on ? 0.35 : 0), lineWidth: 3).padding(-5))
                Text(name).font(.on(11.5, .semibold)).foregroundStyle(on ? T.accent : T.text)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
            }
            .frame(minWidth: open ? 0 : 72, maxWidth: open ? .infinity : 96)
            .padding(.top, 4)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(id == nil ? "Показать все разделы" : "")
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

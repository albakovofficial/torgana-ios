import SwiftUI

enum StyleTab: String, Hashable { case win, col, my }

// «Достижения»: награды на полках, коллекция и «Моё оформление».
struct StyleScreen: View {
    @State var tab: StyleTab
    /// Раздел коллекции, к которому прокрутить («Ещё» в «Моём»).
    @State private var jump: StyleKind?
    @State private var award: Award?
    @EnvironmentObject private var app: AppState
    @ObservedObject private var store = StyleStore.shared

    init(tab: StyleTab) { _tab = State(initialValue: tab) }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Color.clear.frame(height: 0).id("top")
                    PageCover(title: tab == .win ? "Достижения" : tab == .col ? "Коллекция" : "Моё оформление") {
                        Seg(items: [("win", "Награды"), ("col", "Коллекция"), ("my", "Моё")], value: Binding(get: { tab.rawValue }, set: { tab = StyleTab(rawValue: $0) ?? .win; proxy.scrollTo("top", anchor: .top) }))
                    }
                    if store.my == nil {
                        if store.failed { LoadFailed(error: "Проверьте интернет и попробуйте ещё раз") { await store.load() } } else { SkeletonRows(count: 4, image: 72) }
                    } else {
                        switch tab {
                        case .win: AwardsTab(open: $award)
                        case .col: CollectionTab { k in withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo(k, anchor: .top) } }
                        case .my: MyStyleTab { k in tab = .col; jump = k }
                        }
                    }
                }
                .padding(.horizontal, 20)
                TabBarSpace()
            }
            .onChange(of: jump) { _, k in
                guard let k else { return }
                Task { try? await Task.sleep(nanoseconds: 120_000_000); withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo(k, anchor: .top) }; jump = nil }
            }
            #if DEBUG
            .task {   // снимки CI: «/style/col#cover» — сразу к разделу, «/style#award-stars» — карточка награды
                guard let h = UserDefaults.standard.string(forKey: "styleAt") else { return }
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                if let k = StyleKind(rawValue: h) { proxy.scrollTo(k, anchor: .top) } else { award = Award.of(h) }
            }
            #endif
        }
        .sitePage()
        .refreshable { await store.load() }
        .task(id: app.me?.id) { await store.load() }   // открыли по ссылке раньше, чем узнали, кто вошёл
        .sheet(item: $award) { AwardSheet(award: $0) }
    }
}

/// Вкладка «Коллекция»: разделы полосами.
private struct CollectionTab: View {
    let jump: (StyleKind) -> Void
    @ObservedObject private var store = StyleStore.shared

    /// Обычный вид и награды за рамки — не товар витрины: награды — на своей вкладке.
    private func list(_ k: StyleKind) -> [StyleItem] {
        StyleItem.list(k).filter { x in
            if x.item.isEmpty { return false }
            if case .award = x.how, k == .frame { return false }
            return !x.isSeason || store.seasonOpen || store.has(x)
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(StyleKind.shop, id: \.self) { k in
                        Button { jump(k); Haptic.select() } label: { Text(k.chip).font(.on(14, .semibold)).foregroundStyle(T.text).padding(.horizontal, 15).frame(height: 40).background(Capsule().fill(T.raisedSm)) }.buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 4)
            }
            .padding(.horizontal, -20).padding(.bottom, 6)
            SeasonBanner()
            ForEach(StyleKind.shop, id: \.self) { k in
                VStack(alignment: .leading, spacing: 6) {
                    StyleHead(title: k.title, sub: k.sub)
                    StyleRow { ForEach(list(k)) { StyleCard(item: $0, width: k == .cover || k == .name ? 214 : 152) } }
                }
                .id(k)
            }
        }
    }
}

/// Вкладка «Моё»: как вы выглядите и всё, что есть.
private struct MyStyleTab: View {
    let more: (StyleKind) -> Void
    @EnvironmentObject private var app: AppState
    @ObservedObject private var store = StyleStore.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            StyleHero(name: app.me?.name ?? "", avatar: app.me?.avatar, style: store.mine, picture: store.my?.picture).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            ForEach(StyleKind.shop.filter { $0 != .st } + [.msg], id: \.self) { k in
                StyleHead(title: ["frame": "Рамка", "cover": "Обложка профиля", "ava": "Аватарка", "name": "Имя"][k.rawValue] ?? k.title)
                StyleRow {
                    ForEach(StyleItem.list(k).filter(store.has)) { x in small(x) }
                    if k != .msg || StyleItem.list(.msg).contains(where: { !store.has($0) }) { plus(k) }
                }
            }
            Button("Снять всё") { store.bare() }.buttonStyle(TButton(kind: .soft)).padding(.top, 14)
        }
    }
    private func small(_ x: StyleItem) -> some View {
        let on = store.on(x)
        return Button { store.wear(x.kind, x.item) } label: {
            VStack(spacing: 9) {
                StylePreview(item: x, size: 62).frame(height: 104).background(x.tint.color).clipped()
                Text(x.kind == .cover && x.item.isEmpty && store.my?.picture != nil ? "Своя картинка" : x.title).font(.on(13.5, .bold)).foregroundStyle(T.text).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85).frame(height: 34, alignment: .top).padding(.horizontal, 6)
            }
            .padding(.bottom, 4).frame(width: 118)
            .background(T.raised, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(on ? T.accentFill : .clear, lineWidth: 2.5))
        }
        .buttonStyle(PressStyle()).accessibilityLabel(x.title).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func plus(_ k: StyleKind) -> some View {
        Button { more(k == .msg ? .st : k) } label: {
            VStack(spacing: 9) {
                Image(systemName: "plus").font(.system(size: 22, weight: .semibold)).foregroundStyle(T.accent).frame(maxWidth: .infinity).frame(height: 104).background(T.surface)
                Text("Ещё").font(.on(13.5, .bold)).foregroundStyle(T.text).frame(height: 34, alignment: .top)
            }
            .padding(.bottom, 4).frame(width: 118)
            .background(T.raised, in: RoundedRectangle(cornerRadius: 24, style: .continuous)).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(PressStyle()).accessibilityLabel("Ещё в коллекции: \(k.title)")
    }
}

/// Верх профиля в миниатюре: обложка, аватарка с рамкой и имя.
struct StyleHero: View {
    let name: String
    let avatar: String?
    let style: PersonStyle?
    var picture: String? = nil   // своя картинка магазина — когда живая не надета
    var body: some View {
        let cover = style?.coverId, own = cover == nil ? API.shared.media(picture) : nil
        HStack(spacing: 30) {
            Avatar(name: name, url: avatar, size: 84, style: style)
            ShinyName(text: name, id: style?.nameId, size: 24, onDark: cover != nil || own != nil)
            Spacer(minLength: 0)
        }
        .padding(.leading, 36).padding(.trailing, 14).frame(height: 156)
        .background {
            if let own { RemoteImage(url: own) }
            if let cover { StyleCover(id: cover) }
            if cover != nil || own != nil { LinearGradient(colors: [Color(hex: 0x16161E).opacity(0), Color(hex: 0x16161E).opacity(0.66)], startPoint: UnitPoint(x: 0.5, y: 0.25), endPoint: UnitPoint(x: 0.5, y: 0.85)) } else { T.airHero }
        }
        .clipped()
    }
}

/// Новогодняя коллекция: что дают за объявление и зимний набор.
struct SeasonScreen: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @ObservedObject private var store = StyleStore.shared
    var body: some View {
        let free = StyleItem.season.filter { $0.how == .seasonFree }, set = StyleItem.season.filter { $0.how == .season }
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                StyleCover(id: "square").frame(height: 250 + AirFmt.topInset)
                    .overlay(LinearGradient(colors: [Color(hex: 0x0C1234).opacity(0), Color(hex: 0x0C1234).opacity(0.86)], startPoint: UnitPoint(x: 0.5, y: 0.35), endPoint: .bottom))
                    .overlay(alignment: .bottomLeading) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Новогодняя коллекция").font(.on(28, .heavy)).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
                            Text(left).font(.on(15)).foregroundStyle(Color(hex: 0xE1E6FF)).fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(20)
                    }
                    .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 30, bottomTrailingRadius: 30, style: .continuous))
                    .overlay(alignment: .topLeading) { BackButton().padding(.leading, 16).padding(.top, 6 + AirFmt.topInset) }
                    .padding(.horizontal, -20)
                StyleHead(title: "За объявление", sub: "Разместите любое объявление до \(last)")
                StyleRow { ForEach(free) { StyleCard(item: $0) } }
                if free.allSatisfy(store.has) { done("Получено") } else { Button("Разместить объявление") { nav.open(path: "/new") }.buttonStyle(TButton(kind: .accent)) }
                StyleHead(title: "Зимний набор", sub: "Аватарка, обложка, стикеры и эффект сделки").padding(.top, 14)
                StyleRow { ForEach(set) { StyleCard(item: $0) } }
                if set.allSatisfy(store.has) { done("В вашей коллекции") }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .ignoresSafeArea(.container, edges: .top)
        .sitePage(glass: false)
        .task(id: app.me?.id) { if store.my == nil { await store.load() } }
    }
    private var last: String { Fmt.date((store.my?.season?.until ?? 0) - 1000) }
    private var left: String {
        guard let s = store.my?.season else { return "" }
        let d = max(1, Int(((s.until / 1000 - Date().timeIntervalSince1970) / 86400).rounded(.up)))
        return "До \(last), осталось \(d) \(Fmt.plural(d, "день", "дня", "дней")). Потом получить её будет нельзя, а полученное останется у вас."
    }
    private func done(_ t: String) -> some View {
        Label(t, systemImage: "checkmark").font(.on(14.5, .bold)).foregroundStyle(T.good).frame(maxWidth: .infinity).frame(height: 44).background(Capsule().fill(T.goodSoft))
    }
}

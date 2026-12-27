import SwiftUI

// Примерка: вещь крупно, как она смотрится в профиле, объявлении, чате и отзыве, и кнопка внизу.
struct TryOnScreen: View {
    @State var item: StyleItem
    @State private var place = "me"
    @State private var sticker = ""
    @State private var award: Award?
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @ObservedObject private var store = StyleStore.shared

    init(kind: StyleKind, id: String) { _item = State(initialValue: StyleItem.of(kind, id)) }

    private var name: String { app.me?.name ?? "Имя" }
    /// Как будто уже надето.
    private var worn: PersonStyle {
        var s = store.mine ?? PersonStyle()
        switch item.kind { case .ava: s.ava = item.item; case .frame: s.frame = item.item; case .cover: s.cover = item.item; case .name: s.name = item.item; default: break }
        return s
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                stage.frame(maxWidth: .infinity).frame(height: ([.ava, .frame, .name].contains(item.kind) ? 254 : item.kind == .st ? 290 : 312) + AirFmt.topInset)
                    .background(item.tint.color)
                    .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 32, bottomTrailingRadius: 32, style: .continuous))
                    .overlay(alignment: .topLeading) { BackButton().padding(.leading, 16).padding(.top, 6 + AirFmt.topInset) }
                    .padding(.horizontal, -20)
                VStack(spacing: 3) {
                    Text(item.title).font(.on(25, .heavy)).foregroundStyle(T.text).accessibilityAddTraits(.isHeader)
                    Text(item.text).font(.on(15)).foregroundStyle(T.muted).multilineTextAlignment(.center)
                }
                .padding(.top, 4)
                if [.ava, .frame, .name].contains(item.kind) {
                    Seg(items: [("me", "Профиль"), ("ad", "Объявление"), ("chat", "Чат"), ("rev", "Отзыв")], value: $place)
                    context
                }
                if item.kind == .st { stickers }
                strip
            }
            .padding(.horizontal, 20).padding(.bottom, 20)
        }
        .ignoresSafeArea(.container, edges: .top)
        .sitePage(glass: false)
        .hidesTabBar()
        .safeAreaInset(edge: .bottom) { foot }
        .task(id: app.me?.id) { if store.my == nil { await store.load() } }
        .sheet(item: $award) { AwardSheet(award: $0) }
    }

    @ViewBuilder private var stage: some View {
        switch item.kind {
        case .ava: Avatar(name: name, url: app.me?.avatar, size: 176, style: PersonStyle(ava: item.item)).padding(.top, AirFmt.topInset)
        case .frame: Avatar(name: name, url: app.me?.avatar, size: 162, style: PersonStyle(ava: store.mine?.ava, frame: item.item)).padding(.top, AirFmt.topInset)
        case .cover:
            ZStack(alignment: .bottomLeading) {
                if item.item.isEmpty { T.airHero } else { StyleCover(id: item.item) }
                HStack(spacing: 28) { Avatar(name: name, url: app.me?.avatar, size: 84, style: worn); ShinyName(text: name, id: worn.nameId, size: 26, onDark: !item.item.isEmpty) }.padding(.leading, 36).padding(.bottom, 36)
            }
        case .name: ShinyName(text: String(name.prefix(12)), id: item.item.isEmpty ? nil : item.item, size: name.count > 7 ? 42 : 58).padding(.top, AirFmt.topInset)
        case .st: StickerView(id: current, size: 256).padding(.top, AirFmt.topInset)
        case .fx: chat(deal: true).overlay { if let a = DealArt(rawValue: item.item) { DealEffect(art: a, loop: true).id(item.item) } }
        case .wall: chat(deal: false).background(ChatWall(id: item.item))
        case .icon: homeScreen
        case .msg: chat(deal: false)
        }
    }
    private var pack: [String] { Stickers.sets[item.item] ?? [] }
    private var current: String { pack.contains(sticker) ? sticker : pack.first ?? "hi" }

    private func chat(deal: Bool) -> some View {
        VStack(spacing: 9) {
            Spacer(minLength: 0)
            bubble(deal ? "Договорились, забираю" : "Здравствуйте! Ещё продаётся?", true)
            if deal {
                Label("Сделка состоялась", systemImage: "checkmark").font(.on(15, .bold)).foregroundStyle(T.good).frame(maxWidth: .infinity).frame(height: 54).background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.raised))
            } else { bubble("Да, приезжайте сегодня", false); bubble("Уже выезжаю", true) }
        }
        .padding(.horizontal, 20).padding(.bottom, 26).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private func bubble(_ t: String, _ me: Bool) -> some View {
        Text(t).font(.on(16)).foregroundStyle(me ? .white : T.text).padding(.horizontal, 14).padding(.vertical, 10)
            .background(UnevenRoundedRectangle(topLeadingRadius: 19, bottomLeadingRadius: me ? 19 : 6, bottomTrailingRadius: me ? 6 : 19, topTrailingRadius: 19, style: .continuous).fill(me ? MsgColor.fill(item.kind == .msg ? item.item : store.worn.msg) : AnyShapeStyle(T.raisedSm)))
            .frame(maxWidth: .infinity, alignment: me ? .trailing : .leading)
    }
    private var homeScreen: some View {
        ZStack {
            LinearGradient(colors: [.dyn(0xB9CDF2, 0x27345E), .dyn(0xE9C9D6, 0x4B3557)], startPoint: .topLeading, endPoint: .bottomTrailing)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 16) {
                ForEach(0..<12, id: \.self) { i in
                    VStack(spacing: 5) {
                        if i == 5 { AppIconView(id: item.item, size: 58); Text("Торгана").font(.on(11.5, .semibold)).foregroundStyle(T.text) }
                        else { RoundedRectangle(cornerRadius: 13.5, style: .continuous).fill(.white.opacity(0.42)).frame(width: 58, height: 58); Text(" ").font(.on(11.5)) }
                    }
                }
            }
            .padding(.horizontal, 26).padding(.top, AirFmt.topInset)
        }
    }

    @ViewBuilder private var context: some View {
        Group {
            switch place {
            case "ad": HStack(spacing: 24) { Avatar(name: name, url: app.me?.avatar, size: 52, style: worn); VStack(alignment: .leading, spacing: 3) { ShinyName(text: name, id: worn.nameId, size: 17); stars }; Spacer(minLength: 0); Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).foregroundStyle(T.muted) }.padding(.leading, 34).padding(.trailing, 16)
            case "chat": HStack { VStack(alignment: .leading, spacing: 3) { ShinyName(text: name, id: worn.nameId, size: 19); Text("Продавец").font(.on(13.5)).foregroundStyle(T.text2) }; Spacer(minLength: 0); Avatar(name: name, url: app.me?.avatar, size: 44, style: worn) }.padding(.leading, 18).padding(.trailing, 34)
            case "rev": HStack(alignment: .top, spacing: 20) { Avatar(name: name, url: app.me?.avatar, size: 36, style: worn); VStack(alignment: .leading, spacing: 3) { HStack { ShinyName(text: name, id: worn.nameId, size: 15, weight: .bold); StarsRow(value: 5, size: 13) }; Text("Всё как на фото, спасибо за быструю встречу!").font(.on(15)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true) }; Spacer(minLength: 0) }.padding(.leading, 28).padding(.trailing, 16)
            default: StyleHero(name: name, avatar: app.me?.avatar, style: worn)
            }
        }
        .frame(maxWidth: .infinity).frame(height: 156)
        .background(T.raised, in: RoundedRectangle(cornerRadius: 24, style: .continuous)).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
    private var stars: some View { StarsRow(value: 5, size: 13) }

    private var stickers: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(pack, id: \.self) { s in
                Button { sticker = s; Haptic.select() } label: { StickerView(id: s, size: 100).padding(4).background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.raisedSm).opacity(s == current ? 1 : 0)) }.buttonStyle(PressStyle())
            }
        }
    }

    /// Остальные вещи раздела — листать, не выходя.
    private var strip: some View {
        ScrollViewReader { p in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(StyleItem.list(item.kind).filter { !$0.item.isEmpty && (!$0.isSeason || store.seasonOpen || store.has($0)) }) { x in
                        Button { withAnimation(.easeOut(duration: 0.2)) { item = x }; sticker = ""; Haptic.select() } label: {
                            mini(x).frame(width: 78, height: 78).background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raisedSm).opacity(x == item ? 1 : 0))
                        }
                        .buttonStyle(PressStyle()).id(x.id).accessibilityLabel(x.title).accessibilityAddTraits(x == item ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 6)
            }
            .padding(.horizontal, -20)
            .onAppear { p.scrollTo(item.id, anchor: .center) }
        }
    }
    @ViewBuilder private func mini(_ x: StyleItem) -> some View {
        switch x.kind {
        case .ava: Avatar(name: name, url: app.me?.avatar, size: 54, style: PersonStyle(ava: x.item))
        case .frame: Avatar(name: name, url: app.me?.avatar, size: 38, style: PersonStyle(ava: store.mine?.ava, frame: x.item))
        case .st: StickerView(id: x.item == "tag" ? "hi" : (Stickers.sets[x.item]?.first ?? "hi"), size: 66, still: true)
        case .icon: AppIconView(id: x.item, size: 52)
        case .name: ShinyName(text: String((name.split(separator: " ").first ?? "Имя").prefix(6)), id: x.item, size: 17)
        default: StylePreview(item: x, size: 40).frame(width: 62, height: 62).background(T.surface).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private var foot: some View {
        Group {
            if store.has(item) {
                if item.kind == .st { Button("Открыть сообщения") { StickerPanel.last = item.item; nav.tab = .messages }.buttonStyle(TButton(kind: .accent)) }
                else {
                    let on = store.on(item)
                    Button(on ? (item.item == item.kind.base ? item.kind.done : "Снять") : item.kind.verb) { store.wear(item.kind, on ? item.kind.base : item.item) }.buttonStyle(TButton(kind: on ? .soft : .accent)).disabled(on && item.item == item.kind.base)
                }
            } else if case .award(let id) = item.how, let a = Award.of(id) {
                let s = store.state(id)
                Button("Награда «\(a.title)» · \(s.n) из \(s.of)") { award = a }.buttonStyle(TButton(kind: .tint)).minimumScaleFactor(0.8)
            } else if item.isSeason, store.seasonOpen, item.how == .seasonFree {
                Button("Как получить") { nav.push(.season) }.buttonStyle(TButton(kind: .tint))
            } else { Button("Пока не в вашей коллекции") {}.buttonStyle(TButton(kind: .soft)).disabled(true) }
        }
        .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 8).background(T.bg.ignoresSafeArea())
    }
}

import SwiftUI

// Как вещь выглядит на карточке коллекции, в подарке за награду и в «Моём».
struct StylePreview: View {
    let item: StyleItem
    var size: CGFloat = 90
    @EnvironmentObject private var app: AppState
    @ObservedObject private var store = StyleStore.shared

    private var name: String { app.me?.name ?? "Имя" }
    var body: some View {
        ZStack {
            switch item.kind {
            case .ava: Avatar(name: name, url: app.me?.avatar, size: size, style: PersonStyle(ava: item.item))
            case .frame: Avatar(name: name, url: app.me?.avatar, size: size * 0.82, style: PersonStyle(ava: store.mine?.ava, frame: item.item))
            case .cover: if item.item.isEmpty { T.airHero } else { StyleCover(id: item.item) }
            case .name: ShinyName(text: String(name.prefix(9)), id: item.item.isEmpty ? nil : item.item, size: size * 0.4)
            case .st: StickerView(id: item.item == "tag" ? "haggle" : (Stickers.sets[item.item]?.first ?? "hi"), size: size * 1.3)
            case .fx: if let a = DealArt(rawValue: item.item) { DealEffect(art: a, loop: true) }
            case .wall: ChatWall(id: item.item)
            case .icon: AppIconView(id: item.item, size: size * 0.86)
            case .msg: MsgColor.fill(item.item)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Цвет своих сообщений.
enum MsgColor {
    static func fill(_ id: String) -> AnyShapeStyle {
        id == "sunset" ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xD8432C), Color(hex: 0xE8772E)], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(T.accentRaised)
    }
}

/// Фон чата: контурный узор одной краской на ровном цвете — в тёмной теме меняются только цвета.
struct ChatWall: View {
    let id: String
    nonisolated static let tints: [String: (bg: (UInt32, UInt32), ink: (UInt32, UInt32))] = [
        "doodle": ((0xE9EDF8, 0x1C2030), (0xB9C5EA, 0x323A58)), "clouds": ((0xDDEBF7, 0x1A2431), (0xFFFFFF, 0x273648)), "stars": ((0xE7E4F6, 0x191A33), (0xB7AEE2, 0x4A4C86)),
        "leaves": ((0xE6EFE0, 0x18231C), (0xB6CFA8, 0x2F4636)), "frost": ((0xE0ECF9, 0x152236), (0xFFFFFF, 0x33507A))]
    @State private var tile: UIImage?
    var body: some View {
        if let c = Self.tints[id] {
            Color.dyn(c.bg.0, c.bg.1).overlay {
                if let cg = (tile ?? StyleImages.cached("wall-\(id)"))?.cgImage {
                    Image(uiImage: UIImage(cgImage: cg, scale: 3, orientation: .up)).renderingMode(.template).resizable(resizingMode: .tile).foregroundStyle(Color.dyn(c.ink.0, c.ink.1))
                }
            }
            .task(id: id) { tile = await StyleImages.load("wall-\(id)") }
            .accessibilityHidden(true)
        } else { T.bg }
    }
}

struct AppIconView: View {
    let id: String
    let size: CGFloat
    var body: some View {
        StyleImage(name: "icon-\(id.isEmpty ? "plain" : id)")
            .frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: size * 0.23, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: size * 0.23, style: .continuous).strokeBorder(T.edge))
    }
}

/// Карточка вещи: рисунок, название, что с ней.
struct StyleCard: View {
    let item: StyleItem
    var width: CGFloat? = 152
    @EnvironmentObject private var nav: Nav
    @ObservedObject private var store = StyleStore.shared

    private var note: (String, Bool) {
        if store.on(item) { return (item.kind.done, true) }
        if store.has(item) { return (item.kind == .st ? item.kind.done : "В коллекции", true) }
        switch item.how {
        case .award(let a): let s = store.state(a); return ("Награда · \(s.n) из \(s.of)", false)
        case .season, .seasonFree: return ("До \(Fmt.date((store.my?.season?.until ?? 0) - 1000))", false)
        default: return ("Примерить", false)
        }
    }
    var body: some View {
        Button { nav.push(.tryOn(item.kind, item.item)) } label: {
            VStack(spacing: 3) {
                StylePreview(item: item).frame(height: 142).background(item.tint.color).clipped().padding(.bottom, 7)
                Text(item.title).font(.on(15, .bold)).foregroundStyle(T.text).lineLimit(1).minimumScaleFactor(0.85)
                Text(note.0).font(.on(13, .semibold)).foregroundStyle(note.1 ? T.good : T.muted).lineLimit(1)
            }
            .padding(.bottom, 13)
            .frame(width: width).frame(maxWidth: width == nil ? .infinity : nil)
            .background(T.raised, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityLabel("\(item.kind.one) «\(item.title)», \(note.0)").accessibilityAddTraits(.isButton)
    }
}

/// Лёгкое сжатие под пальцем.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.scaleEffect(configuration.isPressed ? 0.98 : 1).animation(.easeOut(duration: 0.15), value: configuration.isPressed) }
}

/// Полоса карточек, уходящая за край экрана.
struct StyleRow<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) { LazyHStack(spacing: 12, content: content).padding(.horizontal, 20).padding(.vertical, 6) }.padding(.horizontal, -20)
    }
}

struct StyleHead: View {
    let title: String
    var sub: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.on(20, .heavy)).foregroundStyle(T.text).accessibilityAddTraits(.isHeader)
            if let sub { Text(sub).font(.on(14)).foregroundStyle(T.muted) }
        }
        .padding(.horizontal, 4).padding(.top, 14)
    }
}

/// Вход в новогоднюю коллекцию: площадь с ёлкой.
struct SeasonBanner: View {
    @EnvironmentObject private var nav: Nav
    @ObservedObject private var store = StyleStore.shared
    var body: some View {
        if store.seasonOpen {
            Button { nav.push(.season) } label: {
                StyleCover(id: "square").frame(height: 150)
                    .overlay(LinearGradient(colors: [Color(hex: 0x0C1234).opacity(0.82), Color(hex: 0x0C1234).opacity(0.1)], startPoint: .leading, endPoint: UnitPoint(x: 0.75, y: 0.5)))
                    .overlay(alignment: .bottomLeading) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Новогодняя\nколлекция").font(.on(20, .heavy)).foregroundStyle(.white)
                            Text("Только до \(Fmt.date((store.my?.season?.until ?? 0) - 1000))").font(.on(13.5)).foregroundStyle(Color(hex: 0xE1E6FF))
                        }
                        .padding(18).multilineTextAlignment(.leading)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            .buttonStyle(PressStyle())
        }
    }
}

import SwiftUI

// MARK: - Аватар: фото или первая буква на фирменном градиенте.
/// style — что надето из коллекции: своя 3D-аватарка вместо фото и рамка вокруг (от 34 точек; выходит за круг на треть).
struct Avatar: View {
    let name: String
    let url: String?
    var size: CGFloat = 40
    var style: PersonStyle? = nil

    var body: some View {
        if let id = style?.frameId, size >= 34 {
            face.background { FrameLayer(id: id, front: false).frame(width: size * 1.7, height: size * 1.7) }
                .overlay { FrameLayer(id: id, front: true).frame(width: size * 1.7, height: size * 1.7) }
        } else { face }
    }
    @ViewBuilder private var face: some View { if let id = style?.avatarId { AvaFace(id: id, size: size) } else { photo } }
    private var photo: some View {
        ZStack {
            if let u = API.shared.media(url) {
                RemoteImage(url: u)
            } else {
                T.grad
                Text(String(name.prefix(1)).uppercased())
                    .font(.on(size * 0.42, .bold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

// MARK: - Сердечко «в избранное» (.fav-btn сайта): белый круг, сердце с переходом #FF6B6B → #E0115F — контуром или залитое.
// В ленте — 38 с сердцем 22 и без тени (как на телефоне); нажатие — «пульс» сердца и лёгкий отклик.
struct FavButton: View {
    let id: Int
    let initial: Bool?
    var size: CGFloat = 38
    var shadow = false
    var fill: Color = T.card
    @EnvironmentObject private var app: AppState
    @State private var pulse = 0

    static let heart = LinearGradient(colors: [Color(hex: 0xEC6A55), Color(hex: 0xE5533D)], startPoint: .topLeading, endPoint: .bottomTrailing)

    var body: some View {
        let on = app.isFav(id, initial)
        Button {
            pulse += 1
            Task { _ = await app.toggleFav(id, current: on) }
        } label: {
            Image(systemName: on ? "heart.fill" : "heart")
                .font(.system(size: size * 0.55, weight: .medium))
                .foregroundStyle(Self.heart)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: pulse)
                .frame(width: size, height: size)
                .background(Circle().fill(fill.shadow(.drop(color: T.shDark.opacity(shadow ? 1 : 0), radius: 5, x: 3, y: 3)).shadow(.drop(color: T.shLight.opacity(shadow ? 1 : 0), radius: 5, x: -3, y: -3))))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(on ? "Убрать из избранного" : "В избранное")
    }
}

/// «Пример» на фото — у примеров объявлений (сайт 1.67.0, .demo-badge).
struct DemoBadge: View {
    var big = false
    var body: some View {
        Text("Пример").font(.on(big ? 13.5 : 12, .bold)).foregroundStyle(T.accent)
            .padding(.horizontal, big ? 14 : 10).frame(height: big ? 32 : 26)
            .background(Capsule().fill(T.card.opacity(0.92)))
            .shadow(color: .black.opacity(0.08), radius: 4, y: 1)
            .padding(big ? 14 : 8)
            .accessibilityLabel("Пример объявления")
    }
}

// MARK: - Карточка объявления в ленте (.card сайта): фото 1:1 со скруглением 20, цена 17/750, название 14.5/500,
// характеристики и город — 12.5, «Доставка» — синим, продавец — аватарка 20 и имя.
/// Нажатие на строку списка (переписка, настройки): подсветка фона, как у ячеек iPhone.
struct RowPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(T.surface.opacity(configuration.isPressed ? 1 : 0))
            .animation(.easeOut(duration: configuration.isPressed ? 0.05 : 0.25), value: configuration.isPressed)
    }
}

/// Нажатие на карточку: лёгкое «утапливание» (как :active сайта, scale .98) с пружиной — карточка отзывается на палец.
struct CardPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Значок и текст вплотную (4 точки), значок поменьше — как иконки в строках сайта.
struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.font(.system(size: 11, weight: .semibold))
            configuration.title
        }
    }
}

// Лента в две колонки (.feed .grid сайта на телефоне: 2 колонки, 26 × 12): по рядам, ряд — по самой высокой карточке,
// чтобы строки продавцов стояли на одной линии. Ряды ленивые — в памяти только видимые; у последнего ряда — подгрузка.
struct ListingGrid: View {
    let items: [ListingCard]
    var seller = true
    var onAppearLast: (() -> Void)? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Самый крупный шрифт — одна карточка в ряд: в две колонки цена и название не помещались бы.
        let cols = typeSize.isAccessibilitySize ? 1 : 2
        let rows = Self.rows(items, cols: cols)
        LazyVStack(spacing: 26) {
            ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                HStack(alignment: .top, spacing: 12) {
                    ForEach(row) { cell($0, wide: row.count == 1 && $0.isXL) }
                    if cols == 2 && row.count == 1 && !row[0].isXL { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .onAppear { if i == rows.count - 1 { onAppearLast?() } }
            }
        }
    }

    /// Ряды ленты: по две карточки, XL — отдельным рядом. Перед ней нет пары — сначала встаёт следующая обычная, чтобы не было дыры.
    nonisolated static func rows(_ items: [ListingCard], cols: Int) -> [[ListingCard]] {
        var rows: [[ListingCard]] = [], pair: [ListingCard] = [], wide: [ListingCard] = []
        for x in items {
            if x.isXL { wide.append(x) } else { pair.append(x) }
            if pair.count == cols { rows.append(pair); pair = [] }
            if pair.isEmpty { rows += wide.map { [$0] }; wide = [] }
        }
        if !pair.isEmpty { rows.append(pair) }
        return rows + wide.map { [$0] }
    }

    private func cell(_ item: ListingCard, wide: Bool) -> some View {
        NavigationLink(value: Route.listing(item.id)) { ListingCardView(item: item, seller: seller, wide: wide) }
            .buttonStyle(CardPress())
            .frame(maxWidth: .infinity)
    }
}

// MARK: - Плашка-фильтр: 38 точек, 13.5/600; обычная — приподнятая, выбранная — вдавленная с синим текстом.
struct Chip: View {
    let title: String
    var icon: String? = nil
    var on = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let icon { Image(systemName: icon).font(.system(size: 14, weight: .medium)) }
                Text(title).font(.on(13.5, .semibold)).lineLimit(1)
            }
            .padding(.leading, icon == nil ? 14 : 11).padding(.trailing, 14)
            .frame(height: 38)
            .foregroundStyle(on ? T.accent : T.text)
            .background { if on { Capsule().fill(T.sunken) } else { Capsule().fill(T.raisedSm) } }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Пустой экран (.empty сайта): панель --surface со скруглением 28, заголовок 22/700, текст 16, тёмная кнопка.
// Сверху — значок на белой плитке с мягкой тенью; появляется плавно (не «выпрыгивает» после загрузки).
struct EmptyState: View {
    var icon: String = "sparkles"
    let title: String
    var text: String = ""
    var button: String? = nil
    var action: (() -> Void)? = nil
    @State private var shown = false

    var body: some View {
        VStack(spacing: 10) {
            Glyph(name: icon, size: 30, weight: .medium).foregroundStyle(T.accent)
                .frame(width: 84, height: 84)
                .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(T.raised).shadow(color: Color.black.opacity(0.07), radius: 12, y: 8))
                .scaleEffect(shown ? 1 : 0.86)
                .padding(.bottom, 6)
            Text(title).font(.on(22, .bold)).foregroundStyle(T.text).multilineTextAlignment(.center)
            if !text.isEmpty { Text(text).font(.on(16)).foregroundStyle(T.muted).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }
            if let button, let action {
                Button(button, action: action).buttonStyle(TButton(kind: .dark, height: 48, full: false)).padding(.top, 12)
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 48)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(T.sunken))
        .opacity(shown ? 1 : 0)
        .onAppear { withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { shown = true } }
    }
}

/// Не загрузилось или не открылось: причина и «Повторить» — одинаково на всех экранах; нет связи — свой значок.
struct LoadFailed: View {
    var title = "Не загрузилось"
    let error: String
    var retry: (() async -> Void)? = nil
    @ObservedObject private var net = Connectivity.shared

    private var icon: String { error == APIError.offline.message ? "wifi.slash" : "exclamationmark.triangle" }

    var body: some View {
        Group {
            if let retry {
                EmptyState(icon: icon, title: title, text: error, button: "Повторить") { Haptic.tap(); Task { await retry() } }
            } else {
                EmptyState(icon: icon, title: title, text: error)
            }
        }
        // Сеть вернулась — повторить самим, без нажатия.
        .onChange(of: net.restored) { _, _ in if let retry { Task { await retry() } } }
    }
}

/// Загрузка раздела — скелетон из блоков-карточек (Skeleton.swift); у ленты, объявления, чата и профиля — свои формы.
struct LoadingView: View {
    var body: some View { SkeletonPage() }
}

// Всплывающее сообщение снизу (как toast на сайте).
struct ToastHost: ViewModifier {
    @EnvironmentObject private var app: AppState

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let t = app.toast {
                HStack(spacing: 14) {
                    Text(t.text).font(.on(15, .medium)).multilineTextAlignment(t.undo == nil ? .center : .leading)
                    if let undo = t.undo {
                        Button { withAnimation { app.toast = nil }; Task { await undo() } } label: {
                            Text("Вернуть").font(.on(15, .bold)).underline().frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20).padding(.vertical, t.undo == nil ? 14 : 3)
                    .background(Capsule().fill(t.bad ? Color(hex: 0xA8322A) : Color(hex: 0x1C1B19)))
                    .padding(.horizontal, 24)
                    .padding(.bottom, 96)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .id(t.id)
                    .task(id: t.id) {
                        try? await Task.sleep(nanoseconds: t.undo == nil ? 2_800_000_000 : 6_000_000_000)
                        if app.toast?.id == t.id { withAnimation { app.toast = nil } }
                    }
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: app.toast)
    }
}

// Значки разделов — как на сайте (там свои рисунки; здесь — ближайшие системные).
enum CatIcon {
    static func of(_ id: String) -> String {
        switch id {
        case "transport": return "car"
        case "realty": return "house"
        case "jobs": return "briefcase"
        case "services": return "wrench.and.screwdriver"
        case "electronics": return "iphone"
        case "personal": return "tshirt"
        case "home": return "sofa"
        case "hobby": return "bicycle"
        case "collectibles": return "medal"
        case "animals": return "pawprint"
        case "business": return "building.2"
        default: return "square.grid.2x2"
        }
    }
}

extension Array {
    /// Элемент или nil, если индекса нет.
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

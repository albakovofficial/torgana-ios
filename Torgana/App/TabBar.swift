import SwiftUI

// Нижнее меню (1.83.0, холст «Торгана — меню и код из письма», версия 3; на сайте — navbar.js):
// открытый раздел — синий шарик над панелью, под ним плавный вырез. 24.12 (владелец: «закрепим эту плашку»): панель сплошная,
// прижата к низу экрана на всю ширину. 14 декабря — движение
// по видео владельца, сверено кадр в кадр: значок в шарике сразу гаснет, пустой шарик с вырезом за 0,1–0,2 с мягко
// (без перелёта) едет к новой вкладке, по прибытии в нём «распускается» новый значок с лёгким перелётом.
// Число непрочитанных — у «Сообщений»; у вошедшего вместо значка «Профиля» — аватарка.
struct TabBar: View {
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var app: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Вкладка, над которой стоит шарик (едет к nav.tab с длительностью по расстоянию), и значок в шарике.
    @State private var at: Tab?
    @State private var iconTab: Tab?
    @State private var iconShown = true

    private struct Item { let tab: Tab; let icon: String; let label: String }
    private let items: [Item] = [
        Item(tab: .home, icon: "house", label: "Главная"),
        Item(tab: .favorites, icon: "heart", label: "Избранное"),
        Item(tab: .post, icon: "plus.circle", label: "Подать объявление"),
        Item(tab: .messages, icon: "message", label: "Сообщения"),
        Item(tab: .profile, icon: "person", label: "Профиль")
    ]
    static let barHeight: CGFloat = 64
    /// На сколько панель опущена в полосу «Домой» (24.12, владелец: «пониже»); без полосы (iPhone SE) — чуть за край.
    /// От неё считают место те, кто стоит над панелью. На сайте — --bn-b.
    static var drop: CGFloat {
        let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first }.first
        return (window?.safeAreaInsets.bottom ?? 34) > 0 ? 18 : 6
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            // крайние значки — в 54 точках от края: вырез под шариком доходит ровно до края экрана
            let step = (w - 108) / CGFloat(items.count - 1)
            let center = { (i: Int) -> CGFloat in 54 + step * CGFloat(i) }
            let sel = items.firstIndex { $0.tab == (at ?? nav.tab) } ?? 0
            let x = center(sel)
            ZStack(alignment: .topLeading) {
                NotchBar(x: x)
                    .fill(T.card.shadow(.drop(color: T.shDark, radius: 9, y: -3)))
                    .frame(height: Self.barHeight + 60)   // продолжается под полосу «Домой»
                    .offset(y: 26)
                ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                    let near = min(1, max(0, (abs(x - center(i)) - 8) / 40))
                    Button { nav.reselect(item.tab) } label: {
                        glyph(item, size: 21, weight: .regular)
                            .overlay(alignment: .topTrailing) {
                                if item.tab == .messages { CountBadge(n: app.unread).offset(x: 11, y: -8) }
                            }
                            .opacity(near).scaleEffect(0.82 + 0.18 * near)
                            .frame(width: 48, height: 48)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(TabPress())
                    .position(x: center(i), y: 26 + Self.barHeight / 2)
                    .accessibilityLabel(item.label)
                    .accessibilityValue(item.tab == .messages && app.unread > 0 ? "\(app.unread) непрочитанных" : "")
                    .accessibilityAddTraits(item.tab == nav.tab ? .isSelected : [])
                    .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                        // Долгое нажатие на «Профиль» — шторка «Аккаунты» (решение 27.11, вариант A).
                        guard item.tab == .profile, app.me != nil else { return }
                        Haptic.impact(.medium)
                        app.accountsOpen = true
                    })
                }
                bubble(items.first { $0.tab == (iconTab ?? nav.tab) } ?? items[sel])
                    .position(x: x, y: 28)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .frame(height: Self.barHeight + 26)
        .offset(y: Self.drop)
        .dynamicTypeSize(...DynamicTypeSize.large)
        .onChange(of: nav.tab) { old, new in move(from: old, to: new) }
    }


    /// Переход: значок гаснет сразу, шарик едет (длительность по расстоянию, как на сайте), значок распускается в конце.
    private func move(from old: Tab, to new: Tab) {
        guard !reduceMotion, let a = items.firstIndex(where: { $0.tab == old }), let b = items.firstIndex(where: { $0.tab == new }) else {
            at = nil; iconTab = nil; iconShown = true
            return
        }
        let duration = 0.105 + min(0.12, Double(abs(a - b)) * 0.024)
        iconShown = false
        iconTab = new
        withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: duration)) { at = new }
        Task {
            try? await Task.sleep(for: .seconds(max(0.03, duration - 0.03)))
            guard nav.tab == new else { return }
            withAnimation(.spring(response: 0.2, dampingFraction: 0.55)) { iconShown = true }
        }
    }

    @ViewBuilder private func glyph(_ item: Item, size: CGFloat, weight: Font.Weight) -> some View {
        if item.tab == .profile, let me = app.me {
            Avatar(name: me.name, url: me.avatar, size: size + 4)
        } else {
            Image(systemName: item.icon).font(.system(size: size, weight: weight))
        }
    }

    // Шарик: кобальтовый с тонким светлым кольцом и мягкой тенью; значок появляется по прибытии.
    private func bubble(_ item: Item) -> some View {
        ZStack {
            Circle().fill(T.accentRaised)
            Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 1.5)
            glyph(item, size: 21, weight: .semibold)
                .foregroundStyle(.white)
                .scaleEffect(iconShown ? 1 : 0.45)
                .opacity(iconShown ? 1 : 0)
        }
        .frame(width: 52, height: 52)
    }
}

/// Нажатая иконка меню — синяя (на видео владельца иконка подсвечивается до перехода).
private struct TabPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(configuration.isPressed ? T.accent : T.text)
    }
}

/// Панель с вырезом под шариком: прямоугольник во всю ширину минус плавная «чаша» (кривые без изломов).
/// x анимируется — вырез едет вместе с шариком.
struct NotchBar: Shape {
    var x: CGFloat
    var animatableData: CGFloat { get { x } set { x = newValue } }

    func path(in r: CGRect) -> Path {
        let base = Path(r)
        let d: CGFloat = 38, a: CGFloat = 54
        var notch = Path()
        notch.move(to: CGPoint(x: x - a, y: -4))
        notch.addLine(to: CGPoint(x: x - a, y: r.minY))
        notch.addCurve(to: CGPoint(x: x, y: d), control1: CGPoint(x: x - a + 24, y: r.minY), control2: CGPoint(x: x - 31, y: d))
        notch.addCurve(to: CGPoint(x: x + a, y: r.minY), control1: CGPoint(x: x + 31, y: d), control2: CGPoint(x: x + a - 24, y: r.minY))
        notch.addLine(to: CGPoint(x: x + a, y: -4))
        notch.closeSubpath()
        return base.subtracting(notch)
    }
}

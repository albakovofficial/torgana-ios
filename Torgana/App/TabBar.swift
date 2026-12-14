import SwiftUI

// Нижнее меню (1.83.0, холст «Торгана — меню и код из письма», версия 3; на сайте — navbar.js):
// открытый раздел — синий шарик над полупрозрачной панелью, под ним плавный вырез. Шарик с вырезом едут к другой
// вкладке на пружине; на ходу шарик чуть сплющивается, значок в нём поворачивается, как у катящегося шара.
// Число непрочитанных — у «Сообщений»; у вошедшего вместо значка «Профиля» — аватарка.
struct TabBar: View {
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var app: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var squash = false

    private struct Item { let tab: Tab; let icon: String; let label: String }
    private let items: [Item] = [
        Item(tab: .home, icon: "house", label: "Главная"),
        Item(tab: .favorites, icon: "heart", label: "Избранное"),
        Item(tab: .post, icon: "plus.circle", label: "Подать объявление"),
        Item(tab: .messages, icon: "message", label: "Сообщения"),
        Item(tab: .profile, icon: "person", label: "Профиль")
    ]
    static let barHeight: CGFloat = 64

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let step = (w - 28) / CGFloat(items.count)
            let center = { (i: Int) -> CGFloat in 14 + step * (CGFloat(i) + 0.5) }
            let sel = items.firstIndex { $0.tab == nav.tab } ?? 0
            let x = center(sel)
            ZStack(alignment: .topLeading) {
                // Матовое стекло: размывает то, что под панелью, и слегка тонирует (текст под ней не читается).
                NotchBar(x: x)
                    .fill(.regularMaterial)
                    .overlay(NotchBar(x: x).fill(Color.dyn(0xFFFFFF, 0x1E222D).opacity(0.45)))
                    .overlay(NotchBar(x: x).stroke(T.line.opacity(0.8), lineWidth: 1))
                    .shadow(color: Color.black.opacity(0.13), radius: 16, y: 10)
                    .frame(height: Self.barHeight)
                    .offset(y: 26)
                ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                    let near = min(1, abs(x - center(i)) / 44)
                    Button { nav.reselect(item.tab) } label: {
                        glyph(item, size: 22, weight: .regular)
                            .foregroundStyle(T.text)
                            .overlay(alignment: .topTrailing) {
                                if item.tab == .messages { CountBadge(n: app.unread).offset(x: 11, y: -8) }
                            }
                            .opacity(near).scaleEffect(0.7 + 0.3 * near)
                            .frame(width: 48, height: 48)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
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
                bubble(items[sel])
                    .scaleEffect(x: squash ? 1.12 : 1, y: squash ? 0.9 : 1)
                    .offset(y: squash ? -4 : 0)
                    .position(x: x, y: 28)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .frame(height: Self.barHeight + 26)
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
        .dynamicTypeSize(...DynamicTypeSize.large)
        .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.72), value: nav.tab)
        .onChange(of: nav.tab) { _, _ in
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 0.14)) { squash = true }
            withAnimation(.spring(response: 0.38, dampingFraction: 0.6).delay(0.14)) { squash = false }
        }
    }

    @ViewBuilder private func glyph(_ item: Item, size: CGFloat, weight: Font.Weight) -> some View {
        if item.tab == .profile, let me = app.me {
            Avatar(name: me.name, url: me.avatar, size: size + 4)
        } else {
            Image(systemName: item.icon).font(.system(size: size, weight: weight))
        }
    }

    // Объёмный шарик: градиент, мягкий блик сверху, тень снизу. Значок поворачивается при смене вкладки.
    private func bubble(_ item: Item) -> some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [Color(hex: 0x5B95FF), Color(hex: 0x2F5BFF)], startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().fill(RadialGradient(colors: [.white.opacity(0.6), .white.opacity(0)], center: UnitPoint(x: 0.34, y: 0.22), startRadius: 0, endRadius: 26))
            Circle().strokeBorder(Color.black.opacity(0.12), lineWidth: 1)
            glyph(item, size: 22, weight: .semibold)
                .foregroundStyle(.white)
                .id(item.tab)
                .transition(.asymmetric(insertion: .scale(scale: 0.6).combined(with: .opacity), removal: .opacity))
                .rotation3DEffect(.degrees(squash ? 40 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
        }
        .frame(width: 56, height: 56)
        .shadow(color: Color(hex: 0x2F5BFF).opacity(0.38), radius: 11, y: 10)
    }
}

/// Панель с вырезом под шариком: скруглённый прямоугольник минус плавная «чаша» (кривые без изломов).
/// x анимируется — вырез едет вместе с шариком.
struct NotchBar: Shape {
    var x: CGFloat
    var animatableData: CGFloat { get { x } set { x = newValue } }

    func path(in r: CGRect) -> Path {
        let base = Path(roundedRect: r, cornerRadius: r.height / 2, style: .continuous)
        let d: CGFloat = 38, a: CGFloat = 52
        var notch = Path()
        notch.move(to: CGPoint(x: x - a, y: -4))
        notch.addLine(to: CGPoint(x: x - a, y: 0))
        notch.addCurve(to: CGPoint(x: x, y: d), control1: CGPoint(x: x - a + 22, y: 0), control2: CGPoint(x: x - 30, y: d))
        notch.addCurve(to: CGPoint(x: x + a, y: 0), control1: CGPoint(x: x + 30, y: d), control2: CGPoint(x: x + a - 22, y: 0))
        notch.addLine(to: CGPoint(x: x + a, y: -4))
        notch.closeSubpath()
        return base.subtracting(notch)
    }
}

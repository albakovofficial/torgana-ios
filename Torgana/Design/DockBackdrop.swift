import SwiftUI

// Под плавающей нижней панелью (меню, «Далее» в подаче) — размытие от её верха до края экрана. Только для снимков
// App Store (флаг запуска -store YES, CI: «#store»): в самом приложении панели остаются как были (решение владельца 8 декабря).
struct DockBackdrop: ViewModifier {
    private static let on = UserDefaults.standard.bool(forKey: "store")

    @ViewBuilder func body(content: Content) -> some View {
        if Self.on { blurred(content) } else { content }
    }

    private func blurred(_ content: Content) -> some View {
        content.background(alignment: .top) {
            Rectangle()
                .fill(.ultraThinMaterial)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.3)],
                                     startPoint: .top, endPoint: .bottom))
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        }
    }
}

extension View {
    /// Для снимков App Store — размыть всё под плавающей нижней панелью до её верха (вешать после внешних отступов панели).
    func dockBackdrop() -> some View { modifier(DockBackdrop()) }
}

import SwiftUI

// Под плавающей нижней панелью (меню, «Далее» в подаче) — размытие от её верха до края экрана: лента и поля
// не просвечивают резко между панелью и краем экрана (просьба владельца 8 декабря). Сверху — мягкий край, без линии.
struct DockBackdrop: ViewModifier {
    func body(content: Content) -> some View {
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
    /// Размыть всё под плавающей нижней панелью — до её верха (вешать после внешних отступов панели).
    func dockBackdrop() -> some View { modifier(DockBackdrop()) }
}

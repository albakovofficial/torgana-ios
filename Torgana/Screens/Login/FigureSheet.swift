import SwiftUI

/// Карточка с фигурой поверх настроек: смена пароля, код для почты. Фон темнеет, карточка выезжает снизу; клавиатура её поднимает.
private struct FigureSheet: View {
    @StateObject var card: FigureModel
    let hide: () -> Void
    @Binding var on: Bool

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(on ? 0.48 : 0).ignoresSafeArea()
                .onTapGesture { if !card.busy && !card.over { hide() } }
                .accessibilityLabel("Закрыть").accessibilityAddTraits(.isButton)
            FigureCard(card: card, grab: true).padding(.horizontal, 18).padding(.bottom, 14).offset(y: on ? 0 : 620)
        }
        .presentationBackground(.clear)
        .onAppear { withAnimation(.spring(response: 0.5, dampingFraction: 0.92)) { on = true } }
    }
}

private struct FigureSheetHost<Item: Identifiable>: ViewModifier {
    @Binding var item: Item?
    let card: @MainActor (Item, @escaping @MainActor () -> Void) -> FigureModel
    @State private var on = false

    func body(content: Content) -> some View {
        content.fullScreenCover(item: $item) { i in FigureSheet(card: card(i, hide), hide: hide, on: $on) }
    }

    private func hide() {
        withAnimation(.easeIn(duration: 0.28)) { on = false }
        Task { try? await Task.sleep(for: .milliseconds(290)); figureOpen { item = nil } }
    }
}

/// Открыть карточку поверх экрана (без системного выезда — она выезжает сама).
@MainActor func figureOpen(_ act: () -> Void) { var t = Transaction(); t.disablesAnimations = true; withTransaction(t, act) }

extension View {
    /// Показать карточку с фигурой поверх экрана, пока item не nil. card получает закрытие окна.
    func figureSheet<Item: Identifiable>(item: Binding<Item?>, card: @escaping @MainActor (Item, @escaping @MainActor () -> Void) -> FigureModel) -> some View {
        modifier(FigureSheetHost(item: item, card: card))
    }
}

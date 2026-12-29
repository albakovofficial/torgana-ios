import SwiftUI

/// Квадратик с галочкой: согласие на обработку данных (регистрация) и на показ всем (объявление, отзыв). Отдельная кнопка:
/// нажатие по ссылке рядом открывает документ, а не ставит галочку.
struct TickBox: View {
    let on: Bool
    let label: String
    let id: String
    let action: () -> Void

    var body: some View {
        Button { action(); Haptic.tap() } label: {
            RoundedRectangle(cornerRadius: 7, style: .continuous).fill(on ? AnyShapeStyle(T.accentFill) : AnyShapeStyle(FigFX.well))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(T.muted.opacity(on ? 0 : 0.85), lineWidth: 1.3))
                .overlay { Image(systemName: "checkmark").font(.system(size: 12, weight: .heavy)).foregroundStyle(.white).scaleEffect(on ? 1 : 0.3).opacity(on ? 1 : 0) }
                .frame(width: 24, height: 24).frame(width: 44, height: 44).contentShape(Rectangle()).padding(-10)
                .animation(.spring(response: 0.35, dampingFraction: 0.6), value: on)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(on ? "отмечено" : "не отмечено")
        .accessibilityIdentifier(id)
    }
}

/// Согласие показывать имя, фото и объявления всем: спрашиваем один раз — перед первым объявлением или отзывом (30.12, владелец:
/// «Давай Б»). Как на сайте — agree.js; документ — /page/public. Сервер прежней версии publicOk не присылает — не спрашиваем.
@MainActor struct AgreePublic {
    var on = false { didSet { bad = false } }
    private(set) var bad = false
    private(set) var nudge: CGFloat = 0

    static var needed: Bool { AppState.shared.me?.publicOk == false }
    /// Можно отправлять: согласие уже есть, его не спрашивают или галочка стоит.
    var ok: Bool { on || !Self.needed }
    /// Нажали «Опубликовать» без галочки: строка краснеет и вздрагивает.
    mutating func ask() { bad = true; nudge += 1; Haptic.warning() }
    /// Поле запроса — только когда спрашивали.
    var body: [String: JSONValue] { Self.needed ? ["public": .bool(true)] : [:] }
}

struct AgreePublicRow: View {
    @Binding var state: AgreePublic
    /// «объявления» или «отзывы».
    let what: String
    @EnvironmentObject private var app: AppState
    @State private var doc = false

    var body: some View {
        if app.me?.publicOk == false {
            HStack(alignment: .top, spacing: 12) {
                TickBox(on: state.on, label: "Разрешаю показывать всем моё имя, фото профиля и \(what)", id: "agree-public") { state.on.toggle() }
                VStack(alignment: .leading, spacing: 3) {
                    Text("Разрешаю [показывать всем](torgana-doc://public) моё имя, фото профиля и \(what)")
                        .font(.on(14.5, .semibold)).foregroundStyle(T.text).tint(T.accent)
                        .environment(\.openURL, OpenURLAction { _ in doc = true; return .handled })
                    Text(state.bad ? "Отметьте — без этого показывать нельзя." : "Спрашиваем один раз. Почту и телефон не показываем.")
                        .font(.on(13, state.bad ? .semibold : .regular)).foregroundStyle(state.bad ? T.danger : T.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raised))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(T.danger.opacity(state.bad ? 1 : 0), lineWidth: 2))
            .modifier(FigKick(t: state.nudge, keys: [(0, 0), (0.2, -6), (0.4, 5), (0.6, -3), (0.8, 2), (1, 0)], how: .slide))
            .animation(.linear(duration: 0.38), value: state.nudge)
            .sheet(isPresented: $doc) { DocView(slug: "public", close: { doc = false }).presentationDragIndicator(.visible) }
        }
    }
}

import UIKit

// Виброотклик — один словарь на всё приложение (как в системных приложениях iPhone):
// tap — нажатие (сердечко, отправка, «+»); soft — мягкий отклик жеста (свайп «ответить» дошёл до порога);
// select — выбор (вкладка, плашка, переключатель); success / warning / error — итог действия.
// Генераторы создаются один раз и «подогреваются» (prepare) — отклик без задержки на первом касании.
@MainActor
enum Haptic {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let softGen = UIImpactFeedbackGenerator(style: .soft)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let selection = UISelectionFeedbackGenerator()
    private static let note = UINotificationFeedbackGenerator()

    static func tap() { light.impactOccurred(); light.prepare() }
    static func soft() { softGen.impactOccurred(intensity: 0.8); softGen.prepare() }
    static func select() { selection.selectionChanged(); selection.prepare() }
    static func success() { note.notificationOccurred(.success); note.prepare() }
    static func warning() { note.notificationOccurred(.warning); note.prepare() }
    static func error() { note.notificationOccurred(.error); note.prepare() }

    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        let g = style == .heavy ? heavy : medium
        g.impactOccurred()
        g.prepare()
    }

    /// Подогреть всё заранее (при запуске) — первый отклик без задержки.
    static func warmUp() { [light, softGen, medium, heavy].forEach { $0.prepare() }; selection.prepare(); note.prepare() }
}

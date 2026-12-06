import UIKit

/// Открыта ли клавиатура. Пока открыта — нижнее меню прячется (как вкладки в Telegram и Авито), иначе оно всплывало бы
/// над клавиатурой и закрывало поле ввода и кнопки формы.
@MainActor
final class Keyboard: ObservableObject {
    static let shared = Keyboard()
    @Published private(set) var visible = false
    private var tokens: [NSObjectProtocol] = []

    private init() {
        let center = NotificationCenter.default
        for (name, shown) in [(UIResponder.keyboardWillShowNotification, true), (UIResponder.keyboardWillHideNotification, false)] {
            tokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { if self?.visible != shown { self?.visible = shown } }
            })
        }
    }
}

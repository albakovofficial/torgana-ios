#if DEBUG
import UIKit

/// Только для снимков экранов в CI (-kb YES): поставить курсор в поле ввода открытого экрана, чтобы снять его
/// с клавиатурой (проверка, что ничего важного не закрыто, — от iPhone SE до Pro Max).
@MainActor
enum ScreenshotAids {
    static func focusField() {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return }
        // Видимое поле: на экране, не прозрачное (скрытые вкладки — с прозрачностью 0) и принимает касания.
        func visible(_ v: UIView) -> Bool {
            var cur: UIView? = v
            while let c = cur {
                if c.isHidden || c.alpha < 0.01 || c.layer.opacity < 0.01 || !c.isUserInteractionEnabled { return false }
                cur = c.superview
            }
            return v.convert(v.bounds, to: window).intersects(window.bounds)
        }
        var found: [UIView] = []
        func walk(_ v: UIView) {
            if v is UITextField || v is UITextView, (v as? UITextView)?.isEditable ?? true, visible(v) { found.append(v) }
            v.subviews.forEach(walk)
        }
        walk(window)
        // Последнее найденное — сверху (шторка поверх экрана).
        found.last?.becomeFirstResponder()
    }
}
#endif

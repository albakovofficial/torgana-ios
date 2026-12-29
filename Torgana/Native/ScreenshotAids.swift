#if DEBUG
import UIKit

/// Только для проверок в CI (в выпуск не попадает):
/// -kb YES — курсор в поле ввода открытого экрана, чтобы снять его с клавиатурой (от iPhone SE до Pro Max);
/// -tour YES — приложение само проходит главные экраны туда и обратно (-rounds — сколько кругов, обычно 3); CI смотрит,
/// перестаёт ли расти память, и ищет утечки (leaks).
@MainActor
enum ScreenshotAids {
    static func tour() async {
        let nav = Nav.shared
        func step(_ act: () -> Void) async { act(); try? await Task.sleep(for: .seconds(2)) }
        try? await Task.sleep(for: .seconds(4))
        for round in 1...max(3, UserDefaults.standard.integer(forKey: "rounds")) {
            for path in ["/l/5", "/messages/1", "/u/2", "/profile/settings#sf", "/profile/business", "/search?q=%D0%B0", "/page/help", "/profile/stats/1"] {
                await step { nav.open(path: path) }
                await step { nav.paths = [:]; nav.tab = .home }
            }
            for t in [Tab.favorites, .messages, .post, .profile, .home] { await step { nav.tab = t } }
            await step { AppState.shared.menuOpen = true }
            await step { AppState.shared.menuOpen = false }
            FileHandle.standardError.write(Data("TOUR ROUND \(round)\n".utf8))
        }
        print("TOUR DONE")
    }

    /// Экран потянули вниз и держат: обложка должна растянуться, а не оторваться от верха.
    static func pull() {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return }
        func walk(_ v: UIView) {
            if let s = v as? UIScrollView, s.bounds.height > window.bounds.height * 0.7, s.alpha > 0.5 { s.setContentOffset(CGPoint(x: 0, y: -s.adjustedContentInset.top - 130), animated: false) }
            v.subviews.forEach(walk)
        }
        walk(window)
    }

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

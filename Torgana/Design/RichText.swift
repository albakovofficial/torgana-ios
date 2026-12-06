import SwiftUI

// Текст с жирным и ссылками — тексты помощи (разметка **жирный** и [ссылка](/page/rules)) и документы с сервера.
// Шрифт задаётся каждому куску явно: Onest — отдельные файлы на каждую толщину, «жирный» сам не подберётся.
enum Rich {
    /// Разметка Markdown (только жирный и ссылки) → текст шрифтом Onest нужного размера.
    static func md(_ s: String, size: CGFloat, weight: Font.Weight = .regular) -> AttributedString {
        let opts = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        let src = (try? AttributedString(markdown: s, options: opts)) ?? AttributedString(s)
        // Собираем заново по кускам: менять строку, перебирая её же куски, нельзя (индексы устаревают).
        var out = AttributedString()
        for r in src.runs {
            let strong = r.inlinePresentationIntent?.contains(.stronglyEmphasized) == true
            out += run(String(src[r.range].characters), size: size, bold: strong, weight: weight, link: r.link)
        }
        return out
    }

    /// Кусок текста: жирный, ссылка.
    static func run(_ s: String, size: CGFloat, bold: Bool = false, weight: Font.Weight = .regular, link: URL? = nil) -> AttributedString {
        var a = AttributedString(s)
        a.font = .on(size, bold ? .bold : weight)
        if let link { a.link = link; a.foregroundColor = T.accent }
        return a
    }
}

/// Ссылки в тексте: свои адреса (/page/rules, /messages/support) — экранами приложения, почта и чужие сайты — системой.
struct InAppLinks: ViewModifier {
    func body(content: Content) -> some View {
        content.environment(\.openURL, OpenURLAction { url in
            if url.scheme == nil || Router.shared.isInternal(url) {
                let path = (url.path.isEmpty ? "/" : url.path) + (url.query.map { "?" + $0 } ?? "") + (url.fragment.map { "#" + $0 } ?? "")
                MainActor.assumeIsolated { Nav.shared.open(path: path) }   // ссылку нажали — это главный поток
                return .handled
            }
            return .systemAction
        })
    }
}

extension View {
    func inAppLinks() -> some View { modifier(InAppLinks()) }
}

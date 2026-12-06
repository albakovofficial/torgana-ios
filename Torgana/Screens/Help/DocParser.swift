import SwiftUI

// Документ с сервера (/api/pages/:slug, lib/legal.js) → родные блоки. Разметку собирает сам сервер, она простая:
// h2 — разделы, p (p.muted «Редакция от …»), ul/li, ol.rules-list (запрещённое: название, пояснение, закон),
// div.req (реквизиты: span — подпись, b — значение), внутри строк — strong/b, a, br, span.muted.
struct ParsedDoc {
    struct Ban: Hashable { let name: String; let text: String; let law: String }
    enum Block {
        case para(AttributedString)
        case muted(AttributedString)
        case bullets([AttributedString])
        case numbered([AttributedString])
        case bans([Ban])
        case requisites([(String, AttributedString)])
    }
    struct Section: Identifiable { let id: Int; let title: String; var blocks: [Block] }

    var edition = ""
    var intro: [Block] = []
    var sections: [Section] = []
    var words = 0

    /// Минуты чтения — как на сайте: 180 слов в минуту.
    var minutes: Int { max(1, Int((Double(words) / 180).rounded())) }

    init(html: String, size: CGFloat = 15.5) {
        let root = HTMLTree.parse(html)
        words = root.plain.split(whereSeparator: \.isWhitespace).count
        for n in root.children {
            guard let tag = n.tag else {
                let t = n.plain.trimmingCharacters(in: .whitespacesAndNewlines)
                if !t.isEmpty { add(.para(Rich.run(t, size: size))) }
                continue
            }
            switch tag {
            case "h2":
                let title = n.plain.trimmingCharacters(in: .whitespacesAndNewlines).replacing(#/^\d+\.\s*/#, with: "")
                sections.append(Section(id: sections.count, title: title, blocks: []))
            case "p":
                let text = n.plain.trimmingCharacters(in: .whitespacesAndNewlines)
                if n.has(class: "muted") && text.hasPrefix("Редакция") { edition = String(text.trimmingSuffix(".")); continue }
                add(n.has(class: "muted") ? .muted(n.inline(size: size - 1.5)) : .para(n.inline(size: size)))
            case "ul": add(.bullets(n.elements("li").map { $0.inline(size: size - 0.5) }))
            case "ol" where n.has(class: "rules-list"): add(.bans(n.elements("li").map(Self.ban)))
            case "ol": add(.numbered(n.elements("li").map { $0.inline(size: size - 0.5) }))
            case "div" where n.has(class: "req"):
                var rows: [(String, AttributedString)] = []
                var key = ""
                for c in n.children where c.tag != nil {
                    if c.tag == "span" { key = c.plain.trimmingCharacters(in: .whitespacesAndNewlines) }
                    else { rows.append((key, c.inline(size: size, bold: true))); key = "" }
                }
                add(.requisites(rows))
            default: add(.para(n.inline(size: size)))
            }
        }
    }

    private mutating func add(_ b: Block) {
        if sections.isEmpty { intro.append(b) } else { sections[sections.count - 1].blocks.append(b) }
    }

    /// «<strong>Оружие:</strong> текст.<br><span class="muted">Основание: закон.</span>» → название, пояснение, закон.
    private static func ban(_ li: HTMLTree) -> Ban {
        let name = li.elements("strong").first?.plain.trimmingCharacters(in: .whitespacesAndNewlines).trimmingSuffix(":") ?? ""
        let law = li.children.first { $0.has(class: "muted") }?.plain.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let text = li.children.filter { $0.tag == nil }.map(\.plain).joined()
            .trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: ".: "))
        return Ban(name: String(name), text: text, law: law)
    }
}

private extension String {
    func trimmingSuffix(_ s: String) -> Substring { hasSuffix(s) ? dropLast(s.count) : Substring(self) }
}

/// Дерево разметки: элемент (tag, классы, ссылка) или кусок текста (tag == nil).
final class HTMLTree {
    let tag: String?
    var attrs: [String: String] = [:]
    var children: [HTMLTree] = []
    var text = ""

    init(tag: String?) { self.tag = tag }

    func has(class c: String) -> Bool { (attrs["class"] ?? "").split(separator: " ").contains { $0 == c } }
    func elements(_ t: String) -> [HTMLTree] { children.filter { $0.tag == t } }

    /// Текст без разметки (пробелы схлопнуты).
    var plain: String {
        if tag == nil { return text }
        if tag == "br" { return "\n" }
        return children.map(\.plain).joined()
    }

    /// Строка с жирным и ссылками шрифтом Onest.
    func inline(size: CGFloat, bold: Bool = false, link: URL? = nil, muted: Bool = false) -> AttributedString {
        if tag == nil {
            var a = Rich.run(text, size: size, bold: bold, link: link)
            if muted && link == nil { a.foregroundColor = T.muted }
            return a
        }
        if tag == "br" { return AttributedString("\n") }
        let b = bold || tag == "strong" || tag == "b"
        let l = tag == "a" ? attrs["href"].flatMap(URL.init(string:)) : link
        var out = AttributedString()
        for c in children { out += c.inline(size: size, bold: b, link: l, muted: muted || has(class: "muted")) }
        // Пробелы по краям строки (переносы в разметке) — лишние.
        while out.characters.first == " " { out.removeSubrange(out.startIndex..<out.index(afterCharacter: out.startIndex)) }
        while out.characters.last == " " { out.removeSubrange(out.index(beforeCharacter: out.endIndex)..<out.endIndex) }
        return out
    }

    private static let voids: Set<String> = ["br", "hr", "img", "input", "meta", "link"]

    static func parse(_ html: String) -> HTMLTree {
        let root = HTMLTree(tag: "root")
        var stack = [root]
        var i = html.startIndex
        while i < html.endIndex {
            if html[i] == "<", let close = html[i...].firstIndex(of: ">") {
                let body = html[html.index(after: i)..<close]
                i = html.index(after: close)
                if body.hasPrefix("!") { continue }                       // комментарий, doctype
                if body.hasPrefix("/") {
                    let name = body.dropFirst().trimmingCharacters(in: .whitespaces).lowercased()
                    if let k = stack.lastIndex(where: { $0.tag == name }), k > 0 { stack.removeSubrange(k...) }
                    continue
                }
                let name = String(body.prefix { !$0.isWhitespace && $0 != "/" }).lowercased()
                let node = HTMLTree(tag: name)
                for m in body.matches(of: #/([a-zA-Z][\w-]*)\s*=\s*"([^"]*)"/#) { node.attrs[String(m.1).lowercased()] = decode(String(m.2)) }
                stack[stack.count - 1].children.append(node)
                if !voids.contains(name) && !body.hasSuffix("/") { stack.append(node) }
            } else {
                let next = html[i...].firstIndex(of: "<") ?? html.endIndex
                // Переносы и отступы разметки — один пробел; неразрывные пробелы текста сохраняем.
                let raw = decode(String(html[i..<next]).replacing(#/[ \t\r\n]+/#, with: " "))
                if !raw.isEmpty {
                    let n = HTMLTree(tag: nil)
                    n.text = raw
                    stack[stack.count - 1].children.append(n)
                }
                i = next
            }
        }
        return root
    }

    private static let entities = ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&#x27;": "'", "&nbsp;": "\u{00A0}",
                                   "&laquo;": "«", "&raquo;": "»", "&mdash;": "—", "&ndash;": "–", "&hellip;": "…"]

    static func decode(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var out = s
        for (k, v) in entities where k != "&amp;" { out = out.replacingOccurrences(of: k, with: v) }
        return out.replacingOccurrences(of: "&amp;", with: "&")
    }
}

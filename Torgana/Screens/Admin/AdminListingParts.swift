import SwiftUI

// Части проверки объявления (modParts сайта, admin-content.js): подсветка запрещённых слов, история, продавец, жалобы.

enum AdminHighlight {
    /// Слова, начинающиеся с найденных основ, — с жёлтой подложкой (stemHits сайта: регистр и «ё» не важны).
    static func text(_ s: String, stems: [String]) -> AttributedString {
        var out = AttributedString(s)
        guard !stems.isEmpty, !s.isEmpty else { return out }
        let alt = stems.map { NSRegularExpression.escapedPattern(for: $0.lowercased().replacingOccurrences(of: "ё", with: "е")) }.joined(separator: "|")
        guard let re = try? NSRegularExpression(pattern: "(?<![а-яa-z0-9])(?:\(alt))[а-яa-z0-9]*", options: [.caseInsensitive]) else { return out }
        // «ё» → «е» и нижний регистр не меняют длину строки в UTF-16 — диапазоны совпадают с исходной строкой.
        let low = s.lowercased().replacingOccurrences(of: "ё", with: "е")
        guard (low as NSString).length == (s as NSString).length else { return out }
        for m in re.matches(in: low, range: NSRange(location: 0, length: (low as NSString).length)) {
            guard let r = Range(m.range, in: s), let a = Range(r, in: out) else { continue }
            out[a].backgroundColor = T.warnSoft
            out[a].foregroundColor = T.text
        }
        return out
    }
}

/// Строка истории — как eventText сайта.
enum AdminEventText {
    private static let field = ["title": "название", "description": "описание", "category": "категория", "price": "цена", "priceUnit": "единица цены",
                                "city": "город", "condition": "состояние", "delivery": "доставка", "bargain": "торг", "exchange": "обмен", "photos": "фото",
                                "variants": "цвета и размеры"]

    @MainActor static func text(_ e: AdminListingPage.Event) -> (String, Color?) {
        let d = e.data
        let s = { (k: String) -> String in if case .string(let v)? = d?[k] { return v }; return "" }
        switch e.kind {
        case "created": return ("Создано" + (s("flags").isEmpty ? "" : " · похоже на: \(s("flags"))"), s("flags").isEmpty ? nil : T.warn)
        case "edited": return ("Изменено и отправлено на проверку" + changes(d?["changes"]), nil)
        case "status":
            let t = ["active": "снова опубликовал", "sold": "отметил «продано»", "archived": "снял с публикации", "deleted": "удалил объявление (переписки сохранены)"][s("status")] ?? s("status")
            return ("Автор: \(t)", nil)
        case "stock":
            var out = false
            if case .bool(let b)? = d?["out"] { out = b }
            return ("Автор: \([s("color"), s("size")].filter { !$0.isEmpty }.joined(separator: ", ")) — \(out ? "нет в наличии" : "снова в наличии")", nil)
        case "approved": return ("Опубликовано после проверки", T.good)
        case "published": return ("Опубликовано в выбранное автором время", nil)
        case "expired": return ("Снято: прошло 30 дней", nil)
        case "rejected": return ("На исправление: \(s("reason"))", T.danger)
        case "declined": return ("Отклонено: \(s("reason"))", T.danger)
        case "photos-edited": return ("Модератор поправил фото: \(s("what"))", nil)
        case "appeal": return ("Апелляция: «\(s("text"))»", nil)
        case "appeal-denied": return ("Отказ по апелляции: \(s("reason"))", nil)
        case "appeal-approved": return ("Апелляция одобрена, объявление опубликовано", T.good)
        case "restored": return ("Восстановлено модератором", T.good)
        case "report": return ("Жалоба: \(s("reason"))" + (s("text").isEmpty ? "" : " — «\(s("text"))»"), T.warn)
        case "reports-dismissed":
            var n = 0
            if case .number(let v)? = d?["count"] { n = Int(v) }
            return ("Жалобы закрыты (\(n)): \(s("comment"))", nil)
        case "author-blocked": return ("Автор заблокирован", T.danger)
        case "author-unblocked": return ("Автор разблокирован", nil)
        default: return (e.kind, nil)
        }
    }

    /// Что изменил автор: «цена: 9 000 ₽ → 8 000 ₽», описание и варианты — без значений, фото — числом.
    @MainActor private static func changes(_ v: JSONValue?) -> String {
        guard case .object(let o)? = v, !o.isEmpty else { return "" }
        let lines = o.keys.sorted().compactMap { k -> String? in
            guard case .array(let pair)? = o[k], pair.count == 2 else { return nil }
            let name = field[k] ?? k
            if k == "description" { return "\(name): текст изменён" }
            if k == "variants" { return "\(name): изменены" }
            return "\(name): \(value(k, pair[0])) → \(value(k, pair[1]))"
        }
        return lines.isEmpty ? "" : "\n" + lines.map { "• \($0)" }.joined(separator: "\n")
    }

    @MainActor private static func value(_ k: String, _ v: JSONValue) -> String {
        switch v {
        case .string(let s):
            if k == "category" { return AdminNames.category(s) }
            if k == "condition" { return AdminNames.condition(s) }
            return s.isEmpty ? "—" : s
        case .number(let n):
            if k == "price" { return Fmt.price(Int(n)) }
            return n == n.rounded() ? String(Int(n)) : String(n)
        case .bool(let b): return b ? "есть" : "нет"
        default: return "—"
        }
    }
}

/// Продавец: имя, почта, телефон, объявления, жалобы, статус; «Убрать фото» и «Заблокировать автора».
struct AdminSellerPanel: View {
    let u: AdminListingPage.Seller
    @Binding var ask: ReasonAsk?
    var reload: @MainActor () async -> Void
    @EnvironmentObject private var nav: Nav
    @State private var confirm: AdminConfirm?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Продавец").font(.on(18, .heavy)).foregroundStyle(T.text)
            Button { nav.push(.admin(.user(u.id))) } label: {
                HStack(spacing: 12) {
                    Avatar(name: u.name, url: u.avatar, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(u.name).font(.on(15.5, .bold)).foregroundStyle(T.accent)
                        Text("\(u.email ?? "")\(u.emailVerified == true ? "" : " · почта не подтверждена")").font(.on(13)).foregroundStyle(T.muted).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(.plain)
            VStack(spacing: 8) {
                kv("Телефон", u.phone?.isEmpty == false ? u.phone! : "—")
                kv("На сайте сейчас", "\(u.counts.active)")
                kv("На проверке", "\(u.counts.pending)")
                kv("Всего объявлений", "\(u.counts.total)")
                kv("Ждут исправления", "\(u.counts.rejected)", tone: u.counts.rejected > 0 ? T.danger : nil)
                if let n = u.counts.declined, n > 0 { kv("Отклонены", "\(n)", tone: T.danger) }
                kv("Жалобы на продавца", "\(u.reportsAgainst ?? 0)", tone: (u.reportsAgainst ?? 0) > 0 ? T.warn : nil)
                kv("Статус", u.blocked == true ? "заблокирован" : "активен", tone: u.blocked == true ? T.danger : nil)
            }
            HStack(spacing: 8) {
                if u.avatar?.isEmpty == false {
                    Button("Убрать фото") { confirm = .removePhoto(u.id, after: reload) }.buttonStyle(TButton(kind: .soft, height: 42))
                }
                if u.isAdmin != true {
                    Button(u.blocked == true ? "Разблокировать" : "Заблокировать автора") {
                        if u.blocked == true { confirm = .unblock(u.id, after: reload) } else { ask = AdminAsk.block(u.id) }
                    }
                    .buttonStyle(TButton(kind: .soft, height: 42))
                }
            }
        }
        .panel(radius: 22, padding: 16)
        .adminConfirm($confirm)
    }

    private func kv(_ k: String, _ v: String, tone: Color? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(k).font(.on(14)).foregroundStyle(T.muted)
            Spacer(minLength: 8)
            Text(v).font(.on(14, .semibold)).foregroundStyle(tone ?? T.text).multilineTextAlignment(.trailing)
        }
    }
}

/// Жалобы на объявление: открытые и закрытые (бледнее, с решением).
struct AdminReportsPanel: View {
    let items: [AdminListingPage.Report]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Жалобы · \(items.count)").font(.on(18, .heavy)).foregroundStyle(T.text)
            ForEach(items) { r in
                VStack(alignment: .leading, spacing: 4) {
                    Text(r.reason).font(.on(15, .bold)).foregroundStyle(T.text)
                    if let t = r.text, !t.isEmpty { Text(t).font(.on(14)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true) }
                    Text([r.user?.name ?? "пользователь", Fmt.dayTime(r.at), r.resolvedAt != nil ? "закрыта: \(r.resolution ?? "")" : ""].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(r.resolvedAt == nil ? T.warnSoft : T.surface))
                .opacity(r.resolvedAt == nil ? 1 : 0.7)
            }
        }
        .panel(radius: 22, padding: 16)
    }
}

/// История объявления — новое сверху, точка цвета события.
struct AdminHistoryPanel: View {
    let events: [AdminListingPage.Event]
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("История").font(.on(18, .heavy)).foregroundStyle(T.text)
            ForEach(events.reversed()) { e in
                let (t, tone) = AdminEventText.text(e)
                HStack(alignment: .top, spacing: 10) {
                    Circle().fill(tone ?? T.faint).frame(width: 9, height: 9).padding(.top, 5)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t).font(.on(14)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                        Text([Fmt.dayTime(e.at), e.actor.map { "\($0.name)\($0.isAdmin == true ? " (модератор)" : "")" } ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.on(12)).foregroundStyle(T.muted)
                    }
                }
            }
        }
        .panel(radius: 22, padding: 16)
    }
}

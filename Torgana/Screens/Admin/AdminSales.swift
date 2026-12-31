import SwiftUI

// Продажи в модерации (сайт 1.159.0, admin-sales.js): плитка пульта, страница «Статистика» → «Продажи» и поиск на пульте.
// Правила счёта — на сервере (lib/sales.js), те же, что видит продавец в шторке «Почему снимаете?».

/// Почему снимают объявления: ключ сервера, подписи и цвет доли.
private enum SalesReason: String, CaseIterable {
    case here, elsewhere, keep, pause, other
    var title: String { ["Продано на Торгане", "Продано в другом месте", "Больше не продают", "Сняли на время", "Другая причина"][index] }
    var short: String { ["на Торгане", "в другом месте", "передумали", "на время", "другое"][index] }
    var color: Color { [Color(hex: 0x2E9A5F), T.accentFill, Color(hex: 0xE0A33A), Color(hex: 0x5BA7C9), Color(hex: 0x9A8AE0)][index] }
    private var index: Int { Self.allCases.firstIndex(of: self) ?? 0 }
    static func parts(_ r: JSONValue?) -> [(reason: SalesReason, n: Int)] { allCases.map { ($0, r?[$0.rawValue].n ?? 0) }.filter { $0.n > 0 } }
}

/// Полоса долей.
private struct SalesSplit: View {
    let parts: [(reason: SalesReason, n: Int)]
    var height: CGFloat = 14
    var body: some View {
        let sum = Double(max(1, parts.reduce(0) { $0 + $1.n })), gap = 4.0
        GeometryReader { g in
            let free = g.size.width - gap * Double(max(0, parts.count - 1))
            HStack(spacing: gap) {
                ForEach(parts, id: \.reason) { p in RoundedRectangle(cornerRadius: height / 2, style: .continuous).fill(p.reason.color).frame(width: max(8, free * Double(p.n) / sum)) }
            }
        }
        .frame(height: height).clipped().accessibilityHidden(true)
    }
}

struct AdminSalesTile: View {
    let s: JSONValue
    @EnvironmentObject private var nav: Nav
    var body: some View {
        let parts = SalesReason.parts(s["reasons"]), n = s["total"].n, sure = s["confirmed"].n
        Button { nav.push(.admin(.stats("sales"))) } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 9) {
                    SoftIcon(icon: "bag.fill", tone: .mint, size: 34)
                    Text("Продажи").font(.on(15.5, .bold)).foregroundStyle(T.text)
                    Spacer(minLength: 0)
                    Text("за 30 дней").font(.on(13.5)).foregroundStyle(T.muted)
                }
                if n == 0 && parts.isEmpty { TileNote(text: "Продаж пока не было") }
                else {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(Fmt.number(n)).font(.on(38, .heavy)).foregroundStyle(T.text)
                        Text(note(sure))
                            .font(.on(13.5)).foregroundStyle(T.muted).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    }
                    if !parts.isEmpty {
                        SalesSplit(parts: parts)
                        FlowLayout(spacing: 12) {
                            ForEach(parts, id: \.reason) { p in
                                HStack(spacing: 6) { Circle().fill(p.reason.color).frame(width: 9, height: 9); Text("\(p.reason.short) \(Fmt.number(p.n))").font(.on(13.5, .semibold)).foregroundStyle(T.muted) }
                            }
                        }
                    }
                }
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading).tileBack()
        }
        .buttonStyle(PressStyle())
    }

    private func note(_ sure: Int) -> String {
        if sure == 0 { return "на Торгане" }
        let who = Fmt.plural(sure, "подтвердил покупатель", "подтвердили покупатели", "подтвердили покупатели")
        return "на Торгане, \(Fmt.number(sure)) \(who)"
    }
}

/// «Статистика» → «Продажи».
struct AdminSalesView: View {
    @EnvironmentObject private var nav: Nav
    /// Почему продажа не засчитана — словами для модератора.
    private static let off = [("young", "Висело меньше 48 часов"), ("nobody", "Никто не переписывался в чате"), ("again", "То же объявление продано повторно"), ("net", "Продавец и покупатель из одной сети"),
                              ("limit", "Больше 3 в день или 10 в месяц"), ("denied", "Покупатель ответил, что сделки не было"), ("held", "Продавцу засчитываем только подтверждённые"), ("dropped", "Снял модератор")]

    var body: some View {
        AdminPage(title: "Продажи", load: { try await API.shared.get("/api/admin/sales") }) { d, _ in
            AdminTabRows(items: AdminStatsView.tabs, current: "sales") { k in nav.replaceTop(.admin(.stats(k))) }
            let parts = SalesReason.parts(d["reasons"]), sum = parts.reduce(0) { $0 + $1.n }, total = d["total"].n, sure = d["confirmed"].n, days = d["median"].double.map { Int($0) }
            Text("За 30 дней").font(.on(14)).foregroundStyle(T.muted)
            TileRow {
                number(Fmt.number(total), Fmt.plural(total, "продажа на Торгане", "продажи на Торгане", "продаж на Торгане"))
                number(Fmt.number(sure), Fmt.plural(sure, "подтвердил покупатель", "подтвердили покупатели", "подтвердили покупатели"))
            }
            TileRow {
                number(days.map { Fmt.number($0) } ?? "—", days.map { "\(Fmt.plural($0, "день", "дня", "дней")) обычно до продажи" } ?? "дней до продажи")
                number(sum > 0 ? "\(percent(d["reasons"]?["here"].n ?? 0, sum))%" : "—", "снятых объявлений проданы у нас")
            }
            AdminPanel(title: "Почему снимают") {
                if sum == 0 { Text("За 30 дней никто не снимал объявления.").font(.on(14)).foregroundStyle(T.muted) }
                else {
                    SalesSplit(parts: parts, height: 18)
                    ForEach(parts, id: \.reason) { p in
                        HStack(spacing: 11) {
                            Circle().fill(p.reason.color).frame(width: 10, height: 10)
                            Text(p.reason.title).font(.on(15.5, .semibold)).foregroundStyle(T.text)
                            Spacer(minLength: 0)
                            Text(Fmt.number(p.n)).font(.on(14.5)).foregroundStyle(T.muted)
                            Text("\(percent(p.n, sum))%").font(.on(15.5, .heavy)).foregroundStyle(T.text).frame(minWidth: 46, alignment: .trailing)
                        }
                        .padding(.vertical, 5)
                    }
                }
            }
            weeks(d["weeks"].arr)
            let off = Self.off.filter { d["off"]?[$0.0].n ?? 0 > 0 }
            if !off.isEmpty {
                AdminPanel(title: "Не пошли в счёт") {
                    ForEach(off, id: \.0) { k, t in
                        HStack { Text(t).font(.on(15.5, .semibold)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true); Spacer(minLength: 8); Text("\(d["off"]?[k].n ?? 0)").font(.on(15.5, .heavy)).foregroundStyle(T.text) }
                    }
                }
            }
            let texts = d["texts"].arr
            if !texts.isEmpty {
                AdminPanel(title: "Другие причины") {
                    ForEach(texts.indices, id: \.self) { i in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(texts[i]["text"].s).font(.on(15.5, .semibold)).foregroundStyle(T.text)
                            Text("\(texts[i]["title"].s), \(Fmt.day(texts[i]["at"].double))").font(.on(13.5)).foregroundStyle(T.muted)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func percent(_ n: Int, _ sum: Int) -> Int { Int((Double(n) / Double(max(1, sum)) * 100).rounded()) }

    private func number(_ n: String, _ t: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(n).font(.on(32, .heavy)).foregroundStyle(T.text)
            Text(t).font(.on(14, .semibold)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
        }
        .padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).tileBack()
    }

    private func weeks(_ w: [JSONValue]) -> some View {
        let top = Double(max(1, w.map { $0["n"].n }.max() ?? 1))
        return AdminPanel(title: "По неделям") {
            HStack(alignment: .bottom, spacing: 12) {
                ForEach(w.indices, id: \.self) { i in
                    VStack(spacing: 6) {
                        Text("\(w[i]["n"].n)").font(.on(16, .heavy)).foregroundStyle(T.text)
                        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(i == w.count - 1 ? T.accentFill : Soft.bar).frame(height: max(6, 96 * Double(w[i]["n"].n) / top))
                        Text("с \(TileTime.day(w[i]["from"].double ?? 0))").font(.on(13)).foregroundStyle(T.muted).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity).accessibilityElement(children: .combine)
                }
            }
            .frame(minHeight: 140, alignment: .bottom)
        }
    }
}

// MARK: - Поиск на пульте

/// Одна строка: человек (имя, почта, телефон, №), объявление (название, №), вопрос в поддержку (№ от 1001).
struct AdminSearch: View {
    @EnvironmentObject private var nav: Nav
    @State private var q = ""
    @State private var found: JSONValue?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 11) {
                Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .semibold)).foregroundStyle(T.muted)
                TextField("Поиск по Торгане", text: $q, prompt: Text("Номер, имя, телефон, объявление").foregroundStyle(T.muted)).font(.on(16)).focused($focused).submitLabel(.search).autocorrectionDisabled().textInputAutocapitalization(.never)
                if !q.isEmpty { Button { q = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 17)).foregroundStyle(T.faint).frame(width: 32, height: 44) }.buttonStyle(.plain).accessibilityLabel("Очистить") }
            }
            .padding(.leading, 18).padding(.trailing, q.isEmpty ? 18 : 10).frame(height: 52)
            .tileBack()
            .overlay { if focused { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(T.accent, lineWidth: 2) } }
            if let found { results(found) }
        }
        .task(id: q) {
            let s = q.trimmingCharacters(in: .whitespaces)
            guard s.count >= 2 || s.first?.isNumber == true else { found = nil; return }
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            do { let r: JSONValue = try await API.shared.get("/api/admin/search", query: ["q": s]); if !Task.isCancelled { found = r } }
            catch { if !error.isCancellation { AppState.shared.fail(error) } }
        }
        #if DEBUG
        .task { if UserDefaults.standard.string(forKey: "sheet") == "find" { q = "вело" } }   // снимок CI
        #endif
    }

    @ViewBuilder private func results(_ d: JSONValue) -> some View {
        let threads = d["threads"].arr, users = d["users"].arr, listings = d["listings"].arr
        VStack(spacing: 0) {
            if threads.isEmpty && users.isEmpty && listings.isEmpty {
                Text("Ничего не нашли").font(.on(15)).foregroundStyle(T.muted).frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            }
            ForEach(threads.indices, id: \.self) { i in
                let x = threads[i]
                row("Поддержка № \(x["no"].n)", x["name"].s.isEmpty ? "Гость" : x["name"].s, go: .admin(.supportThread(x["id"].n))) { SoftIcon(icon: "bubble.left.fill", tone: .lav, size: 44) }
            }
            ForEach(users.indices, id: \.self) { i in
                let x = users[i], n = x["active"].n
                row(x["name"].s, "№ \(x["id"].n), \(x["blocked"].b ? "заблокирован" : "\(n) \(Fmt.plural(n, "объявление", "объявления", "объявлений"))")", go: .admin(.user(x["id"].n))) { Avatar(name: x["name"].s, url: x["avatar"]?.string, size: 44).accessibilityHidden(true) }
            }
            ForEach(listings.indices, id: \.self) { i in
                let x = listings[i]
                row(x["title"].s, "№ \(x["id"].n), \(Fmt.price(x["price"]?.int, unit: x["priceUnit"]?.string)), \(AdminStatus.label(x["status"].s, final: x["rejectFinal"].b).lowercased())", go: .admin(.listing(x["id"].n))) {
                    if let u = API.shared.media(x["photo"].s) { RemoteImage(url: u).frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous)) } else { SoftIcon(icon: "tag.fill", tone: .blue, size: 44) }
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 6).tileBack()
    }

    private func row<F: View>(_ title: String, _ sub: String, go: Route, @ViewBuilder face: () -> F) -> some View {
        Button { focused = false; nav.push(go) } label: {
            HStack(spacing: 13) {
                face()
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.on(16, .bold)).foregroundStyle(T.text).lineLimit(1)
                    Text(sub).font(.on(13.5)).foregroundStyle(T.muted).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.faint)
            }
            .frame(minHeight: 60).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

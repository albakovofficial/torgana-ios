import SwiftUI

// Сделка в переписке — как на сайте (reputation.js, dealBar): «Сделка состоялась? Да / Нет», ожидание второй стороны,
// «Что понравилось?» после подтверждения обеими сторонами и «Что-то пошло не так» — жалоба модератору.
// Push «Сделка состоялась?» открывает эту переписку — здесь и отвечают, без перехода на сайт.

struct DealState: Codable, Hashable {
    struct Issue: Codable, Hashable { let status: String }
    let role: String?
    let mine: String?           // "yes" | "no" | ""
    let other: Bool?            // вторая сторона уже подтвердила
    let confirmed: Bool?
    let ready: Bool?            // переписка достаточная, чтобы спрашивать
    /// 21.12: покупателю после сделки — «Оцените продавца» (ReviewFormSheet).
    let review: ReviewState?
    let reasons: [String]?
    let issue: Issue?
    let canIssue: Bool?
    /// 1.77.0: продавцу — варианты с остатком: отметить проданный (после сделки — минус штука).
    let stock: [StockChoice]?
    /// Сделка подтверждена — какой эффект показать обоим (сайт 1.140.0).
    var fx: String? = nil
    var doneAt: Double? = nil
}
struct StockChoice: Codable, Hashable { let color: String; let size: String; let label: String; let qty: Int }
struct DealResult: Codable { let deal: DealState? }

struct DealBar: View {
    let deal: DealState
    let conversationId: Int
    let seller: Person?
    let send: (String, [String: JSONValue]) async -> Bool   // действие и тело запроса; true — получилось
    let reload: () async -> Void
    @State private var reviewOpen = false
    @State private var issueOpen = false
    @State private var stockOpen = false       // 1.77.0: «Что продали?» — продавцу, у которого есть остатки
    @State private var busy = false

    private var otherName: String { deal.role == "buyer" ? "продавец" : "покупатель" }
    private var issueText: String? {
        guard let s = deal.issue?.status else { return nil }
        return ["open": "Жалоба у модератора", "confirmed": "Жалоба подтверждена", "dismissed": "Жалоба не подтвердилась"][s]
    }
    private var canProblem: Bool { deal.canIssue == true && deal.issue == nil }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 0)   // чтобы окно отзыва и onAppear жили и без полосы
            if let content = content { content.padding(.horizontal, 12).padding(.top, 8) }
        }
        .sheet(isPresented: $reviewOpen) {
            if let rv = deal.review { ReviewFormSheet(conversationId: conversationId, state: rv, seller: seller) { Task { await reload() } } }
        }
        .onAppear {
            // Нажали «Оценить» в баннере ленты — форма открывается сразу.
            if ReviewAskBanner.openFor == conversationId, deal.review?.can == true { ReviewAskBanner.openFor = nil; reviewOpen = true }
            if UserDefaults.standard.bool(forKey: "review"), deal.review?.can == true { reviewOpen = true }   // снимки CI: «-review YES»
        }
    }

    private static let reviewStatus = ["pending": "Отзыв на проверке", "ok": "Ваш отзыв опубликован", "rejected": "Отзыв не прошёл проверку"]

    private var content: AnyView? {
        // 21.12: после сделки покупатель оценивает продавца; оставленный отзыв — строкой со статусом.
        if deal.confirmed == true, let rv = deal.review {
            if let m = rv.mine {
                return AnyView(slim {
                    StarsRow(value: Double(m.stars), size: 12)
                    Text(Self.reviewStatus[m.status] ?? "").font(.on(13.5, .semibold)).foregroundStyle(m.status == "rejected" ? T.danger : T.text2).lineLimit(1)
                    Spacer(minLength: 4)
                    if rv.can { Button(m.status == "rejected" ? "Исправить" : "Изменить") { reviewOpen = true }.font(.on(13.5, .bold)).foregroundStyle(T.accent).buttonStyle(.plain) }
                })
            }
            if rv.can {
                return AnyView(card {
                    Label("Сделка состоялась. Оцените продавца", systemImage: "checkmark").font(.on(15, .bold)).foregroundStyle(T.text)
                    HStack(spacing: 10) {
                        Button { reviewOpen = true } label: { Label("Оценить", systemImage: "star.fill") }
                            .buttonStyle(TButton(kind: .accent, height: 38, full: false))
                        footer
                    }
                })
            }
        }
        if deal.confirmed == true || deal.ready != true || deal.mine == "no" {
            return issueText != nil || (canProblem && (deal.confirmed == true || deal.mine == "no")) ? AnyView(slim { footer }) : nil
        }
        if deal.mine == "yes" {
            return AnyView(slim {
                Label("Ждём, когда подтвердит \(otherName)", systemImage: "clock").font(.on(14, .medium)).foregroundStyle(T.muted)
                Spacer(minLength: 4)
                footer
            })
        }
        return AnyView(card {
            (Text("Сделка состоялась?").font(.on(15, .bold)).foregroundColor(T.text)
             + Text(deal.other == true ? "  \(otherName.capitalized) уже подтвердил" : "").font(.on(13)).foregroundColor(T.muted))
            HStack(spacing: 8) {
                Button("Да") {
                    if let stock = deal.stock, !stock.isEmpty { stockOpen = true } else { confirm(nil) }
                }
                .buttonStyle(TButton(kind: .dark, height: 38, full: false)).disabled(busy)
                .confirmationDialog("Что продали?", isPresented: $stockOpen, titleVisibility: .visible) {
                    ForEach(deal.stock ?? [], id: \.self) { x in Button("\(x.label) · \(x.qty) шт.") { confirm(x) } }
                    Button("Не отмечать") { confirm(nil) }
                    Button("Отмена", role: .cancel) {}
                } message: {
                    Text("После сделки этого варианта станет на одну штуку меньше")
                }
                Button("Нет") { act("deal", ["answer": .string("no")], ok: "Хорошо, не засчитываем") }.buttonStyle(TButton(kind: .soft, height: 38, full: false)).disabled(busy)
                footer
            }
        })
    }

    @ViewBuilder private var footer: some View {
        if let t = issueText {
            Label(t, systemImage: "exclamationmark.triangle").font(.on(13, .medium)).foregroundStyle(T.muted)
        } else if canProblem {
            Button("Что-то пошло не так") { issueOpen = true }.font(.on(13.5, .semibold)).foregroundStyle(T.muted).buttonStyle(QuietStyle())
                .sheet(isPresented: $issueOpen) {
                    IssueSheet(reasons: deal.reasons ?? []) { reason, text in
                        await send("issue", ["reason": .string(reason), "text": .string(text)])
                    }
                }
        }
    }

    /// «Сделка состоялась»: продавец с остатками — с проданным вариантом.
    private func confirm(_ sold: StockChoice?) {
        var body: [String: JSONValue] = ["answer": .string("yes")]
        if let sold { body["variant"] = .object(["color": .string(sold.color), "size": .string(sold.size)]) }
        act("deal", body, ok: "Отметили — ждём вторую сторону")
    }

    private func act(_ what: String, _ body: [String: JSONValue], ok: String) {
        busy = true
        Task {
            if await send(what, body) { AppState.shared.show(ok) }
            busy = false
        }
    }

    private func card<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10, content: c)
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.accentSoft))
    }
    private func slim<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        HStack(spacing: 10, content: c).padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.sunken))
    }
}

private struct IssueSheet: View {
    let reasons: [String]
    let send: (String, String) async -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var reason = ""
    @State private var text = ""
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Что случилось?").font(.on(22, .heavy)).foregroundStyle(T.text)
            Text("Увидит только модератор. Вторая сторона сможет объясниться.").font(.on(14)).foregroundStyle(T.muted)
            VStack(spacing: 8) {
                ForEach(reasons, id: \.self) { r in
                    Button { reason = r } label: {
                        HStack {
                            Text(r).font(.on(15, .medium)).foregroundStyle(T.text)
                            Spacer()
                            Image(systemName: reason == r ? "largecircle.fill.circle" : "circle").foregroundStyle(reason == r ? T.accent : T.faint)
                        }
                        .padding(.horizontal, 14).frame(height: 46)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.sunken))
                    }
                    .buttonStyle(.plain)
                }
            }
            TextField("Подробности — по желанию", text: $text, axis: .vertical).lineLimit(3...5)
                .font(.on(15)).padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.sunken))
            Button("Отправить модератору") {
                busy = true
                Task { if await send(reason, String(text.prefix(500))) { AppState.shared.show("Отправлено модератору"); dismiss() }; busy = false }
            }
            .buttonStyle(TButton(kind: .dark)).disabled(reason.isEmpty || busy)
            Spacer(minLength: 0)
        }
        .padding(20)
        .presentationDetents([.large])
        .onAppear { reason = reasons.first ?? "" }
    }
}

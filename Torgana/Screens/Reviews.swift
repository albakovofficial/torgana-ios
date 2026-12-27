import SwiftUI

// 21.12 (решение владельца): отзывы о продавце вместо уровней репутации — как на сайте (reviews.js, lib/reviews.js).
// Только о продавце, не о товаре; оставляет покупатель после сделки; текст и ответ продавца проверяет модератор;
// средняя оценка видна с трёх отзывов. Здесь — модели, звёзды, строка оценки, сводка и список отзывов.

/// Оценка продавца: avg — с трёх отзывов (иначе nil), n — сколько отзывов.
struct Rating: Codable, Hashable { let avg: Double?; let n: Int }

struct ReviewSummary: Decodable {
    let avg: Double?
    let n: Int
    let dist: [Int]          // сколько отзывов на 1…5 звёзд
    let tags: [TagCount]
    let withText: Int
    let low: Int
}

struct ReviewItem: Decodable, Identifiable {
    struct Reply: Decodable { let text: String; let at: Double? }
    struct MyReply: Decodable { let text: String; let status: String; let reason: String? }
    struct Author: Decodable { let id: Int; let name: String; let avatar: String?; var style: PersonStyle? = nil }
    let id: Int
    let stars: Int
    let tags: [String]
    let text: String
    let at: Double?
    let author: Author
    let reply: Reply?
    /// Своя страница: мой ответ (на проверке или отклонён) и можно ли ответить.
    let myReply: MyReply?
    let canReply: Bool?
}

struct ReviewsResponse: Decodable { let summary: ReviewSummary; let items: [ReviewItem]; let more: Bool? }
struct MyReviewsResponse: Decodable {
    struct Reset: Decodable { let until: Double; let note: String }
    let summary: ReviewSummary
    let items: [ReviewItem]
    let reset: Reset?
}

/// В чате: можно ли оставить или изменить отзыв и какой уже есть (deal.review сервера; только покупателю).
struct ReviewState: Codable, Hashable {
    struct Mine: Codable, Hashable { let id: Int; let stars: Int; let tags: [String]; let text: String; let status: String; let reason: String? }
    let can: Bool
    let until: Double?
    let tagsGood: [String]
    let tagsBad: [String]
    let words: [String]
    let mine: Mine?
}

enum Stars {
    static let gold = Color.dyn(0xE2A33B, 0xF0B44C)
    static let off = Color.dyn(0xD5D9E0, 0x4A4C53)
    static func avg(_ x: Double) -> String { String(format: "%.1f", x).replacingOccurrences(of: ".", with: ",") }
    static func count(_ n: Int) -> String { "\(n) \(Fmt.plural(n, "отзыв", "отзыва", "отзывов"))" }
    /// Причины отказа модератора (отзыв и ответ продавца).
    static let rejectReasons = ["Телефон или ссылка в тексте", "Оскорбления", "Отзыв о товаре, а не о продавце", "Не относится к сделке"]
}

/// Пять звёзд: on — сколько закрашено.
struct StarsRow: View {
    let value: Double
    var size: CGFloat = 14
    var body: some View {
        HStack(spacing: size * 0.12) {
            ForEach(1...5, id: \.self) { i in
                Image(systemName: "star.fill").font(.system(size: size, weight: .semibold))
                    .foregroundStyle(Double(i) <= value.rounded() ? Stars.gold : Stars.off)
            }
        }
        .accessibilityElement().accessibilityLabel("\(Stars.avg(value)) из 5")
    }
}

/// Строка под именем: «★ 4,9 · 12 отзывов»; до трёх отзывов — «2 отзыва»; без отзывов — пусто или «Пока без отзывов».
struct RatingLine: View {
    let rating: Rating?
    var size: CGFloat = 13.5
    var empty = false
    var body: some View {
        if let r = rating, let avg = r.avg {
            HStack(spacing: 4) {
                Image(systemName: "star.fill").font(.system(size: size - 2, weight: .semibold)).foregroundStyle(Stars.gold)
                Text(Stars.avg(avg)).font(.on(size, .heavy)).foregroundStyle(T.text)
                Text("· \(Stars.count(r.n))").font(.on(size)).foregroundStyle(T.muted)
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
        } else if let r = rating, r.n > 0 {
            Text(Stars.count(r.n)).font(.on(size)).foregroundStyle(T.muted).lineLimit(1)
        } else if empty {
            Text("Пока без отзывов").font(.on(size)).foregroundStyle(T.muted).lineLimit(1)
        }
    }
}

/// Сводка продавца: оценка крупно, звёзды, «12 отзывов · 31 сделка», частые метки, подтверждённые жалобы.
/// onAll — кнопка «Отзывы о продавце» (объявление, карточка собеседника).
struct RatingCard: View {
    let rep: SellerFacts?
    var onAll: (() -> Void)? = nil

    var body: some View {
        let r = rep?.rating ?? Rating(avg: nil, n: 0)
        let deals = (rep?.deals ?? 0) > 0 ? " · \(rep?.deals ?? 0) \(Fmt.plural(rep?.deals ?? 0, "сделка", "сделки", "сделок"))" : ""
        VStack(alignment: .leading, spacing: 12) {
            if let avg = r.avg {
                HStack(spacing: 12) {
                    Text(Stars.avg(avg)).font(.on(34, .heavy)).foregroundStyle(T.text)
                    VStack(alignment: .leading, spacing: 3) {
                        StarsRow(value: avg, size: 15)
                        Text(Stars.count(r.n) + deals).font(.on(13)).foregroundStyle(T.muted)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.n > 0 ? Stars.count(r.n) : "Пока без отзывов").font(.on(16, .bold)).foregroundStyle(T.text)
                    Text((r.n > 0 ? "Оценка появится с трёх отзывов" : "Отзыв оставляет покупатель после сделки") + deals)
                        .font(.on(13)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                }
            }
            if let tags = rep?.tags, !tags.isEmpty { TagCounts(tags: Array(tags.prefix(3))) }
            if let c = rep?.complaints, c > 0 {
                Label("\(c) \(Fmt.plural(c, "подтверждённая жалоба", "подтверждённые жалобы", "подтверждённых жалоб")) за год", systemImage: "exclamationmark.triangle")
                    .font(.on(13.5, .medium)).foregroundStyle(T.danger)
            }
            if let onAll, r.n > 0 {
                Button(action: onAll) {
                    HStack(spacing: 6) {
                        Text("Отзывы о продавце · \(r.n)")
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold))
                    }
                }
                .buttonStyle(TButton(kind: .soft, height: 44))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Частые метки с числом: «Всё как на фото 9».
struct TagCounts: View {
    let tags: [TagCount]
    var body: some View {
        FlowLayout(spacing: 7) {
            ForEach(tags, id: \.tag) { t in
                (Text(t.tag + "  ").foregroundColor(T.text2) + Text("\(t.n)").fontWeight(.bold).foregroundColor(T.muted))
                    .font(.on(13, .semibold))
                    .padding(.horizontal, 11).frame(height: 30)
                    .background(Capsule().fill(T.sunken))
            }
        }
    }
}

/// Вкладка «Отзывы»: сводка с полосками, фильтры «Все / С текстом / 4 и ниже», список. mine — своя страница
/// (можно ответить на отзыв один раз, ответ проверяет модератор).
struct ReviewsPanel: View {
    let userId: Int
    var mine = false
    @State private var summary: ReviewSummary?
    @State private var items: [ReviewItem] = []
    @State private var more = false
    @State private var reset: MyReviewsResponse.Reset?
    @State private var filter = ""
    @State private var error: String?
    @State private var replyTo: ReviewItem?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let s = summary {
                if let reset {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Оценка скрыта до \(Fmt.day(reset.until))", systemImage: "exclamationmark.triangle.fill").font(.on(15, .bold)).foregroundStyle(T.danger)
                        Text(reset.note).font(.on(14)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                        Text("Видите только вы. Покупатели видят «Пока без отзывов».").font(.on(13)).foregroundStyle(T.muted)
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.dangerSoft))
                }
                SummaryBox(s: s)
                if s.n > 0 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            chip("", "Все", s.n); chip("text", "С текстом", s.withText); chip("low", "4 и ниже", s.low)
                        }
                        .padding(.vertical, 6).padding(.horizontal, 2)
                    }
                }
                if items.isEmpty {
                    EmptyState(icon: "star", title: s.n > 0 ? "Таких отзывов нет" : "Пока без отзывов",
                               text: mine ? "Отзыв оставляет покупатель после сделки, подтверждённой в чате вами обоими." : "Отзывы оставляют покупатели после сделки в чате Торганы.")
                } else {
                    ForEach(items) { r in ReviewRow(r: r, mine: mine) { replyTo = r } }
                }
                if more {
                    Button("Показать ещё") { Task { await load(append: true) } }.buttonStyle(TButton(kind: .soft, height: 46))
                }
                ReviewsHowLink()
            } else if let error {
                LoadFailed(error: error) { await load() }
            } else {
                LoadingView()
            }
        }
        .task(id: filter) { await load() }
        .sheet(item: $replyTo) { r in
            TextAskSheet(title: "Ответ на отзыв", text: "Ответ увидят все в вашем профиле. Ответить можно один раз — после проверки модератором.", placeholder: "Например: спасибо за покупку!", min: 2, limit: 600) { text in
                _ = try await API.shared.post("/api/reviews/\(r.id)/reply", ["text": text], as: JSONValue.self)
                AppState.shared.show("Ответ отправлен на проверку")
                await load()
            }
        }
    }

    private func chip(_ key: String, _ title: String, _ n: Int) -> some View {
        let on = filter == key
        return Button { filter = key; Haptic.select() } label: {
            HStack(spacing: 6) {
                Text(title).font(.on(14, .semibold))
                Text("\(n)").font(.on(13, .bold)).foregroundStyle(on ? .white.opacity(0.8) : T.muted)
            }
            .foregroundStyle(on ? .white : T.text)
            .padding(.horizontal, 14).frame(height: 36)
            .background(Capsule().fill(on ? AnyShapeStyle(T.accentRaised) : AnyShapeStyle(T.raisedSm)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func load(append: Bool = false) async {
        do {
            if mine {
                let d: MyReviewsResponse = try await API.shared.get("/api/my/reviews")
                summary = d.summary; reset = d.reset; more = false
                items = d.items.filter { filter.isEmpty || (filter == "text" ? !$0.text.isEmpty : $0.stars <= 4) }
            } else {
                let d: ReviewsResponse = try await API.shared.get("/api/users/\(userId)/reviews", query: ["f": filter, "offset": append ? "\(items.count)" : "0"])
                summary = d.summary; items = append ? items + d.items : d.items; more = d.more == true
            }
            error = nil
        } catch is CancellationError {} catch { if summary == nil { self.error = error.userMessage() } }
    }
}

/// Сводка: оценка крупно и полоски «сколько каких звёзд», частые метки.
private struct SummaryBox: View {
    let s: ReviewSummary
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 18) {
                VStack(spacing: 5) {
                    Text(s.avg.map(Stars.avg) ?? "—").font(.on(44, .heavy)).foregroundStyle(T.text)
                    StarsRow(value: s.avg ?? 0, size: 12)
                    Text(s.n > 0 ? Stars.count(s.n) : "Пока без отзывов").font(.on(12)).foregroundStyle(T.muted).lineLimit(1).minimumScaleFactor(0.8)
                }
                .frame(width: 96)
                VStack(spacing: 6) {
                    ForEach([5, 4, 3, 2, 1], id: \.self) { k in
                        let n = s.dist.indices.contains(k - 1) ? s.dist[k - 1] : 0
                        HStack(spacing: 8) {
                            Text("\(k)").font(.on(12)).foregroundStyle(T.muted).frame(width: 10)
                            GeometryReader { g in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(T.sunken)
                                    Capsule().fill(Stars.gold).frame(width: s.n > 0 ? g.size.width * CGFloat(n) / CGFloat(s.n) : 0)
                                }
                            }
                            .frame(height: 8)
                            Text("\(n)").font(.on(12)).foregroundStyle(T.muted).frame(width: 22, alignment: .trailing).monospacedDigit()
                        }
                    }
                }
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raised))
            if s.avg == nil && s.n > 0 { Text("Средняя оценка появится с трёх отзывов.").font(.on(13.5)).foregroundStyle(T.muted) }
            if !s.tags.isEmpty { TagCounts(tags: s.tags) }
        }
    }
}

/// Отзыв: кто, когда, звёзды, текст, метки, ответ продавца (на своей странице — и статус своего ответа).
struct ReviewRow: View {
    let r: ReviewItem
    var mine = false
    var reply: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Avatar(name: r.author.name, url: r.author.avatar, size: 36, style: r.author.style).padding(r.author.style?.frameId == nil ? 0 : 8)
                VStack(alignment: .leading, spacing: 1) {
                    ShinyName(text: r.author.name, id: r.author.style?.nameId, size: 15, weight: .bold)
                    Text(Fmt.day(r.at)).font(.on(12.5)).foregroundStyle(T.faint)
                }
                Spacer(minLength: 6)
                StarsRow(value: Double(r.stars), size: 13)
            }
            if !r.text.isEmpty { Text(r.text).font(.on(15)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true) }
            if !r.tags.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(r.tags, id: \.self) { t in
                        Text(t).font(.on(12.5, .semibold)).foregroundStyle(T.muted).padding(.horizontal, 10).frame(height: 26).background(Capsule().fill(T.sunken))
                    }
                }
            }
            if let rep = r.reply {
                answer("Ответ продавца", rep.text, T.text)
            } else if mine, let my = r.myReply {
                answer(my.status == "rejected" ? "Ответ не прошёл проверку: \(my.reason ?? "")" : "Ваш ответ на проверке", my.text, my.status == "rejected" ? T.danger : T.muted)
            }
            if mine && r.canReply == true {
                Button(action: reply) { Label("Ответить", systemImage: "arrowshape.turn.up.left") }
                    .font(.on(14, .bold)).foregroundStyle(T.accent).buttonStyle(.plain)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raised))
    }

    private func answer(_ title: String, _ text: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.on(13, .bold)).foregroundStyle(tint)
            Text(text).font(.on(14)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 13).padding(.vertical, 11).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.sunken))
    }
}

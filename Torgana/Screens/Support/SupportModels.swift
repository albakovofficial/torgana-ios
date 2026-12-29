import SwiftUI

// Поддержка (29.12, решение владельца): у каждого вопроса свой чат и номер; закрытый лежит в архиве, новый начинается
// с чистого листа. Состояния считает сервер (lib/support-life.js сайта).

/// К чему приложен вопрос: объявление (l12), продавец (u5).
struct SupportAbout: Codable, Hashable {
    let ref: String
    let kind: String
    let title: String
    let sub: String?
    let photo: String?
    let url: String?
}

struct SupportQuestion: Codable, Hashable, Identifiable {
    let id: Int
    /// Номер для человека и модератора: один навсегда.
    let no: Int
    let name: String          // «Вопрос», «Идея» или «Сообщение» (модератор написал первым)
    let state: String         // waiting, work, answered, closed
    let closesAt: Double?
    let closedAt: Double?
    let why: String?          // quiet — сам, user — «Помогло», staff — модератор
    let about: SupportAbout?
    let text: String?
    let unread: Int?

    var closed: Bool { state == "closed" }
    var title: String { "\(name) № \(no)" }
    /// Состояние словом. «Разбираемся» у модератора для человека — тоже «Открыт».
    static func word(_ state: String) -> String { state == "closed" ? "Закрыт" : state == "answered" ? "Есть ответ" : "Открыт" }
    /// Почему закрыт — словами.
    var reason: String {
        switch why {
        case "quiet": "3 дня не было сообщений."
        case "user": "Рады, что помогли!"
        default: "Мы отметили его решённым."
        }
    }
}

struct SupportQuestions: Decodable { let items: [SupportQuestion] }
struct SupportHint: Decodable, Equatable { let faq: [[String]]; let topic: String?; let about: SupportAbout? }
/// Ответ на «Помогло?»: вопрос закрыт или снова у модератора.
struct SupportRated: Decodable { let question: SupportQuestion }

/// Состояние словом и цветом: «Открыт», «Есть ответ», «Закрыт».
struct SupportChip: View {
    let state: String
    private var tone: Color { state == "closed" ? T.surface2 : state == "answered" ? Color(hex: 0x1C8A49) : T.accentFill }

    var body: some View {
        Text(SupportQuestion.word(state)).font(.on(13.5, .bold)).foregroundStyle(state == "closed" ? T.text2 : .white)
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 11).frame(height: 26).background(Capsule().fill(tone))
    }
}

/// Вопросы человека — для кнопки «Архив» и списка.
@MainActor
final class SupportStore: ObservableObject {
    static let shared = SupportStore()
    @Published private(set) var items: [SupportQuestion] = []
    private var owner: Int?

    var open: [SupportQuestion] { items.filter { !$0.closed } }
    var closed: [SupportQuestion] { items.filter(\.closed) }

    @discardableResult
    func load() async throws -> [SupportQuestion] {
        let who = AppState.shared.session
        if who != owner { items = []; owner = who }
        let r: SupportQuestions = try await API.shared.get("/api/support/questions")
        if r.items != items { items = r.items }
        return r.items
    }
}

extension AppConfig {
    /// Частые вопросы. Про цену размещения и платные услуги в приложении не говорим — оплаты в нём нет.
    var faq: [[String]] {
        (supportFaq ?? []).filter { $0.count == 2 && Self.shown($0) }
    }
    static func shown(_ pair: [String]) -> Bool {
        let s = pair.joined(separator: " ").lowercased()
        return !s.contains("тариф") && !s.contains("сколько стоит")
    }
}

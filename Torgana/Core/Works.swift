import Foundation

// Портфолио «Работы» (сайт 1.147.0, lib/works.js): примеры работ у тех, кто оказывает услуги.

/// Карточка работы. status, note, hidden и pinned — только автору.
struct WorkCard: Codable, Hashable, Identifiable {
    let id: Int
    let title: String
    let kind: String
    let photo: String?
    var before: String? = nil
    let photos: Int
    let ba: Bool
    let deal: Bool
    let video: Bool
    var pinned: Bool? = nil
    var status: String? = nil
    var statusText: String? = nil
    var hidden: Bool? = nil
    var note: String? = nil

    var photosText: String { "\(photos) фото" + (ba ? ", до и после" : "") }
}

/// Полка в профиле (total, sections) и примеры в объявлении (count — столько работ этого вида).
struct WorksShelf: Codable, Hashable {
    struct Section: Codable, Hashable { let label: String; let n: Int }
    let total: Int
    var count: Int? = nil
    let items: [WorkCard]
    var sections: [Section]? = nil
}

struct WorksList: Codable { let name: String; let items: [WorkCard] }

/// Работа целиком.
struct Work: Codable, Hashable {
    struct Review: Codable, Hashable { let name: String; let stars: Int?; let text: String? }
    struct File: Codable, Hashable { let file: String; let url: String }
    let id: Int
    let title: String
    let kind: String
    let text: String?
    let sub: String?
    let service: String?
    let days: String?
    let price: Int?
    let done: String?
    let photos: [String]
    let ba: Bool
    let video: String?
    let review: Review?
    var own: Bool? = nil
    var status: String? = nil
    var note: String? = nil
    /// Это ваш заказ: можно ли показать отметку «Заказ на Торгане».
    var askMe: Bool? = nil
    // Правка: имена файлов на сервере и сделка.
    var files: [File]? = nil
    var videoFile: String? = nil
    var dealId: Int? = nil

    /// «Октябрь» или «Октябрь 2025».
    var month: String? { done.flatMap(Work.month) }
    static func month(_ key: String) -> String? {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 2, (1...12).contains(p[1]) else { return nil }
        let name = ["Январь", "Февраль", "Март", "Апрель", "Май", "Июнь", "Июль", "Август", "Сентябрь", "Октябрь", "Ноябрь", "Декабрь"][p[1] - 1]
        return p[0] == Calendar.current.component(.year, from: Date()) ? name : "\(name) \(p[0])"
    }
    /// Последние три года, новые сверху.
    static var months: [String] {
        let c = Calendar.current, now = Date()
        return (0..<36).compactMap { c.date(byAdding: .month, value: -$0, to: now) }.map { String(format: "%04d-%02d", c.component(.year, from: $0), c.component(.month, from: $0)) }
    }
}

struct WorkPage: Codable {
    struct Master: Codable, Hashable { let id: Int; let name: String; let avatar: String?; let status: SellerStatus?; let total: Int }
    var work: Work
    let seller: Master
    let canAsk: Bool
}

/// Своё портфолио: работы, виды услуг из объявлений, сколько можно, сделки, которые ещё не показаны.
struct MyWorks: Codable {
    struct Kind: Codable, Hashable { let sub: String; let service: String; let label: String }
    struct Limits: Codable, Hashable { let works: Int; let photos: Int; let video: Bool; let pins: Int }
    struct Stats: Codable, Hashable { let views: Int; let asks: Int; let deals: Int? }
    struct Deal: Codable, Hashable, Identifiable { let id: Int; let title: String; let name: String }
    let can: Bool
    let kinds: [Kind]
    let limits: Limits
    var items: [WorkCard]
    let stats: Stats?
    var deals: [Deal]? = nil
}

struct WorkEdit: Codable { let work: Work; let deals: [MyWorks.Deal] }

/// В своём профиле: предлагать ли портфолио и сколько работ уже есть.
struct WorksBrief: Codable, Hashable { let can: Bool; let n: Int }

/// Работа, приложенная к сообщению «Хочу так же».
struct ChatWork: Codable, Hashable { let id: Int; let title: String; var photo: String? = nil; var gone: Bool? = nil }

/// На проверке у модератора.
struct AdminWork: Decodable, Identifiable {
    struct Check: Decodable, Hashable { let kind: String?; let text: String }
    struct Who: Decodable { let id: Int; let name: String }
    let id: Int
    let title: String
    let kind: String
    let text: String?
    let days: String?
    let price: Int?
    let done: String?
    let photos: [String]
    let ba: Bool
    let video: String?
    let status: String
    let at: Double?
    let checks: [Check]
    let user: Who
    let dealAsked: Bool?
    let reported: Int?
    let reports: [String]?
}
struct AdminWorksPage: Decodable { let items: [AdminWork] }

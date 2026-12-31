import Foundation

// Ответы сервера для профиля: мои объявления, уведомления, страница продавца.

/// Своё объявление в «Моих объявлениях» — карточка плюс просмотры, причина отклонения, апелляция, очередь проверки.
struct MyListing: Codable, Identifiable, Hashable {
    let id: Int
    let title: String
    let price: Int?
    let priceUnit: String?
    let city: String?
    let photo: String?
    let status: String?          // active, scheduled, pending, rejected, sold, archived
    let createdAt: Double?
    let views: Int?
    let favCount: Int?
    let rejectReason: String?
    /// Отклонено насовсем (сайт 1.82.0): исправить и обжаловать нельзя, только удалить.
    let rejectFinal: Bool?
    let expiresAt: Double?
    /// Запланированное: когда опубликуется (проверено модератором).
    let publishAt: Double?
    let appealAt: Double?
    let appealReply: String?
    /// На проверке: на что похоже («проверяем внимательнее») и сколько ждать.
    let flags: String?
    let review: ReviewEta?
    let promo: MyPromo?
    /// Для шторки «Почему снимаете?» (сайт 1.159.0): услуги не «продаются», продвижение снятием не останавливается.
    var category: String? = nil
    var subcategory: String? = nil
    var boost: BoostRuns? = nil
    /// Цвета и размеры (сайт 1.70.0): «от …», если в наличии разные цены.
    let variants: CardVariants?
    /// Скидка магазина (сайт 1.95.0); ставит и снимает автор с тарифом.
    var sale: Sale?
    /// Автопубликация (сайт 1.139.0): через 30 дней выйдет снова само; renewAt — с какого времени «Опубликовать снова»
    /// ставит новую дату (не чаще раза в 7 дней); updatedAt — когда сняли или продали.
    var autoRenew: Bool? = nil
    var renewAt: Double? = nil
    var updatedAt: Double? = nil
    var priceText: String { VariantText.price(sale?.price ?? price, unit: priceUnit, from: variants?.priceFrom == true) }

    /// Снято само: прошло 30 дней публикации.
    var expired: Bool { status == "archived" && (expiresAt ?? .infinity) <= Date().timeIntervalSince1970 * 1000 }
}

/// Сколько ждать проверки (reviewEta сервера): медиана решений, место в очереди, ночь.
struct ReviewEta: Codable, Hashable {
    let median: Double?
    let place: Int?
    let night: Bool?
}

/// Реклама объявления (блок «Реклама»): статус и до какого времени.
struct MyPromo: Codable, Hashable { let status: String?; let endsAt: Double? }

struct MyListings: Codable { let items: [MyListing] }

struct Notice: Codable, Identifiable, Hashable {
    let id: Int
    let kind: String?
    let title: String
    let body: String?
    let url: String?
    let icon: String?
    let tone: String?
    let at: Double?
    let read: Bool?
    let photo: String?
}

struct NoticeList: Codable { let items: [Notice]; let unread: Int? }

// MARK: - Страница продавца

struct PublicUser: Codable, Hashable {
    let id: Int
    let name: String
    let avatar: String?
    let activeCount: Int?
    /// Сайт 1.159.0: «Продано на Торгане» — плашкой; joinedAt — «На Торгане с …».
    var sales: Sales? = nil
    var joinedAt: Double? = nil
    let rep: SellerFacts?
    let badges: Badges?
    var followers: Int?
    var following: Bool?
    var block: String?
    let shop: PublicShop?
    let demo: Bool?
    /// Только модератору: профиль удалён или скрыт.
    var off: AccountOff? = nil
    var style: PersonStyle? = nil
    var awards: Shelf? = nil
    var docs: UserDocs? = nil
    var status: SellerStatus? = nil
}

struct UserResponse: Codable {
    let user: PublicUser
    /// Разделы витрины магазина (подкатегория или категория и число объявлений) и закреплённые («Магазин Про»).
    let sections: [ShopSection]?
    let pinned: [ListingCard]?
}

struct ShopSection: Codable, Hashable {
    let sub: String?
    let category: String?
    let name: String
    let n: Int
    var key: String { sub.map { "sub:\($0)" } ?? "category:\(category ?? "")" }
}
struct FollowResult: Codable { let following: Bool; let followers: Int? }

import Foundation

// Ответы сервера. Почти все поля необязательные: новое поле на сервере или пропущенное старое не ломает приложение.

struct Category: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let hint: String?
}

struct FieldDef: Codable, Hashable {
    let key: String
    let label: String
    let type: String          // select | number | text
    let options: [String]?
    let unit: String?
    let popular: [String]?
    let req: Bool?
    let placeholder: String?
    let min: Double?
    let max: Double?
    let step: Double?
    /// Модели по маркам (у машин и телефонов); fixed — только из списка марки (машины), иначе — подсказки.
    let suggest: [String: [String]]?
    let fixed: Bool?
    /// Поле, из которого собирается название объявления (сайт 1.71.0: своего названия нет ни в одном разделе).
    let title: Bool?
    /// 1.107.0: не показывать в фильтрах поиска (годы «с — по» у запчастей); номер детали — латиница и цифры.
    var nofilter: Bool? = nil
    var code: Bool? = nil
}

extension FieldDef: Identifiable { var id: String { key } }

struct Subcategory: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let fields: [FieldDef]?
    /// Название собирается из характеристик (сайт 1.71.0 — во всех разделах) — поля «Название» в подаче нет.
    let auto: Bool?
    /// Ключ характеристики-«оси» вариантов (сайт 1.70.0): «size», «shoeSize», «kidsAge», «memory»; nil — вариантов нет.
    let variants: String?

    /// Поле-ось вариантов раздела.
    var variantAxis: FieldDef? { variants.flatMap { k in fields?.first { $0.key == k } } }
}

struct AppConfig: Codable {
    let categories: [Category]
    let cities: [String]
    let priceUnits: [String]?
    let subcategories: [String: [Subcategory]]?
    let supportEmail: String?
    /// 1.109.0: галочку бренда выдаём только после подтверждения почты и сайта компании.
    let companyCheck: Bool?
    /// 25.12: с включённым VPN приложение не открывается (Native/VpnCheck.swift); false — выключено с сервера.
    let vpnWall: Bool?
    let operatorInfo: Operator?
    /// Письма включены на сервере — тогда в настройках есть переключатели «Почта».
    let mail: Bool?
    /// Частые вопросы для «Помощи»: [вопрос, ответ].
    let supportFaq: [[String]]?
    /// «Идеи и предложения»: о чём идея (сайт 1.129.0).
    let ideaTopics: [String]?
    /// Почему удаляют аккаунт — список сервера (1.142.0).
    let leaveReasons: [String]?
    /// 1.106.0: требования к объявлению — цена (кроме loose-разделов), описание от minDesc символов, от minPhotos фото.
    let listingRules: ListingRules?

    struct Operator: Codable { let name: String?; let inn: String?; let ogrnip: String? }
    struct ListingRules: Codable {
        let on: Bool; let loose: [String]; let minDesc: Int; let minPhotos: Int
        /// 1.108.0: категории, где состояние «новое / б/у» обязательно.
        let condCats: [String]?
    }

    enum CodingKeys: String, CodingKey {
        case categories, cities, priceUnits, subcategories, supportEmail, mail, supportFaq, listingRules, ideaTopics, leaveReasons, companyCheck, vpnWall
        case operatorInfo = "operator"
    }

    func category(_ id: String?) -> Category? { categories.first { $0.id == id } }
    func subs(_ category: String?) -> [Subcategory] { subcategories?[category ?? ""] ?? [] }
}

/// Цифры продавца (factsOf сервера, lib/trades.js): сделки, скорость ответа, жалобы за год, оценка и частые метки
/// из отзывов. 21.12: уровней репутации больше нет. Ключ в ответах API — «rep» (так его читают и старые приложения).
struct SellerFacts: Codable, Hashable {
    let deals: Int?
    let total: Int?
    let complaints: Int?
    let reply: ReplySpeed?
    let tags: [TagCount]?
    let regulars: Int?
    /// 21.12: оценка по отзывам (Reviews.swift): средняя — с трёх отзывов.
    let rating: Rating?
}

struct ReplySpeed: Codable, Hashable { let time: String? }

extension SellerFacts {
    /// Скорость ответа словами: «за час», «в течение дня».
    var replyText: String? { reply?.time.flatMap { ["hour": "за час", "hours": "за 1–3 ч", "day": "в течение дня", "days": "за 1–2 дня"][$0] } }
}
struct TagCount: Codable, Hashable { let tag: String; let n: Int }

/// Магазин (тариф для бизнеса): название, обложка, описание; official — официальный аккаунт Торганы.
struct PublicShop: Codable, Hashable {
    let name: String?
    let cover: String?
    let about: String?
    let official: Bool?
    /// «О магазине»: часы, адрес, доставка, сайт.
    let hours: String?
    let address: String?
    let delivery: String?
    let site: String?
}


struct Badges: Codable, Hashable {
    let phone: Bool?
    let shop: Bool?
    let official: Bool?
    /// «ИП проверен» / «Компания проверена» и галочка бренда (товарный знак).
    let biz: BizBadge?
    let tm: TmBadge?
    /// Галочка рядом с именем — только официальный аккаунт и проверенный модератором бренд (как nameSeal сайта).
    /// Тариф «Магазин» галочку не даёт: у магазина — значок витрины (1.108.0).
    var sealed: Bool { official == true || tm != nil }
}
struct BizBadge: Codable, Hashable { let kind: String?; let name: String? }
struct TmBadge: Codable, Hashable { let number: String?; let name: String?; let until: Double? }

struct Me: Codable, Hashable {
    let id: Int
    let name: String
    let email: String?
    let avatar: String?
    let isAdmin: Bool?
    let rep: SellerFacts?
    let badges: Badges?
    var business: BizCheck? = nil
    var status: SellerStatus? = nil
    var works: WorksBrief? = nil
    let deactivatedAt: Double?
    let off: AccountOff?
    let phone: String?
    let emailVerified: Bool?
    /// Владелец площадки (его профиль удалить нельзя).
    let isOwner: Bool?
    /// Привязанные сервисы входа: apple. Телефон, подтверждённый раньше через Яндекс ID или VK ID, — phoneVia (vk, yandex).
    let oauth: [String]?
    let phoneVia: String?
    /// Витрина (тариф «Магазин» или официальный аккаунт): закреплённые объявления — у «Магазин Про».
    let shop: MeShop?
    /// 1.100.0: тариф (для подписи «Тариф «Магазин Про» до 15 января»), подписчики и дата регистрации — в своей карточке.
    var plan: MePlan? = nil
    var followers: Int? = nil
    var joinedAt: Double? = nil
    var style: PersonStyle? = nil
    // Уведомления (NOTIFY_FIELDS сайта): push — на iPhone и в браузере, notify — письмом.
    let pushMessages: Bool?
    let pushSearches: Bool?
    let pushPrices: Bool?
    var pushHints: Bool? = nil   // «Подсказки» — сайт 1.127.0
    let pushModeration: Bool?
    let pushDeals: Bool?
    let pushMoney: Bool?
    let notifyMessages: Bool?
    let notifyDigest: Bool?
    let notifyModeration: Bool?
}

/// Счётчики модерации для администратора (GET /api/admin/stats).
/// Счётчики модерации: inbox — одно число «ждут решения», как на пульте сайта (1.78.0).
struct AdminStats: Codable {
    let inbox: Int?
}

struct BlockedUser: Codable, Identifiable, Hashable {
    let id: Int
    let name: String?
    let avatar: String?
    let at: Double?
}

struct BlockList: Codable { let items: [BlockedUser] }

/// Тариф продавца (planOf сервера): id — shop или pro, name — «Магазин» / «Магазин Про», until — до какого дня.
struct MePlan: Codable, Hashable {
    let id: String
    let name: String?
    let until: Double?
    let trial: Bool?
}

struct MeShop: Codable, Hashable {
    let plan: String?
    let official: Bool?
    let pins: [Int]?
    /// Закреплять можно с тарифом «Магазин Про» и официальному аккаунту.
    var canPin: Bool { official == true || plan == "pro" }
    /// Скидки на товары (сайт 1.95.0) — тарифы «Магазин» и «Магазин Про».
    var canSale: Bool { official != true && (plan == "shop" || plan == "pro") }
}

struct MeResponse: Codable {
    let user: Me?
    let unread: Int?
    let notices: Int?
    /// Число на иконке — сервер считает так же, как для push: чаты, поддержка, колокольчик, у модератора «Ждут решения».
    let badge: Int?
    /// Новое, что ещё не смотрели: объявления продавцов из подписок, снижение цен в избранном.
    let fresh: Fresh?
    struct Fresh: Codable { let follow: Int?; let price: Int? }
}

struct CardSeller: Codable, Hashable {
    let id: Int
    let name: String
    let avatar: String?
    let shop: Bool?
    /// 21.12: оценка по отзывам вместо уровня.
    let rating: Rating?
}

/// Платное продвижение в карточке. У своих объявлений сервер присылает здесь список покупок — тогда поля пустые.
struct Boost: Codable, Hashable {
    let xl: Bool?
    let frame: Bool?
    let tags: [String]?
    init(from decoder: Decoder) throws {
        let c = try? decoder.container(keyedBy: K.self)
        xl = try? c?.decode(Bool.self, forKey: .xl)
        frame = try? c?.decode(Bool.self, forKey: .frame)
        tags = try? c?.decode([String].self, forKey: .tags)
    }
    private enum K: String, CodingKey { case xl, frame, tags }
}

/// Объявление в ленте и поиске.
struct ListingCard: Codable, Identifiable, Hashable {
    let id: Int
    let title: String
    let price: Int?
    let priceUnit: String?
    /// Скидка магазина (сайт 1.95.0): price — прежняя, цена со скидкой — sale.price.
    let sale: Sale?
    let city: String?
    let metro: String?
    let category: String?
    let subcategory: String?
    let summary: String?
    let photo: String?
    let createdAt: Double?
    var isFav: Bool?
    let goodPrice: Bool?
    /// 1.108.0: цену снизили на столько ₽ (метка «−N ₽» неделю, без зачёркивания).
    let drop: Int?
    let delivery: Bool?
    let hasVideo: Bool?
    let status: String?
    let boost: Boost?
    let seller: CardSeller?
    /// 1.144.0: лицензия на эту услугу проверена.
    var docOk: Bool? = nil
    /// Пример объявления (сайт 1.67.0, lib/demo.js): пометка «Пример», написать нельзя.
    let demo: Bool?
    /// Цвета и размеры (сайт 1.70.0): кружки, «S–XL», «от …».
    let variants: CardVariants?
    /// Только в «Рядом»: километров до метро или центра города продавца.
    var km: Double? = nil

    /// «рядом», «≈ 900 м», «≈ 7,4 км»: точка объявления — не точный адрес, поэтому «≈».
    var kmText: String? {
        guard let km else { return nil }
        if km < 0.3 { return "рядом" }
        if km < 1 { return "≈ \(Int((km * 10).rounded()) * 100) м" }
        if km >= 10 { return "≈ \(Int(km.rounded())) км" }
        let tenths = Int((km * 10).rounded())
        return tenths % 10 == 0 ? "≈ \(tenths / 10) км" : "≈ \(tenths / 10),\(tenths % 10) км"
    }
}

struct ListingsPage: Codable {
    let items: [ListingCard]
    let total: Int?
}

struct ItemsPage: Codable { let items: [ListingCard] }

struct Spec: Codable, Hashable {
    /// Ключ характеристики (у запчастей «oem» и «fits» — отдельной карточкой, 1.107.0).
    var key: String?
    let label: String?
    let value: String?
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        key = try? c.decode(String.self, forKey: .key)
        label = try? c.decode(String.self, forKey: .label)
        if let s = try? c.decode(String.self, forKey: .value) { value = s }
        else if let n = try? c.decode(Double.self, forKey: .value) { value = n == n.rounded() ? String(Int(n)) : String(n) }
        else if let b = try? c.decode(Bool.self, forKey: .value) { value = b ? "Да" : "Нет" }
        else { value = nil }
    }
    private enum K: String, CodingKey { case key, label, value }
    /// Превью при подаче: строки характеристик собираем сами, как describe() сервера.
    init(label: String, value: String, key: String? = nil) { self.key = key; self.label = label; self.value = value }
}

struct Station: Codable, Hashable { let name: String?; let line: String?; let color: String? }

/// Объявление целиком.
struct Listing: Codable, Identifiable, Hashable {
    let id: Int
    let title: String
    let description: String?
    let category: String?
    let subcategory: String?
    let price: Int?
    let priceUnit: String?
    /// Скидка магазина (сайт 1.95.0): price — прежняя (для правки), цена со скидкой — sale.price.
    let sale: Sale?
    let city: String?
    let metro: Station?
    let district: String?
    let condition: String?
    let delivery: Bool?
    let bargain: Bool?
    let exchange: Bool?
    let status: String?
    let views: Int?
    let favCount: Int?
    let createdAt: Double?
    let updatedAt: Double?
    let photos: [String]?
    var isFav: Bool?
    let isOwner: Bool?
    let specs: [Spec]?
    let rejectReason: String?
    /// Отклонено насовсем (сайт 1.82.0): исправить и обжаловать нельзя, только удалить. Только автору.
    let rejectFinal: Bool?
    let attrs: [String: JSONValue]?
    let demo: Bool?
    /// Только автору: когда опубликуется (запланированное) и до какого времени висит.
    let publishAt: Double?
    let expiresAt: Double?
    /// Цвета со своими фото и размеры (сайт 1.70.0); автор меняет наличие — поэтому var.
    var variants: ListingVariants?
    /// Видео (до минуты, адрес /uploads/…): на странице объявления — первым слайдом, играет само без звука (ListingVideo.swift).
    var video: String? = nil
    /// Место на карте (сайт 1.132.0) — только автору, для правки.
    var point: Spot? = nil
    /// Что сервер сделал с видео: поток с несколькими качествами, обложка, «ещё обрабатывается». Нет видео — nil.
    /// Когда видео готово, video — адрес общего плейлиста (/uploads/hls/…/master.m3u8), пока готовится — nil.
    var videoInfo: VideoInfo? = nil
    /// Автопубликация (сайт 1.139.0) и с какого времени «Опубликовать снова» ставит новую дату (раз в 7 дней). Только автору.
    var autoRenew: Bool? = nil
    var renewAt: Double? = nil
    /// Документы на услуги (сайт 1.144.0): покупателю — проверенный, автору — какой нужен.
    var doc: ListingDoc? = nil
    var needDoc: DocNeed? = nil

    /// Снято само: прошло 30 дней публикации.
    var expired: Bool { status == "archived" && (expiresAt ?? .infinity) <= Date().timeIntervalSince1970 * 1000 }
}

/// Видео объявления после обработки на сервере. Читаем терпимо: непонятное поле — nil, а сам блок не того вида —
/// пустой; страница объявления из-за видео не падает («Не удалось прочитать ответ сервера»).
struct VideoInfo: Codable, Hashable {
    /// ready — поток HLS с несколькими качествами; processing — сервер ещё готовит; failed — не получилось;
    /// raw — исходный файл как есть (на сервере нет перекодирования).
    var state: String?
    var duration: Double?
    /// Размер кадра старшего качества (у вертикального видео ширина меньше высоты).
    var width: Int?
    var height: Int?
    /// Кадр-обложка: показываем, пока видео не началось.
    var poster: String?
    /// Качества по возрастанию; пусто, пока видео не готово.
    var qualities: [VideoQuality] = []

    init(from decoder: Decoder) throws {
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        state = try? c.decode(String.self, forKey: .state)
        duration = try? c.decode(Double.self, forKey: .duration)
        width = try? c.decode(Int.self, forKey: .width)
        height = try? c.decode(Int.self, forKey: .height)
        poster = try? c.decode(String.self, forKey: .poster)
        qualities = c.lossy(VideoQuality.self, forKey: .qualities)
    }
}

struct VideoQuality: Codable, Hashable {
    /// Меньшая сторона кадра — 360, 720, 1080 (у вертикального видео это ширина); так качество и называется: «720p».
    let height: Int
    var url: String? = nil
    /// Пиковый поток, бит/с — то же число, что BANDWIDTH в общем плейлисте.
    var bitrate: Int? = nil
}

struct Seller: Codable, Hashable {
    let id: Int
    let name: String
    let avatar: String?
    let activeCount: Int?
    /// 1.100.0 «Воздух»: «продано» в карточке продавца и «На Торгане с …».
    var soldCount: Int? = nil
    var joinedAt: Double? = nil
    let rep: SellerFacts?
    let badges: Badges?
    var docs: UserDocs? = nil
    var status: SellerStatus? = nil
    var works: WorksShelf? = nil
    var followers: Int?
    var following: Bool?
    var style: PersonStyle? = nil
}

struct ListingResponse: Codable {
    var listing: Listing
    var seller: Seller?
    let similar: [ListingCard]?
}

struct FavResult: Codable { let fav: Bool; let favCount: Int? }
struct IdResult: Codable { let id: Int }

// MARK: - Сообщения

struct Person: Codable, Hashable {
    let id: Int
    let name: String
    let avatar: String?
    let rep: SellerFacts?
    /// Значки собеседника в переписке (печать у имени официального аккаунта и бренда).
    let badges: Badges?
    /// Что надето из коллекции: аватарка, рамка, обложка, имя (сайт 1.140.0).
    var style: PersonStyle? = nil
}

struct ConvItem: Codable, Identifiable, Hashable {
    let id: Int
    let listingId: Int?
    let title: String?
    let price: Int?
    let priceUnit: String?
    let status: String?
    let photo: String?
    let other: Person?
    let lastBody: String?
    let unread: Int?
    let updatedAt: Double?
    let role: String?
    let blocked: Bool?
    let lastMine: Int?
    /// 1.72.0: чат магазина, где я сотрудник.
    let shop: ShopRef?
}

/// Магазин, в чатах которого человек — сотрудник (1.72.0).
struct ShopRef: Codable, Hashable { let id: Int; let name: String }

/// Строка «Поддержка Торганы» в списке сообщений — как обычный чат: последнее сообщение, время, непрочитанные ответы.
/// lastMine, как в переписках: 0 — последнее от поддержки, 1 — моё отправлено, 2 — моё прочитано.
struct SupportSummary: Codable, Hashable {
    let lastBody: String?
    let updatedAt: Double?
    let lastMine: Int?
    let unread: Int?
}

/// support — nil, пока в поддержке нет ни одного сообщения (и на сервере до этой версии).
struct ConvList: Codable { let items: [ConvItem]; let support: SupportSummary? }

struct Quote: Codable, Hashable {
    let id: Int
    let mine: Bool?
    let body: String?
    let photo: JSONValue?
    let video: Bool?
    let file: Bool?
    let kind: String?
}

struct Offer: Codable, Hashable, Identifiable {
    let id: Int
    let price: Int
    let listingPrice: Int?
    let status: String          // pending, accepted, declined, withdrawn, countered
    let bySeller: Bool?
    let parentId: Int?
    let createdAt: Double?
}

struct Message: Codable, Identifiable, Hashable {
    let id: Int
    let mine: Bool
    var body: String?
    let photo: String?
    let video: String?          // 1.57.0: видео (адрес /uploads/…)
    let file: ChatFile?         // 1.57.0: документ
    let kind: String?
    let offerId: Int?
    let reply: Quote?
    let createdAt: Double?
    let read: Bool?
    var editedAt: Double?       // 1.57.0: изменено
    /// Только в приложении: своё сообщение ещё летит на сервер или не отправилось (сервер такого поля не шлёт).
    var sendState: SendState? = nil
    /// 1.72.0: кто из сотрудников ответил (видно только магазину) и автоответ магазина.
    var by: String? = nil
    var auto: Bool? = nil
    /// Стикер (сайт 1.140.0): имя рисунка; подпись — в body, её видят старые версии и сайт.
    var sticker: String? = nil
    /// «Хочу так же»: работа из портфолио мастера (сайт 1.147.0).
    var work: ChatWork? = nil
    /// 1.75.0: защита переписки (считает сервер, lib/safety.js сайта). risk — предупреждение под сообщением собеседника;
    /// links — ссылки в тексте (перед переходом — предупреждение, 1.76.0); support — сообщение «Поддержки Торганы» (видят оба);
    /// kind "sys" — строка посередине («Вы позвали поддержку», note — причина).
    var risk: MessageRisk? = nil
    var links: [String]? = nil
    var support: Bool? = nil
    var note: String? = nil
    var isSys: Bool { kind == "sys" }
    /// sending — летит; waiting — нет сети, уйдёт само, когда появится; failed — сервер не принял (нажать — повторить).
    enum SendState: String, Codable { case sending, waiting, failed }
}

struct ChatFile: Codable, Hashable { let url: String; let name: String; let size: Int }
/// Предупреждение под сообщением: k — link, card, prepay, messenger, code; text — что сказать человеку.
struct MessageRisk: Codable, Hashable { let k: String; let text: String }
/// Состояние чата: help — "wait" (поддержку позвали) или "in" (поддержка в чате); closed — чат закрыт модератором.
struct ChatSafety: Codable, Equatable {
    let help: String?
    let closed: String?
}
/// Правка сообщения, пришедшая при опросе (GET …?edits=).
struct MessageEdit: Codable, Hashable { let id: Int; let body: String; let editedAt: Double? }

struct ChatListing: Codable, Hashable {
    let id: Int
    let title: String
    let price: Int?
    let priceUnit: String?
    let status: String?
    let bargain: Bool?
    let delivery: Bool?
    let photo: String?
    let city: String?
}

struct ChatData: Codable {
    struct Conv: Codable { let id: Int; let role: String?; let staff: Bool?; let shop: ShopRef? }
    let conversation: Conv?
    let listing: ChatListing?
    let other: Person?
    let block: String?          // "me" — я заблокировал, "them" — меня
    let offers: [Offer]?
    let deal: DealState?        // «Сделка состоялась?» и отметки — ChatDeal.swift
    let safety: ChatSafety?     // 1.75.0: поддержка в чате, закрыт ли чат
    let readUpTo: Int?
    let typing: Bool?
    let messages: [Message]
    let edited: [MessageEdit]?
    let now: Double?
}

struct SentMessage: Codable { let message: Message }
struct OfferResult: Codable { let offers: [Offer]? }
/// Переписка с поддержкой — те же сообщения, что в обычном чате (без ответов и предложений цены).
struct SupportData: Codable { let messages: [Message] }
struct UploadResult: Codable { let file: String; let url: String? }
struct VideoStart: Codable { let file: String; let chunk: Int }
struct VideoPart: Codable { let received: Int?; let ready: Bool? }

// MARK: - Профиль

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
    /// 1.100.0 «Воздух»: «продано» в карточке продавца и «На Торгане с …».
    var soldCount: Int? = nil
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
    var works: WorksShelf? = nil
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

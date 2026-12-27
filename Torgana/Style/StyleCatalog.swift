import SwiftUI

// Награды и коллекция (владелец, живой макет 27.12): что есть, как называется и чем получают. Что у человека есть
// и что надето, решает сервер (/api/my/style, lib/style.js сайта) — здесь только названия и рисунки.
// Оформление ничего не даёт в выдаче и не похоже на значки доверия.

enum StyleKind: String, CaseIterable, Codable, Hashable, Sendable {
    case ava, frame, cover, name, st, fx, wall, icon, msg
    /// Разделы коллекции — в этом порядке. Цвет сообщений — только в «Моём» и за награду.
    static let shop: [StyleKind] = [.ava, .frame, .cover, .name, .st, .fx, .wall, .icon]

    var title: String {
        switch self { case .ava: "Аватарки"; case .frame: "Супер-рамки"; case .cover: "Живые обложки"; case .name: "Имя с переливом"; case .st: "Стикеры"; case .fx: "Эффект сделки"; case .wall: "Фон чата"; case .icon: "Иконка приложения"; case .msg: "Цвет сообщений" }
    }
    var sub: String {
        switch self {
        case .ava: "Моргают, крутят головой, у каждой свой характер"
        case .frame: "Движутся вокруг аватарки"
        case .cover: "Верх профиля оживает"
        case .name: "Видно в профиле, чате и объявлении"
        case .st: "Для переписки о покупке"
        case .fx: "Сделка подтверждена — эффект видят оба"
        case .wall, .icon: "Видите только вы"
        case .msg: "Ваши сообщения в чате"
        }
    }
    /// Одна вещь — в подарках за награду и в «Моём».
    var one: String {
        switch self { case .ava: "Аватарка"; case .frame: "Рамка"; case .cover: "Обложка"; case .name: "Имя"; case .st: "Стикеры"; case .fx: "Эффект сделки"; case .wall: "Фон чата"; case .icon: "Иконка"; case .msg: "Цвет сообщений" }
    }
    var chip: String { switch self { case .frame: "Рамки"; case .cover: "Обложки"; case .name: "Имя"; case .fx: "Эффекты"; case .icon: "Иконка"; default: title } }
    /// Обычный вид — пусто, у эффекта — «Конфетти».
    var base: String { self == .fx ? "confetti" : "" }
    var verb: String { switch self { case .frame: "Надеть"; case .name, .msg: "Включить"; case .fx: "Выбрать"; case .st: "Открыть"; default: "Поставить" } }
    var done: String { switch self { case .frame: "Надета"; case .name: "Включено"; case .fx: "Выбран"; case .st: "Есть в чате"; default: "Стоит" } }
}

enum StyleTint: Sendable {
    case sand, peach, mint, sky, lilac, rose, green, slate
    var color: Color {
        switch self {
        case .sand: .dyn(0xF8EFD6, 0x2B2618)
        case .peach: .dyn(0xFBE7DC, 0x2D1F1A)
        case .mint: .dyn(0xDFEFEA, 0x1B2A26)
        case .sky: .dyn(0xDFF0F7, 0x18282E)
        case .lilac: .dyn(0xEAE6FA, 0x201E31)
        case .rose: .dyn(0xFCE8EE, 0x2E2025)
        case .green: .dyn(0xE1F0E4, 0x1D2921)
        case .slate: .dyn(0xE6E9F2, 0x26282F)
        }
    }
}

struct StyleItem: Identifiable, Hashable, Sendable {
    /// Чем получают: у всех; за награду; редкая; зимний набор; за объявление в новогодние дни.
    enum How: Hashable, Sendable { case free, award(String), rare, season, seasonFree }
    let kind: StyleKind
    let item: String
    let title: String
    let text: String
    let how: How
    let tint: StyleTint
    var id: String { "\(kind.rawValue):\(item)" }
    var isSeason: Bool { how == .season || how == .seasonFree }

    static func of(_ kind: StyleKind, _ id: String) -> StyleItem { list(kind).first { $0.item == id } ?? list(kind)[0] }
    static func list(_ kind: StyleKind) -> [StyleItem] { all[kind] ?? [] }
    /// Подарки за награду.
    static func gifts(_ award: String) -> [StyleItem] { StyleKind.allCases.flatMap { list($0).filter { $0.how == .award(award) } } }
    static let season: [StyleItem] = StyleKind.allCases.flatMap { list($0).filter(\.isSeason) }

    private static func make(_ k: StyleKind, _ rows: [(String, String, String, How, StyleTint)]) -> [StyleItem] { rows.map { StyleItem(kind: k, item: $0.0, title: $0.1, text: $0.2, how: $0.3, tint: $0.4) } }
    private static let all: [StyleKind: [StyleItem]] = [.ava: avas, .frame: frames, .cover: covers, .name: names, .st: sets, .fx: effects, .wall: walls, .icon: icons, .msg: messages]

    private static let avas = make(.ava, [
        ("", "Моё фото", "Обычная аватарка", .free, .slate), ("cat", "Кот Рыжик", "Щурится и ведёт ухом на каждый шорох", .award("start"), .peach),
        ("dog", "Щенок", "Дышит, высунув язык, и всем рад", .award("ribbon"), .sky), ("owl", "Сова", "Поворачивает голову и подмигивает", .award("spark"), .lilac),
        ("parrot", "Попугай", "Кивает и поднимает хохолок", .rare, .sand), ("robot", "Робот", "Осматривается и вдруг улыбается", .rare, .mint),
        ("fox", "Лиса", "Водит ушами и хитро подмигивает", .rare, .rose), ("panda", "Панда", "Жуёт бамбук и никуда не спешит", .rare, .green), ("deer", "Олень", "Огоньки на рогах мигают", .season, .sky)])
    private static let frames = make(.frame, [
        ("", "Без рамки", "", .free, .slate), ("dragon", "Нефритовый дракон", "Летит вокруг аватарки и дышит огнём", .rare, .mint), ("fire", "Живое пламя", "Языки огня тянутся вверх, летят искры", .rare, .peach),
        ("city", "Моя планета", "Машины едут, колесо крутится, солнце встаёт", .rare, .green), ("aurora", "Северное сияние", "Шёлковые ленты переливаются по кругу", .rare, .lilac),
        ("gold", "Жидкое золото", "Металл течёт, капли отрываются и тают", .rare, .sand), ("galaxy", "Галактика", "Планеты пролетают и позади, и перед вами", .rare, .lilac),
        ("sakura", "Сакура", "Цветы дышат, лепестки падают", .rare, .rose), ("ocean", "Океан", "Кораблик на волнах, рыбки выпрыгивают", .rare, .sky), ("garland", "Гирлянда", "Лампочки мигают, звенит бубенчик", .seasonFree, .green),
        ("start", "Улыбка", "Рамка с нашей улыбкой", .award("start"), .slate), ("ribbon", "Лента", "Лента победителя", .award("ribbon"), .mint), ("compass", "Компас", "Стрелка ищет север", .award("compass"), .slate),
        ("stars", "Созвездие", "Пять звёзд мерцают", .award("stars"), .sand), ("spark", "Искра", "Молнии вспыхивают по очереди", .award("spark"), .sand), ("leaves", "Листва", "Венок шелестит", .award("leaves"), .green),
        ("hearts", "Сердца", "Сердца бьются по кругу", .award("hearts"), .rose), ("laurel", "Лавры", "Серебряный венок", .award("laurel"), .slate), ("crown", "Корона", "Золотой венок и корона", .award("crown"), .sand)])
    private static let covers = make(.cover, [
        ("", "Обычная", "", .free, .slate), ("mount", "Горы", "Спокойный пейзаж", .award("mount"), .slate), ("space", "Космос", "Планеты и звёзды", .award("space"), .slate),
        ("snow", "Снегопад", "Идёт снег, из трубы вьётся дым", .rare, .slate), ("ship", "Корабль", "Плывёт по закатной дорожке", .rare, .slate), ("city", "Вечерний город", "Окна зажигаются, едут машины", .rare, .slate),
        ("orbit", "Орбита", "Ракета облетает планету с кольцом", .rare, .slate), ("camp", "Костёр", "Огонь пляшет, рядом светлячки", .rare, .slate), ("balloons", "Воздушные шары", "Плывут над туманными горами", .rare, .slate),
        ("square", "Новогодняя площадь", "Ёлка мигает, над домами салют", .season, .slate)])
    private static let names = make(.name, [("", "Обычное", "", .free, .slate), ("gold", "Золото", "По буквам бежит блик", .rare, .slate), ("rainbow", "Радуга", "Цвета перетекают друг в друга", .rare, .slate),
        ("aurora", "Сияние", "От изумруда к фиолетовому", .rare, .slate), ("lava", "Лава", "Алый, оранжевый, жёлтый", .rare, .slate), ("ice", "Лёд", "Холодный блеск", .rare, .slate)])
    private static let sets = make(.st, [("tag", "Торгуша", "Базовый набор есть у всех", .free, .slate), ("cat", "Рыжик", "Живые стикеры, 6 штук", .rare, .peach), ("ny", "Зимний Торгуша", "Живые стикеры, 6 штук", .season, .sky)])
    private static let effects = make(.fx, [("confetti", "Конфетти", "Хлопушки с двух сторон", .free, .slate), ("salute", "Салют", "Залпы один за другим", .rare, .slate), ("petals", "Лепестки", "Летят по ветру через весь экран", .rare, .slate),
        ("coins", "Золотой дождь", "Монеты падают и отскакивают", .rare, .slate), ("hearts", "Сердца", "Поднимаются снизу вверх", .rare, .slate), ("blizzard", "Метель", "Снежинки и порыв ветра", .season, .slate)])
    private static let walls = make(.wall, [("", "Обычный", "", .free, .slate), ("clouds", "Облака", "Мягкий и спокойный", .award("mount"), .slate), ("doodle", "Узор Торганы", "Диваны, велосипеды, ключи", .award("sunset"), .slate),
        ("stars", "Созвездия", "Для вечерних переписок", .award("stars"), .slate), ("leaves", "Листья", "Для тех, кто даёт вещам вторую жизнь", .award("leaves"), .slate), ("frost", "Снежинки", "Зимний узор", .seasonFree, .slate)])
    private static let icons = make(.icon, [("", "Обычная", "Как в магазине приложений", .free, .slate), ("cobalt", "Кобальт", "Фирменный синий", .award("compass"), .slate), ("night", "Ночь", "Для тёмной темы", .award("laurel"), .slate),
        ("gold", "Золото", "Для больших продавцов", .award("crown"), .slate), ("sunset", "Закат", "Тёплый переход цвета", .award("hearts"), .slate), ("winter", "Зима", "Со снежной шапкой", .seasonFree, .slate)])
    private static let messages = make(.msg, [("", "Кобальт", "", .free, .slate), ("sunset", "Закат", "Тёплый переход цвета", .award("sunset"), .slate)])
}

/// Награда: за что дают и как подписать.
struct Award: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let how: String
    var unit = ""
    static func of(_ id: String) -> Award? { all.first { $0.id == id } }
    static let all: [Award] = [
        Award(id: "start", title: "Первое объявление", how: "Разместите первое объявление"), Award(id: "ribbon", title: "Первая сделка", how: "Подтвердите сделку в чате"),
        Award(id: "mount", title: "Хороший фотограф", how: "5 объявлений, в каждом от 5 фото"), Award(id: "compass", title: "На карте", how: "Отметьте место у 3 объявлений"),
        Award(id: "stars", title: "Пять звёзд", how: "Получите 5 отзывов на пять звёзд"), Award(id: "spark", title: "Быстрый ответ", how: "Ответьте покупателю за 10 минут, 10 раз"),
        Award(id: "leaves", title: "Вторая жизнь", how: "Продайте 5 вещей, бывших в деле"), Award(id: "hearts", title: "Щедрая душа", how: "Отдайте 3 вещи даром"),
        Award(id: "sunset", title: "Честное слово", how: "Оставьте 3 отзыва после покупки"), Award(id: "laurel", title: "Десять продаж", how: "Подтвердите 10 сделок как продавец"),
        Award(id: "space", title: "Год с Торганой", how: "Год с первого объявления", unit: "мес."), Award(id: "crown", title: "Пятьдесят продаж", how: "Подтвердите 50 сделок как продавец")]
}

/// Стикеры: набор и подпись (подпись уходит текстом сообщения — её видят сайт и старые версии).
enum Stickers {
    static let sets: [String: [String]] = ["tag": ["hi", "haggle", "take", "go", "thx", "deal", "still", "think"], "cat": ["c_take", "c_beg", "c_fly", "c_sleep", "c_love", "c_deal"], "ny": ["n_year", "n_gift", "n_tree", "n_go", "n_tea", "n_snow"]]
    static let text: [String: String] = ["hi": "Привет!", "haggle": "Торг уместен?", "take": "Забираю!", "go": "Уже еду", "thx": "Спасибо!", "deal": "Договорились", "still": "Ещё продаётся?", "think": "Я подумаю",
        "c_take": "Мур, беру!", "c_beg": "Скиньте чуть-чуть", "c_fly": "Лечу за покупкой", "c_sleep": "Отвечу утром", "c_love": "Хочу-хочу!", "c_deal": "По лапам!",
        "n_year": "С Новым годом!", "n_gift": "Нашёл подарок!", "n_tree": "Ёлка уже дома", "n_go": "Мчусь к вам!", "n_tea": "Греюсь и жду", "n_snow": "Скидка слепилась"]
    static func isLive(_ id: String) -> Bool { id.contains("_") }
}

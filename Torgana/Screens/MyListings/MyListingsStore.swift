import SwiftUI

// «Мои объявления» — данные и действия (как renderMyListings сайта, mylist.js): разделы «Объявления», «Черновики», «Архив»,
// перевод статуса с «Вернуть», автопубликация, удаление, апелляция, закрепление на витрине. Один источник для профиля и всех карточек.

/// Раздел: что в работе, что не закончено, чего покупатели уже не видят.
enum MyTab: String, CaseIterable, Identifiable {
    case live, drafts, archive
    var id: String { rawValue }
    var title: String { switch self { case .live: "Объявления"; case .drafts: "Черновики"; case .archive: "Архив" } }
}

/// Что открыто в «Моих объявлениях»: раздел и выбранный статус в нём. Живёт в Nav, а не в экране: после загрузки профиля
/// экраны собираются заново, и раздел, открытый из push («Снято через 30 дней» → Архив), терялся.
struct MyPlace: Equatable {
    var tab: MyTab = .live
    var status: MyStatus = .active
    var kind: ArchiveKind = .archived

    init() {}
    /// Ссылка «/profile?status=…»: статус, «drafts» или раздел Архива (archived, off, expired, sold).
    init?(key: String) {
        if key == MyTab.drafts.rawValue { tab = .drafts }
        else if let k = ArchiveKind(rawValue: key) { tab = .archive; kind = k }
        else if let s = MyStatus(rawValue: key) { status = s }
        else { return nil }
    }
}

/// Статус своего объявления. Порядок и названия — как MY_STATUS сайта.
enum MyStatus: String, CaseIterable, Identifiable {
    case active, scheduled, pending, rejected, declined, sold, archived   // declined — отклонено насовсем, у сервера это rejected + rejectFinal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .active: return "Активные"
        case .scheduled: return "Запланированы"
        case .pending: return "На проверке"
        case .rejected: return "На исправлении"
        case .declined: return "Отклонённые"
        case .sold: return "Проданные"
        case .archived: return "Сняты"
        }
    }

    /// Плашка над названием (MY_TAG сайта).
    var tag: (text: String, tone: TagTone) {
        switch self {
        case .active: return ("Опубликовано", .ok)
        case .scheduled: return ("Запланировано", .wait)
        case .pending: return ("На проверке", .wait)
        case .rejected: return ("Нужно исправить", .bad)
        case .declined: return ("Отклонено", .bad)
        case .sold: return ("Продано", .dark)
        case .archived: return ("Снято", .off)
        }
    }

    /// Пустой список: что здесь появится.
    var empty: String {
        switch self {
        case .active: return "Нет опубликованных объявлений."
        case .scheduled: return "Нет объявлений, ждущих выбранного времени."
        case .pending: return "Сейчас ничего не ждёт проверки."
        case .rejected: return "Нет объявлений, которые нужно исправить."
        case .declined: return "Отклонённых объявлений нет."
        case .sold, .archived: return ""   // они в Архиве — ArchiveKind.empty
        }
    }

    /// В «Объявлениях» — то, что сейчас в работе; проданные и снятые — в Архиве.
    static let live: [MyStatus] = [.active, .scheduled, .pending, .rejected, .declined]
}

/// Тон плашки статуса (.ml-tag сайта): ok — синий, wait — жёлтый, bad — красный, dark — чёрный, off — серый.
enum TagTone {
    case ok, wait, bad, dark, off
    var color: Color {
        switch self {
        case .ok: return T.accent
        case .wait: return T.warnIcon
        case .bad: return T.danger
        case .dark: return T.text
        case .off: return T.muted
        }
    }
}

/// Статус точкой и словом (.ml-tag): «● Опубликовано».
struct StatusTag: View {
    let tag: (text: String, tone: TagTone)
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(tag.tone.color).frame(width: 7, height: 7)
            Text(tag.text).font(.on(12, .semibold)).foregroundStyle(tag.tone.color)
        }
    }
}

extension MyListing {
    var myStatus: MyStatus { rejectFinal == true && status == "rejected" ? .declined : MyStatus(rawValue: status ?? "") ?? .archived }

    /// Плашка на фото.
    var tag: (text: String, tone: TagTone) { myStatus.tag }

    var archiveKind: ArchiveKind { myStatus == .sold ? .sold : expired ? .expired : .off }

    var repost: RepostSheet.Item {
        .init(id: id, title: title, price: priceText, status: myStatus, expired: expired, createdAt: createdAt, expiresAt: expiresAt, renewAt: renewAt, autoRenew: autoRenew == true)
    }

    /// Отклонено насовсем: ни исправить, ни обжаловать — только удалить.
    var final: Bool { myStatus == .declined }

    /// Статистика есть у того, что уже было опубликовано.
    var hasStats: Bool { [.active, .sold, .archived].contains(myStatus) }
}

extension ReviewEta {
    /// «Обычно проверяем примерно за 2 часа. В очереди перед вами: 3.» — как reviewLine сайта.
    var line: String {
        let when: String
        if night == true { when = "Ночью модераторы отдыхают — проверим утром" }
        else { when = "Обычно проверяем \(Self.eta(median))" }
        let p = place ?? 0
        return "\(when). " + (p > 1 ? "В очереди перед вами: \(p - 1)." : "Вы первый в очереди.")
    }

    static func eta(_ ms: Double?) -> String {
        guard let ms, ms > 0 else { return "в течение нескольких часов" }
        let m = max(5, Int((ms / 60000 / 5).rounded()) * 5)
        if m < 60 { return "за \(m) мин" }
        let h = Int((Double(m) / 60).rounded())
        if h <= 1 { return "примерно за час" }
        return h < 24 ? "примерно за \(h) \(Fmt.plural(h, "час", "часа", "часов"))" : "в течение дня"
    }
}

@MainActor
final class MyListingsStore: ObservableObject {
    @Published var items: [MyListing] = []
    @Published var loading = true
    @Published var error: String?
    @Published var drafts: [DraftItem] = []

    func load() async {
        await EditorDrafts.flush()
        async let mine = try? EditorDrafts.list()
        defer { loading = false }
        do { items = (try await API.shared.get("/api/my/listings") as MyListings).items; error = nil; RateAsk.listings(active: count(.active), rejected: toFix.count) }
        catch is CancellationError {} catch { if items.isEmpty { self.error = error.userMessage() } }
        if let d = await mine { drafts = d }
    }

    func count(_ s: MyStatus) -> Int { items.filter { $0.myStatus == s }.count }
    func count(_ t: MyTab) -> Int { switch t { case .live: live.count; case .drafts: drafts.count; case .archive: archive.count } }
    func count(_ k: ArchiveKind) -> Int { archived(k).count }
    var live: [MyListing] { items.filter { MyStatus.live.contains($0.myStatus) } }
    var archive: [MyListing] { items.filter { !MyStatus.live.contains($0.myStatus) } }
    func archived(_ k: ArchiveKind) -> [MyListing] { k == .archived ? archive : archive.filter { $0.archiveKind == k } }
    func shown(_ s: MyStatus) -> [MyListing] { items.filter { $0.myStatus == s } }
    /// Пустые статусы не показываем — только «Активные» и открытый.
    func statuses(_ open: MyStatus) -> [MyStatus] { MyStatus.live.filter { $0 == .active || $0 == open || count($0) > 0 } }
    func kinds(_ open: ArchiveKind) -> [ArchiveKind] { ArchiveKind.allCases.filter { $0 == .archived || $0 == open || count($0) > 0 } }
    /// Отклонённые — баннер «Нужно исправить» над списком.
    var toFix: [MyListing] { items.filter { $0.myStatus == .rejected } }

    /// Опубликовать снова, «Продано», снять, опубликовать сейчас или отменить публикацию — PATCH со статусом.
    /// Общее для «Моих объявлений» и страницы своего объявления. true — получилось (сообщение уже показано).
    /// auto — автопубликация из окна «Опубликовать снова»; keep — «Вернуть» сразу после снятия: прежние дата и срок.
    @discardableResult
    static func setStatus(_ id: Int, _ status: MyStatus, _ done: String, auto: Bool? = nil, keep: Bool = false, undo: (@MainActor () async -> Void)? = nil) async -> Bool {
        do {
            var body: [String: JSONValue] = ["status": .string(status.rawValue)]
            if let auto { body["autoRenew"] = .bool(auto) }
            if keep { body["keep"] = .bool(true) }
            _ = try await API.shared.send("PATCH", "/api/listings/\(id)", body: body) as JSONValue
            Haptic.success()
            AppState.shared.show(done, undo: undo)
            return true
        } catch { AppState.shared.fail(error); return false }
    }

    /// Удалить объявление совсем (переписки остаются с пометкой «Объявление удалено»).
    static func delete(_ id: Int) async -> Bool {
        do {
            _ = try await API.shared.send("DELETE", "/api/listings/\(id)", body: Optional<[String: String]>.none) as JSONValue
            Haptic.success()
            AppState.shared.show("Объявление удалено")
            return true
        } catch { AppState.shared.fail(error); return false }
    }

    func setStatus(_ l: MyListing, _ status: MyStatus, _ done: String) async {
        if await Self.setStatus(l.id, status, done) { await load() }
    }

    /// «Продано» и «В архив»: в плашке — «Вернуть», всё останется как было.
    func toArchive(_ l: MyListing, sold: Bool) async {
        let back: @MainActor () async -> Void = { [weak self] in
            if await Self.setStatus(l.id, .active, "Вернули в «Объявления»", keep: true) { await self?.load() }
        }
        if await Self.setStatus(l.id, sold ? .sold : .archived, sold ? "Продано. Теперь в Архиве" : "Снято. Теперь в Архиве", undo: back) { await load() }
    }

    /// Автопубликация одного объявления: переключатель отвечает сразу, не вышло — вернётся.
    func setAuto(_ l: MyListing, _ on: Bool) async {
        set(l.id) { $0.autoRenew = on }
        do { _ = try await API.shared.send("PATCH", "/api/listings/\(l.id)", body: ["autoRenew": on]) as JSONValue }
        catch { set(l.id) { $0.autoRenew = !on }; AppState.shared.fail(error) }
    }

    private func set(_ id: Int, _ change: (inout MyListing) -> Void) {
        if let i = items.firstIndex(where: { $0.id == id }) { change(&items[i]) }
    }

    /// Удалить черновик; пока видна плашка — можно вернуть.
    func deleteDraft(_ d: DraftItem) async {
        let copy = await EditorDrafts.raw(d.id)
        await EditorDrafts.delete(d.id)
        Haptic.success()
        withAnimation(.easeOut(duration: 0.2)) { drafts.removeAll { $0.id == d.id } }
        var back: (@MainActor () async -> Void)?
        if let copy { back = { [weak self] in await EditorDrafts.putBack(copy); await self?.load() } }
        AppState.shared.show("Черновик удалён", undo: back)
    }

    func delete(_ l: MyListing) async {
        if await Self.delete(l.id) { withAnimation(.easeOut(duration: 0.2)) { items.removeAll { $0.id == l.id } } }
    }

    /// Апелляция: текст увидит модератор-человек. Ошибку отдаём окну — оно остаётся открытым.
    func appeal(_ l: MyListing, _ text: String) async throws {
        _ = try await API.shared.post("/api/listings/\(l.id)/appeal", ["text": text], as: JSONValue.self)
        AppState.shared.show("Апелляция отправлена")
        await load()
    }

    /// Скидка поставлена или снята (SaleSheet) — сразу в списке.
    func setSale(_ id: Int, _ sale: Sale?) {
        set(id) { $0.sale = sale }
    }

    /// Закрепить в начале витрины («Магазин Про») или открепить.
    func pin(_ l: MyListing, _ on: Bool) async {
        struct Body: Encodable { let id: Int; let pin: Bool }
        do {
            _ = try await API.shared.send("PUT", "/api/my/shop/pins", body: Body(id: l.id, pin: on)) as JSONValue
            await AppState.shared.refreshMe()
            Haptic.success()
            AppState.shared.show(on ? "Закреплено — покупатели увидят его первым на витрине" : "Откреплено")
        } catch { AppState.shared.fail(error) }
    }
}

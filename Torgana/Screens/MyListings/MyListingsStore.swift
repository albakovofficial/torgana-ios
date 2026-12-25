import SwiftUI

// «Мои объявления» — данные и действия (как renderMyListings сайта, profile.js): шесть статусов, перевод статуса,
// удаление, апелляция, закрепление на витрине. Один источник для профиля и для всех карточек.

/// Статус своего объявления. Порядок и названия — как MY_STATUS сайта.
enum MyStatus: String, CaseIterable, Identifiable {
    case active, scheduled, pending, rejected, sold, archived

    var id: String { rawValue }

    var title: String {
        switch self {
        case .active: return "Активные"
        case .scheduled: return "Запланированы"
        case .pending: return "На проверке"
        case .rejected: return "На исправлении"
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
        case .sold: return "Отметьте объявление «Продано», и оно появится здесь."
        case .archived: return "Снятые с публикации объявления появятся здесь."
        }
    }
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
    var myStatus: MyStatus { MyStatus(rawValue: status ?? "") ?? .archived }

    /// Плашка над названием; у снятого по сроку — «Срок истёк».
    var tag: (text: String, tone: TagTone) { expired ? ("Срок истёк", .off) : final ? ("Отклонено", .bad) : myStatus.tag }

    /// Отклонено насовсем: ни исправить, ни обжаловать — только удалить.
    var final: Bool { myStatus == .rejected && rejectFinal == true }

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
    @Published var tab: MyStatus = .active

    func load() async {
        do { items = (try await API.shared.get("/api/my/listings") as MyListings).items; error = nil; RateAsk.listings(active: count(.active), rejected: toFix.count) }
        catch is CancellationError {} catch { if items.isEmpty { self.error = error.userMessage() } }
        loading = false
    }

    func count(_ s: MyStatus) -> Int { items.filter { $0.myStatus == s }.count }
    var shown: [MyListing] { items.filter { $0.myStatus == tab } }
    /// «Запланированы» — только когда такие есть (или открыты по ссылке).
    var tabs: [MyStatus] { MyStatus.allCases.filter { $0 != .scheduled || count(.scheduled) > 0 || tab == .scheduled } }
    /// Отклонённые — баннер «Нужно исправить» над списком.
    var toFix: [MyListing] { items.filter { $0.myStatus == .rejected && !$0.final } }

    /// Опубликовать снова, «Продано», снять, опубликовать сейчас или отменить публикацию — PATCH со статусом.
    /// Общее для «Моих объявлений» и страницы своего объявления. true — получилось (сообщение уже показано).
    @discardableResult
    static func setStatus(_ id: Int, _ status: MyStatus, _ done: String) async -> Bool {
        do {
            _ = try await API.shared.send("PATCH", "/api/listings/\(id)", body: ["status": status.rawValue]) as JSONValue
            Haptic.success()
            AppState.shared.show(done)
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
        if let i = items.firstIndex(where: { $0.id == id }) { items[i].sale = sale }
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

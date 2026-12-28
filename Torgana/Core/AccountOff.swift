import Foundation

/// Аккаунт скрыт или удалён (сайт 1.142.0, lib/account.js): кто это сделал, почему и когда всё сотрётся.
struct AccountOff: Codable, Hashable {
    /// self — сам человек, moderator — модератор.
    let by: String
    let reason: String
    let deleteAt: Double?

    var moderator: Bool { by == "moderator" }
    /// Сколько дней осталось, чтобы передумать.
    var daysLeft: Int { deleteAt.map { max(0, Int((($0 / 1000 - Date().timeIntervalSince1970) / 86400).rounded(.up))) } ?? 0 }

    #if DEBUG   // снимки CI: «/#sheet-off», «/#sheet-offdate», «/#sheet-offmod»
    static var shot: AccountOff? {
        let at = (Date().timeIntervalSince1970 + 30 * 86400 - 60) * 1000
        switch UserDefaults.standard.string(forKey: "sheet") {
        case "off": return AccountOff(by: "self", reason: "", deleteAt: nil)
        case "offdate": return AccountOff(by: "self", reason: "", deleteAt: at)
        case "offmod": return AccountOff(by: "moderator", reason: "Подозрение на мошенничество", deleteAt: nil)
        default: return nil
        }
    }
    #endif
}

/// День, когда аккаунт сотрётся, — для окна после удаления (человек уже вышел).
struct GoneDay: Identifiable, Hashable { let at: Double; var id: Double { at } }

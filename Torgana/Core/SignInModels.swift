import Foundation

/// «Вход и безопасность» (сайт 1.160.0, lib/sign-in.js): почта и активные сеансы.
struct SignInInfo: Codable, Equatable {
    let email: String
    let emailVerified: Bool
    /// Почта модератора задана в настройках сервера — здесь её не изменить.
    let emailFixed: Bool
    /// Письма уходят: можно менять почту, о входе с нового устройства придёт письмо.
    let mail: Bool
    var sessions: [SignInSession]
}

struct SignInSession: Codable, Equatable, Identifiable {
    let id: String
    let device: String
    let app: Bool
    let phone: Bool
    let createdAt: Double
    let seenAt: Double
    let current: Bool

    /// Вторая строка: у этого сеанса — откуда вошли, у остальных — когда были.
    var note: String { current ? (app ? "Приложение Торгана" : "Сайт torgana.ru") : "Был активен \(SignInSession.time(seenAt))" }

    /// «сегодня в 12:52», «вчера в 09:10», раньше — только день.
    static func time(_ ms: Double) -> String {
        let d = Date(timeIntervalSince1970: ms / 1000)
        return Calendar.current.isDateInToday(d) || Calendar.current.isDateInYesterday(d) ? Fmt.dayTime(ms) : Fmt.day(ms)
    }
}

/// Модель для списка сеансов: «iPhone16,1». Название («iPhone 15 Pro») подставляет сервер — новые модели без обновления приложения.
enum DeviceModel {
    static let id: String = {
        if let sim = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return sim }
        var u = utsname()
        uname(&u)
        return withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }()
}

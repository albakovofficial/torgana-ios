import Foundation
import Security
import WebKit

// Сессия (кука tg_sid): URLSession ⇄ Связка ключей.
// Выход решает только сервер: /api/me ответил «никто не вошёл» при нашей куке — или вы сами нажали «Выйти».
@MainActor
final class SessionStore {
    static let shared = SessionStore()
    private var lastSid: String?
    var onChange: (@MainActor () -> Void)?

    private let name = "tg_sid"
    private var host: String { Router.shared.baseURL.host ?? "torgana.ru" }
    private func ours(_ c: HTTPCookie) -> Bool { c.domain.hasSuffix(host) || host.hasSuffix(c.domain.trimmingCharacters(in: CharacterSet(charactersIn: "."))) }
    private var sid: HTTPCookie? { (HTTPCookieStorage.shared.cookies ?? []).first { $0.name == name && ours($0) } }
    var hasSession: Bool { sid != nil }
    /// Сессия, с которой приложение запустится, — до start(): из кук или из Связки ключей.
    var savedSid: String? { sid?.value ?? SessionVault.load(host: host)?.value }

    /// Номер смены сессии (переключение аккаунта, выход). Продление сессии сервером (Set-Cookie) его не меняет.
    /// Ответ, запрошенный до смены, к новому человеку не относится.
    private(set) var epoch = 0

    /// Запуск: сессия из Связки ключей — до первого запроса.
    func start() {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "freshSession") {   // UI-тест входа (AuthFlowTests): каждый запуск — без сессии
            for c in HTTPCookieStorage.shared.cookies ?? [] where c.name == name { HTTPCookieStorage.shared.deleteCookie(c) }
            SessionVault.clear()
        }
        #endif
        if sid == nil, let saved = SessionVault.load(host: host) { HTTPCookieStorage.shared.setCookie(saved) }
        if let c = sid { SessionVault.save(c); lastSid = c.value } else { Task { await importOld() } }
    }

    /// Первые версии держали вход в куках встроенного браузера. Обновились с такой версии — забираем его один раз,
    /// чтобы не просить войти заново.
    private func importOld() async {
        guard !UserDefaults.standard.bool(forKey: "oldSessionChecked") else { return }
        let store = WKWebsiteDataStore.default().httpCookieStore
        guard let cookies = await atMost(5, { await store.allCookies() }) else { return }
        UserDefaults.standard.set(true, forKey: "oldSessionChecked")
        guard sid == nil, let old = cookies.first(where: { $0.name == name && ours($0) && !$0.value.isEmpty }) else { return }
        HTTPCookieStorage.shared.setCookie(old)
        await store.deleteCookie(old)
        adopt()
        onChange?()
    }

    /// Вошли: сессию поставил ответ сервера — запоминаем её в Связке ключей.
    func adopt() {
        guard let c = sid else { return }
        SessionVault.save(c)
        lastSid = c.value
    }

    /// Ответ сервера продлил сессию (1.59.3: Set-Cookie на /api/me) — запомнить новый срок.
    func remember() { if let c = sid, c.value == lastSid { SessionVault.save(c) } }

    /// Текущая сессия — её запоминает список аккаунтов.
    var current: (value: String, expires: Double)? {
        guard let c = sid else { return nil }
        return (c.value, c.expiresDate?.timeIntervalSince1970 ?? Date().addingTimeInterval(30 * 86400).timeIntervalSince1970)
    }

    /// Переключиться на сохранённый аккаунт: его сессия — в куки и в Связку ключей.
    func use(_ value: String, expires: Double) {
        drop()
        epoch += 1
        guard let c = SessionVault.cookie(value, expires: expires, host: host) else { return }
        HTTPCookieStorage.shared.setCookie(c)
        adopt()
    }

    /// Выход: «Выйти», удаление профиля или сервер не узнал сессию.
    func drop() {
        epoch += 1
        for c in HTTPCookieStorage.shared.cookies ?? [] where c.name == name && ours(c) { HTTPCookieStorage.shared.deleteCookie(c) }
        SessionVault.clear()
        Kept.forget("/api/me")
        lastSid = nil
    }
}

/// Запись в Связке ключей (только этот iPhone, после первой разблокировки): текущая сессия и сохранённые аккаунты.
enum Keychain {
    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "ru.torgana.session", kSecAttrAccount as String: account]
    }
    static func write(_ account: String, _ data: Data) {
        SecItemDelete(query(account) as CFDictionary)
        var add = query(account)
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }
    static func read(_ account: String) -> Data? {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
    }
    static func delete(_ account: String) { SecItemDelete(query(account) as CFDictionary) }
}

/// Сессия в Связке ключей: переживает выгрузку приложения и не зависит от того, успели ли куки записаться на диск.
enum SessionVault {
    static func save(_ c: HTTPCookie) {
        let exp = c.expiresDate?.timeIntervalSince1970 ?? Date().addingTimeInterval(30 * 86400).timeIntervalSince1970
        guard let data = try? JSONEncoder().encode(["v": c.value, "exp": String(exp)]) else { return }
        Keychain.write("tg_sid", data)
    }

    static func load(host: String) -> HTTPCookie? {
        guard let data = Keychain.read("tg_sid"), let d = try? JSONDecoder().decode([String: String].self, from: data),
              let v = d["v"], let exp = Double(d["exp"] ?? ""), exp > Date().timeIntervalSince1970 else { return nil }
        return cookie(v, expires: exp, host: host)
    }

    /// Кука сессии сайта — та же, что ставит сервер (tg_sid, HttpOnly, Secure).
    static func cookie(_ value: String, expires: Double, host: String) -> HTTPCookie? {
        HTTPCookie(properties: [.name: "tg_sid", .value: value, .domain: host, .path: "/", .secure: "TRUE",
                                .expires: Date(timeIntervalSince1970: expires), HTTPCookiePropertyKey("HttpOnly"): "TRUE"])
    }

    static func clear() { Keychain.delete("tg_sid") }
}

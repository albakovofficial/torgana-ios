import CFNetwork
import SwiftUI

// Экран «Выключите VPN». С 26.12 выключен (решение владельца: входить можно и с VPN), включает его только сервер:
// /api/config, vpnWall: true (VPN_WALL=1). Тогда с включённым VPN Торгана не открывается — поверх всего экран
// с кнопкой «Повторить попытку» (Screens/VpnView.swift). VPN виден по самому iPhone, без запросов в сеть, поэтому экран
// появляется и тогда, когда VPN мешает связаться с сервером. Проверяем при запуске, при возвращении в приложение и когда
// меняется сеть (Connectivity).
@MainActor
final class VpnCheck: ObservableObject {
    static let shared = VpnCheck()

    /// Экран «Выключите VPN» показан. Убирает его только кнопка «Повторить попытку».
    @Published private(set) var blocked = false

    private static let key = "vpnWallOn"   // новое имя: прежний ответ сервера, сохранённый на iPhone, больше не действует
    private static let mailKey = "supportEmail"
    private init() {}

    /// Ответ сервера запоминаем: в следующий раз он может быть недоступен.
    func remember(_ c: AppConfig) {
        UserDefaults.standard.set(c.vpnWall ?? false, forKey: Self.key)
        UserDefaults.standard.set(c.supportEmail, forKey: Self.mailKey)
        if c.vpnWall == false { blocked = false }
    }

    /// Чат поддержки — внутри Торганы, с VPN до него не дойти: письмо на почту поддержки, без неё — ВКонтакте.
    static let vk = URL(string: "https://vk.com/torganaofficial")
    static var mail: URL? {
        guard let to = UserDefaults.standard.string(forKey: mailKey), !to.isEmpty else { return nil }
        var c = URLComponents(); c.scheme = "mailto"; c.path = to
        c.queryItems = [URLQueryItem(name: "subject", value: "Торгана не открывается")]
        return c.url
    }

    func check() {
        guard UserDefaults.standard.object(forKey: Self.key) as? Bool ?? false, Self.isOn else { return }
        blocked = true
    }

    /// «Повторить попытку»: VPN выключен — пускаем и заново загружаем то, что не загрузилось.
    func retry() -> Bool {
        guard !Self.isOn else { return false }
        blocked = false
        Connectivity.shared.reload()
        return true
    }

    static var isOn: Bool {
        #if DEBUG
        // Снимки экрана: -vpn YES
        if UserDefaults.standard.bool(forKey: "vpn") { return true }
        #endif
        #if targetEnvironment(simulator)
        return false   // симулятор видит подключения самого Mac
        #else
        let all = CFNetworkCopySystemProxySettings()?.takeRetainedValue() as? [String: Any]
        return hasTunnel((all?["__SCOPED__"] as? [String: Any]).map { Array($0.keys) } ?? [])
        #endif
    }

    /// Сетевые подключения iPhone: en0 — Wi-Fi, pdp_ip0 — мобильная сеть, остальные из списка — VPN.
    nonisolated static func hasTunnel(_ interfaces: [String]) -> Bool {
        interfaces.contains { name in ["utun", "tun", "tap", "ppp", "ipsec"].contains { name.lowercased().hasPrefix($0) } }
    }
}

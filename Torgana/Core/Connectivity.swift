import Foundation
import Network
import os

/// Последнее известное «есть сеть» под замком — читается из запросов с любого потока.
private let onlineFlag = OSAllocatedUnfairLock(initialState: true)
/// Сеть есть, но ответа сервера ждём дольше 6 секунд.
private let slowFlag = OSAllocatedUnfairLock(initialState: false)

/// Есть ли у iPhone сеть (NWPathMonitor, как индикатор «Ожидание сети…» в Telegram).
/// Экраны: плашка «Нет интернета» (OfflineBanner), повтор всего, что не загрузилось или не ушло, когда сеть вернулась
/// (следят за `restored`). Запросы (API): без сети — сразу «Нет связи», а не скелетон на 40 секунд ожидания.
@MainActor
final class Connectivity: ObservableObject {
    static let shared = Connectivity()

    @Published private(set) var online = true
    /// Сколько раз сеть вернулась: экраны повторяют неудавшееся по .onChange(of: restored).
    @Published private(set) var restored = 0
    /// Слабая связь: сеть есть, а ответа нет дольше 6 секунд (ставит и снимает API).
    @Published private(set) var slow = false

    private let monitor = NWPathMonitor()
    /// То же «есть ли сеть» — для запросов с любого потока.
    nonisolated static var isOnline: Bool { onlineFlag.withLock { $0 } }
    /// Из запросов: ответа нет дольше 6 секунд — true, пришёл любой ответ — false. Экран трогаем, только когда изменилось.
    nonisolated static func slow(_ on: Bool) {
        guard slowFlag.withLock({ was in defer { was = on }; return was != on }) else { return }
        Task { @MainActor in shared.slow = slowFlag.withLock { $0 } }
    }

    private init() {
        #if DEBUG
        // Снимки экранов «без сети» (-offline YES): все запросы сразу отвечают «Нет связи».
        if UserDefaults.standard.bool(forKey: "offline") { update(false); return }
        #endif
        // Сообщения монитора — на главном потоке по порядку: последнее состояние всегда верное.
        monitor.pathUpdateHandler = { [weak self] path in
            MainActor.assumeIsolated { self?.update(path.status == .satisfied); VpnCheck.shared.check() }
        }
        monitor.start(queue: .main)
    }

    /// Сеть та же, но связь появилась (выключили VPN): повторить всё, что не загрузилось.
    func reload() { restored += 1 }

    private func update(_ up: Bool) {
        onlineFlag.withLock { $0 = up }
        guard up != online else { return }
        online = up
        if up { restored += 1 }
    }
}

import StoreKit
import UIKit

/// Оценка в App Store (25.12). Просить оценку Apple разрешает только своим окном (правило 5.6.1): свои звёзды в приложении
/// нельзя, как и звать в App Store одних довольных. Поэтому окно системное, а момент — удачный для всех одинаково:
/// подтверждённая сделка или второе одобренное объявление. Не раньше трёх дней, не чаще раза в 60 дней, не в день неудачи.
/// Apple сама показывает его не больше трёх раз в год; в TestFlight оно не появляется.
@MainActor
enum RateAsk {
    /// Страница отзывов — строка «Оценить в App Store» в меню.
    static let reviewPage = URL(string: "https://apps.apple.com/app/id6833858954?action=write-review")

    private static let store = UserDefaults.standard
    nonisolated static let day: Double = 24 * 3600

    /// Можно ли просить: чистые правила — проверяются тестом.
    nonisolated static func allowed(now: Double, first: Double, last: Double, bad: Double) -> Bool {
        first > 0 && now - first >= 3 * day && now - last >= 60 * day && now - bad >= day
    }

    private static func time(_ key: String) -> Double { store.double(forKey: key) }
    private static func mark(_ key: String) { store.set(Date().timeIntervalSince1970, forKey: key) }

    /// Первый запуск — от него считаем три дня.
    static func launched() { if time("rateFirst") == 0 { mark("rateFirst") } }
    /// Отказ модератора, жалоба на сделку — сегодня не просим.
    static func bad() { mark("rateBad") }

    /// Сделка подтверждена обеими сторонами.
    static func dealDone() { ask() }

    /// Список своих объявлений: просим один раз, когда активных стало два и нечего исправлять.
    static func listings(active: Int, rejected: Int) {
        if rejected > 0 { bad(); return }
        guard active >= 2, !store.bool(forKey: "rateTwoListings") else { return }
        if ask() { store.set(true, forKey: "rateTwoListings") }
    }

    @discardableResult
    private static func ask() -> Bool {
        guard allowed(now: Date().timeIntervalSince1970, first: time("rateFirst"), last: time("rateLast"), bad: time("rateBad")) else { return false }
        mark("rateLast")
        Task {
            try? await Task.sleep(for: .seconds(1.5))   // даём увидеть результат, потом спрашиваем
            show()
        }
        return true
    }

    /// Само окно Apple.
    static func show() {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) else { return }
        AppStore.requestReview(in: scene)
    }
}

import CoreGraphics
import Foundation

/// Падение точек неверного пароля — расчёт по времени (на сайте — тот же расчёт в pwfield.js), а не цепочка
/// анимаций: каждая точка падает с ускорением на наклонённую линию и скатывается по ней вправо, тоже с ускорением,
/// у края встаёт в кучку; когда докатились все — тают. Плавно на любом экране, без рывков между фазами.
struct PasswordFall {
    let width: CGFloat          // ширина поля
    let count: Int              // сколько точек
    let fieldHalf: CGFloat      // от центра точек до линии

    static let duration = 1.85  // сколько длится всё
    private static let gravity: CGFloat = 1600     // падение, пт/с²
    private static let roll: CGFloat = 700         // скатывание, пт/с²
    private static let dropAt = 0.25               // точки начинают падать

    /// Наклон линии, градусы: вспышка (ровная) → резко 11° → мягко 4°.
    static func tilt(_ t: Double) -> Double {
        func ease(_ x: Double) -> Double { let x = min(1, max(0, x)); return x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2 }
        if t < 0.07 { return 0 }
        if t < 0.2 { return 11 * ease((t - 0.07) / 0.13) }
        return 11 - 7 * ease((t - 0.2) / 0.22)
    }

    /// Вспышка в начале: линия белая и ровная.
    static func flash(_ t: Double) -> Bool { t < 0.07 }

    func lineY(_ x: CGFloat, _ t: Double) -> CGFloat { x * CGFloat(tan(Self.tilt(t) * .pi / 180)) }

    /// Центр точки i (x от левого края поля, y — от линии: отрицательный выше неё) и прозрачность.
    func dot(_ i: Int, x0: CGFloat, at t: Double) -> (x: CGFloat, y: CGFloat, opacity: Double) {
        let slope = CGFloat(tan(4 * Double.pi / 180))
        let start = Self.dropAt + Double(i) * 0.008
        if t < start { return (x0, -fieldHalf, 1) }
        let landY = x0 * slope - 4
        let fall = landY + fieldHalf
        let landT = start + Double(sqrt(2 * fall / Self.gravity))
        if t < landT {
            let dt = CGFloat(t - start)
            return (x0, -fieldHalf + Self.gravity * dt * dt / 2, 1)
        }
        let k = count - 1 - i
        let x1 = width - 14 - CGFloat(min(k, 5)) * 6
        let dt = CGFloat(t - landT)
        let x = min(x1, x0 + Self.roll * dt * dt / 2)
        let fade = max(0, min(1, (t - lastArrival()) / 0.25))
        return (x, x * slope - 4, 1 - fade)
    }

    /// Когда докатилась последняя точка (+ миг паузы) — с этого момента все тают.
    func lastArrival() -> Double {
        let slope = CGFloat(tan(4 * Double.pi / 180))
        var last = 0.0
        for i in 0..<count {
            let x0 = Self.x0(i)
            let start = Self.dropAt + Double(i) * 0.008
            let landT = start + Double(sqrt(2 * (x0 * slope - 4 + fieldHalf) / Self.gravity))
            let x1 = width - 14 - CGFloat(min(count - 1 - i, 5)) * 6
            last = max(last, landT + Double(sqrt(2 * max(0, x1 - x0) / Self.roll)))
        }
        return last + 0.1
    }

    /// Где стоит точка i в поле (центр).
    static func x0(_ i: Int) -> CGFloat { 20 + CGFloat(i) * 13 }
}

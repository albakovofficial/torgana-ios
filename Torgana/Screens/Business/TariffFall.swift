import CoreGraphics
import Foundation

/// Положение плашки «Про»: левый верхний угол и наклон, градусы.
struct ChipPose: Equatable {
    var x: CGFloat
    var y: CGFloat
    var r: Double
}

/// Полёт плашек «Про» при смене тарифа — расчёт по времени, тот же, что на сайте (plansfx.js), а не цепочка анимаций.
/// На «Магазин»: через 0,36 с плашки по очереди (шаг 0,12 с) отрываются, падают с ускорением, у стопки чуть
/// подпрыгивают; первая ложится в самый низ. На «Магазин Про»: взлетают с перелётом, верхняя в стопке — первой.
/// 1.94.0 (как на сайте): раздел «Только в «Магазин Про»» на «Магазине» сворачивается (section), стопка едет вверх
/// вместе с подложкой — цели плашек считаются заново на каждом кадре.
enum TariffFall {
    static let pitch: CGFloat = 36                    // шаг стопки: плашки 44 лежат внахлёст, у каждой видна строка
    static let chipHeight: CGFloat = 44
    static let rowGap: CGFloat = 6
    private static let slots: [(CGFloat, Double)] = [(2, 0.6), (-5, -0.8), (6, 1), (-4, -0.6), (4, 0.7), (-3, -0.5)]
    static let riseDuration = 0.62                   // 1.94.1: взлёт как падение — по очереди, шаг 0,12 с, не залпом
    static let footDelay = 0.42                      // подложка под стопкой начинает расти
    static let shutAt = 0.42                         // раздел «Про» начинает сворачиваться
    static let shutDuration = 0.7
    static let openDuration = 0.6

    /// Место плашки i в стопке; foot — верх подложки, n — сколько плашек.
    static func slot(_ i: Int, of n: Int, homeX: CGFloat, foot: CGFloat) -> ChipPose {
        let s = slots[i % slots.count]
        return ChipPose(x: homeX + s.0, y: foot + 10 + CGFloat(n - 1 - i) * pitch, r: s.1)
    }

    /// Высота стопки в подложке (без подписи).
    static func stackHeight(_ n: Int) -> CGFloat { n == 0 ? 0 : 10 + CGFloat(n - 1) * pitch + chipHeight + 4 }

    /// Высота раздела «Про» через t секунд после смены: на «Магазине» сворачивается до 0, на «Про» раскрывается до full.
    static func section(full: CGFloat, from: CGFloat, falling: Bool, at t: Double) -> CGFloat {
        let u = io(clamp((t - (falling ? shutAt : 0)) / (falling ? shutDuration : openDuration)))
        return from + ((falling ? 0 : full) - from) * CGFloat(u)
    }

    static func fallStart(_ i: Int) -> Double { 0.36 + Double(i) * 0.12 }
    static func fallDuration(_ from: ChipPose, _ to: ChipPose) -> Double { 0.42 + Double(hypot(to.x - from.x, to.y - from.y)) / 1600 }
    static func riseStart(_ i: Int, of n: Int) -> Double { 0.05 + Double(n - 1 - i) * 0.12 }
    /// Подложка под стопкой сжимается, когда взлетела последняя плашка, — не раньше: иначе стопка висит в пустоте.
    static func footShrinkDelay(_ n: Int) -> Double { riseStart(0, of: max(1, n)) }

    private static func clamp(_ u: Double) -> Double { min(1, max(0, u)) }
    private static func io(_ u: Double) -> Double { u < 0.5 ? 4 * u * u * u : 1 - pow(-2 * u + 2, 3) / 2 }
    private static func out(_ u: Double) -> Double { 1 - pow(1 - u, 3) }
    private static func back(_ u: Double, _ c: Double = 1.5) -> Double { 1 + (c + 1) * pow(u - 1, 3) + c * pow(u - 1, 2) }

    /// Кадр полёта плашки i через t секунд после смены: где она, началось ли движение и долетела ли.
    struct Frame { var pose: ChipPose; var started: Bool; var landed: Bool }

    static func fall(_ i: Int, from: ChipPose, to: ChipPose, at t: Double) -> Frame {
        let t0 = fallStart(i)
        guard t >= t0 else { return Frame(pose: from, started: false, landed: false) }
        let u = clamp((t - t0) / fallDuration(from, to))
        let py = u < 0.8 ? pow(u / 0.8, 2) : 1
        let bounce = u >= 0.8 ? -5 * sin(.pi * (u - 0.8) / 0.2) : 0
        let lift = u < 0.25 ? 4 * sin(.pi * u / 0.25) : 0
        let tilt: Double = i % 2 == 1 ? -5 : 5
        let pose = ChipPose(x: from.x + (to.x - from.x) * CGFloat(io(u)),
                            y: from.y + (to.y - from.y) * CGFloat(py) + CGFloat(bounce - lift),
                            r: from.r + (to.r - from.r) * io(u) + tilt * sin(.pi * min(1, u / 0.85)))
        return Frame(pose: pose, started: true, landed: u >= 0.8)
    }

    static func rise(_ i: Int, of n: Int, from: ChipPose, to: ChipPose, at t: Double) -> Frame {
        let t0 = riseStart(i, of: n)
        guard t >= t0 else { return Frame(pose: from, started: false, landed: false) }
        let u = clamp((t - t0) / riseDuration)
        let tilt: Double = i % 2 == 1 ? -4 : 4
        let pose = ChipPose(x: from.x + (to.x - from.x) * CGFloat(out(u)),
                            y: from.y + (to.y - from.y) * CGFloat(back(u)),
                            r: from.r * (1 - out(u)) - tilt * sin(.pi * u))
        return Frame(pose: pose, started: true, landed: u >= 0.9)
    }
}

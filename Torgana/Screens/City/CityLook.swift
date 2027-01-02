import Foundation

/// Взгляд на город: куда, с какой высоты и с какой стороны. Чем выше, тем прямее вниз — как на обычной карте.
struct CityLook: Equatable, Sendable {
    /// От одного двора до всего города.
    static let near: Float = 150, far: Float = 60_000
    /// Дома опускаются к земле и остаются следами на карте; ещё выше — только улицы, вода, парки и районы.
    static let sink: ClosedRange<Float> = 1250...1950, plates: ClosedRange<Float> = 4200...6000
    /// Угол обзора по вертикали — 30°.
    static let half: Float = tan(.pi / 12)

    var target = Meters(0, 0)
    var distance: Float = 900
    var yaw: Float = 0.42

    /// 0 — внизу диапазона, 1 — наверху; между ними плавно.
    static func step(_ v: Float, _ r: ClosedRange<Float>) -> Float {
        let t = min(1, max(0, (v - r.lowerBound) / (r.upperBound - r.lowerBound)))
        return t * t * (3 - 2 * t)
    }

    var pitch: Float { 0.92 - 0.16 * (1 - Self.step(log(distance), log(Self.near)...log(700))) + 0.58 * Self.step(log(distance), log(1100)...log(6000)) }
    /// Точка взгляда чуть выше середины экрана: внизу лежит карточка.
    var rig: Meters { target + Meters(sin(yaw), cos(yaw)) * (distance * 0.06) }
    /// Сколько метров города в одной точке экрана.
    var point: Float { distance * 2 * Self.half / 850 }

    /// Какое место города под пальцем; экран — шириной w и высотой h точек.
    func ground(_ x: Float, _ y: Float, _ w: Float, _ h: Float) -> Meters {
        let vx = (x / w * 2 - 1) * Self.half * w / h, vy = (1 - y / h * 2) * Self.half, p = pitch
        let up = vy * cos(p) - sin(p), back = -vy * sin(p) - cos(p), far = distance * sin(p) / max(0.1, -up)
        let z = distance * cos(p) + back * far, q = vx * far
        return rig + Meters(q * cos(yaw) + z * sin(yaw), z * cos(yaw) - q * sin(yaw))
    }

    /// Что видно на экране w × h.
    func frame(_ w: Float, _ h: Float) -> CityFrame {
        let a = ground(0, 0, w, h), b = ground(w, 0, w, h), low = ground(w / 2, h, w, h), high = (a + b) / 2
        return CityFrame(center: (high + low) / 2, half: Meters(CityShape.length(b - a) / 2, CityShape.length(high - low) / 2), yaw: yaw)
    }

    /// Приблизить в k раз и довернуть на a так, чтобы место под пальцами осталось под пальцами.
    func zoomed(_ k: Float, turn a: Float = 0, at x: Float, _ y: Float, _ w: Float, _ h: Float, far: Float) -> CityLook {
        var l = self
        l.distance = min(far, max(Self.near, distance / max(0.05, k)))
        l.yaw += a
        l.target += ground(x, y, w, h) - l.ground(x, y, w, h)
        return l
    }

    static func mix(_ a: CityLook, _ b: CityLook, _ t: Float) -> CityLook {
        // Высоту меняем множителем: на глаз приближение идёт ровно. Место — вместе с высотой, иначе город «проскальзывает».
        let d = a.distance * pow(b.distance / a.distance, t), gap = b.distance - a.distance
        let s = abs(gap) > a.distance * 0.3 ? (d - a.distance) / gap : t
        return CityLook(target: a.target + (b.target - a.target) * s, distance: d, yaw: a.yaw + (b.yaw - a.yaw) * t)
    }
}

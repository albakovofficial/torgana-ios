import Foundation

/// Взгляд на город: куда, с какой высоты и с какой стороны. Чем выше, тем прямее вниз — как на обычной карте.
struct CityLook: Equatable, Sendable {
    /// От одного двора до всего города.
    static let near: Float = 150, far: Float = 60_000
    /// Дома опускаются к земле, затем остаётся карта города: главные дороги, вода, парки, районы.
    static let sink: ClosedRange<Float> = 1250...2000, fade: ClosedRange<Float> = 1700...2400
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

    var pitch: Float { 0.9 - 0.16 * (1 - Self.step(log(distance), log(Self.near)...log(700))) + 0.6 * Self.step(log(distance), log(1100)...log(7000)) }
    /// Насколько город уже плоский: 0 — объёмные дома, 1 — карта сверху.
    var flat: Float { Self.step(distance, Self.fade) }
    /// Точка взгляда чуть выше середины экрана: внизу лежит карточка.
    var rig: Meters { target + Meters(sin(yaw), cos(yaw)) * (distance * 0.1) }

    /// Какое место города под пальцем; экран — шириной w и высотой h точек.
    func ground(_ x: Float, _ y: Float, _ w: Float, _ h: Float) -> Meters {
        let vx = (x / w * 2 - 1) * Self.half * w / h, vy = (1 - y / h * 2) * Self.half, p = pitch
        let up = vy * cos(p) - sin(p), back = -vy * sin(p) - cos(p), far = distance * sin(p) / max(0.1, -up)
        let z = distance * cos(p) + back * far, q = vx * far
        return rig + Meters(q * cos(yaw) + z * sin(yaw), z * cos(yaw) - q * sin(yaw))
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

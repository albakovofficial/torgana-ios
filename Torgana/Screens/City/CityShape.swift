import Foundation

// Фигуры города: замкнуть контур, обрезать по квадрату, разложить на треугольники. Без картинок и экрана — только расчёт.

/// Точки, нормали, координаты рисунка и треугольники одной детали.
struct CityMesh: Sendable {
    var pos: [SIMD3<Float>] = []
    var nor: [SIMD3<Float>] = []
    var uv: [SIMD2<Float>] = []
    var idx: [UInt32] = []
    var isEmpty: Bool { idx.isEmpty }

    /// Плоская фигура на высоте y, лицом вверх.
    mutating func flat(_ a: CityArea, y: Float, uv t: SIMD2<Float> = SIMD2(0, -1)) {
        let (p, tri) = CityShape.triangles(a)
        guard !tri.isEmpty else { return }
        let at = UInt32(pos.count)
        for q in p { pos.append(SIMD3(q.x, y, q.y)); nor.append(SIMD3(0, 1, 0)); uv.append(t) }
        idx.append(contentsOf: tri.map { at + $0 })
    }

    /// Дом: стены и крыша. На стенах uv = (метры вдоль стены и «номер» дома, метры вниз от крыши): по ним шейдер рисует окна.
    mutating func house(_ h: CityHouse, height: Float) {
        for (n, raw) in ([h.area.outer] + h.area.holes).enumerated() {
            // Внешний контур — в одну сторону, дворы — в другую: стены всегда смотрят наружу.
            let ring = (CityShape.area(raw) > 0) == (n == 0) ? raw : raw.reversed()
            var along = Float(h.seed * 1000)
            for i in ring.indices {
                let a = ring[i], b = ring[(i + 1) % ring.count], d = b - a, len = (d.x * d.x + d.y * d.y).squareRoot()
                guard len > 0.05 else { continue }
                let out = SIMD3(d.y / len, 0, -d.x / len), at = UInt32(pos.count)
                pos += [SIMD3(a.x, 0, a.y), SIMD3(b.x, 0, b.y), SIMD3(b.x, height, b.y), SIMD3(a.x, height, a.y)]
                nor += [out, out, out, out]
                uv += [SIMD2(along, height), SIMD2(along + len, height), SIMD2(along + len, 0), SIMD2(along, 0)]
                idx += [at, at + 2, at + 1, at, at + 3, at + 2]
                along += len + 7
            }
        }
        flat(h.area, y: height)
    }

    /// Полоса вдоль линии (улица, путь) со скруглением на поворотах; uv = (метры пути, −1…1 поперёк).
    mutating func ribbon(_ line: [Meters], width: Float, y: Float) {
        var p: [Meters] = []
        for q in line where p.last.map({ CityShape.length(q - $0) > 0.5 }) ?? true { p.append(q) }
        guard p.count > 1 else { return }
        let at = UInt32(pos.count)
        var run: Float = 0
        for i in p.indices {
            let a = i > 0 ? CityShape.unit(p[i] - p[i - 1]) : CityShape.unit(p[1] - p[0])
            let b = i + 1 < p.count ? CityShape.unit(p[i + 1] - p[i]) : a
            var n = CityShape.unit(Meters(-(a.y + b.y), a.x + b.x))
            if n == Meters(0, 0) { n = Meters(-a.y, a.x) }
            let wide = width / 2 / max(0.45, n.x * -a.y + n.y * a.x)
            if i > 0 { run += CityShape.length(p[i] - p[i - 1]) }
            for s: Float in [-1, 1] {
                let q = p[i] + n * (wide * s)
                pos.append(SIMD3(q.x, y, q.y)); nor.append(SIMD3(0, 1, 0)); uv.append(SIMD2(run, s))
            }
            if i > 0 { let k = at + UInt32(i) * 2; idx += [k - 2, k - 1, k, k, k - 1, k + 1] }
        }
    }

    /// Дерево — гранёный шар.
    mutating func tree(_ c: Meters, r: Float) {
        let at = UInt32(pos.count)
        for v in CityShape.ball.points { pos.append(SIMD3(c.x, r * 0.95, c.y) + v * r); nor.append(v); uv.append(SIMD2(0, -1)) }
        idx.append(contentsOf: CityShape.ball.faces.map { at + $0 })
    }
}

enum CityShape {
    static func length(_ v: Meters) -> Float { (v.x * v.x + v.y * v.y).squareRoot() }
    static func unit(_ v: Meters) -> Meters { let l = length(v); return l > 0.0001 ? v / l : Meters(0, 0) }
    private static func cross(_ a: Meters, _ b: Meters, _ c: Meters) -> Float { (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x) }

    /// Площадь со знаком: плюс — обход, при котором стены смотрят наружу.
    static func area(_ r: [Meters]) -> Float {
        var s: Float = 0
        for i in r.indices { let a = r[i], b = r[(i + 1) % r.count]; s += (a.x - r[0].x) * (b.y - r[0].y) - (b.x - r[0].x) * (a.y - r[0].y) }
        return s / 2
    }

    static func contains(_ r: [Meters], _ p: Meters) -> Bool {
        var inside = false
        var j = r.count - 1
        for i in r.indices {
            if (r[i].y > p.y) != (r[j].y > p.y), p.x < (r[j].x - r[i].x) * (p.y - r[i].y) / (r[j].y - r[i].y) + r[i].x { inside.toggle() }
            j = i
        }
        return inside
    }

    /// Чистый контур: без повтора первой точки, без совпавших и лежащих на прямой. Меньше трёх точек — не фигура.
    static func ring(_ raw: [Meters]) -> [Meters]? {
        var p: [Meters] = []
        for q in raw where p.last.map({ length(q - $0) > 0.2 }) ?? true { p.append(q) }
        while p.count > 1, length(p[0] - p[p.count - 1]) <= 0.2 { p.removeLast() }
        var out: [Meters] = []
        for i in p.indices {
            let a = p[(i + p.count - 1) % p.count], b = p[i], c = p[(i + 1) % p.count]
            if abs(cross(a, b, c)) > 0.05 * length(c - a) { out.append(b) }
        }
        return out.count > 2 && abs(area(out)) > 2 ? out : nil
    }

    /// Контур большого дома или реки записан кусками — собрать их в кольца.
    static func stitch(_ parts: [[Meters]]) -> [[Meters]] {
        var left = parts.filter { $0.count > 1 }, out: [[Meters]] = []
        let same = { (a: Meters, b: Meters) in length(a - b) < 0.3 }
        while var line = left.popLast() {
            while let end = line.last, !same(line[0], end), let i = left.firstIndex(where: { same($0[0], end) || same($0[$0.count - 1], end) }) {
                let next = left.remove(at: i)
                line += (same(next[0], end) ? next : next.reversed()).dropFirst()
            }
            if same(line[0], line[line.count - 1]), let r = ring(line) { out.append(r) }
        }
        return out
    }

    /// Обрезать по прямоугольнику (река и парк тянутся через много квадратов).
    static func clip(_ a: CityArea, _ lo: Meters, _ hi: Meters) -> CityArea? {
        let cut = { (r: [Meters]) -> [Meters]? in
            var p = r
            for side in 0..<4 {
                let inside = { (q: Meters) in side == 0 ? q.x >= lo.x : side == 1 ? q.x <= hi.x : side == 2 ? q.y >= lo.y : q.y <= hi.y }
                var next: [Meters] = []
                for i in p.indices {
                    let a = p[i], b = p[(i + 1) % p.count]
                    if inside(a) { next.append(a) }
                    if inside(a) != inside(b) {
                        let t = side < 2 ? ((side == 0 ? lo.x : hi.x) - a.x) / (b.x - a.x) : ((side == 2 ? lo.y : hi.y) - a.y) / (b.y - a.y)
                        next.append(a + (b - a) * t)
                    }
                }
                p = next
                if p.count < 3 { return nil }
            }
            return ring(p)
        }
        guard let outer = cut(a.outer) else { return nil }
        return CityArea(outer: outer, holes: a.holes.compactMap(cut))
    }

    /// Треугольники фигуры с дырами: дыры соединяем с внешним контуром перемычкой и срезаем «уши».
    static func triangles(_ a: CityArea) -> ([Meters], [UInt32]) {
        var p = area(a.outer) < 0 ? Array(a.outer.reversed()) : a.outer
        for h in a.holes.map({ area($0) > 0 ? Array($0.reversed()) : $0 }).sorted(by: { ($0.map(\.x).max() ?? 0) > ($1.map(\.x).max() ?? 0) }) {
            guard let m = h.indices.max(by: { h[$0].x < h[$1].x }), let b = bridge(p, h[m]) else { continue }
            p = Array(p[...b]) + Array(h[m...]) + Array(h[...m]) + Array(p[b...])
        }
        var left = Array(p.indices), out: [UInt32] = [], i = 0, idle = 0
        out.reserveCapacity(p.count * 3)
        while left.count > 3 {
            let n = left.count, ia = left[(i + n - 1) % n], ib = left[i % n], ic = left[(i + 1) % n]
            let turn = cross(p[ia], p[ib], p[ic])
            var ear = turn > 0
            if ear {
                for k in left where k != ia && k != ib && k != ic {
                    let q = p[k]
                    if q == p[ia] || q == p[ib] || q == p[ic] { continue }
                    if cross(p[ia], p[ib], q) >= 0, cross(p[ib], p[ic], q) >= 0, cross(p[ic], p[ia], q) >= 0 { ear = false; break }
                }
            }
            // Прямая или круг без «ушей» (ошибка в карте) — всё равно срезаем, чтобы не зависнуть.
            if ear || abs(turn) < 0.0001 || idle > n {
                if turn > 0 { out += [UInt32(ia), UInt32(ic), UInt32(ib)] }
                left.remove(at: i % n)
                idle = 0
                if i >= left.count { i = 0 }
            } else { i = (i + 1) % n; idle += 1 }
        }
        if left.count == 3 { out += [UInt32(left[0]), UInt32(left[2]), UInt32(left[1])] }
        return (p, out)
    }

    /// Точка внешнего контура, которую видно из самой правой точки дыры.
    private static func bridge(_ p: [Meters], _ m: Meters) -> Int? {
        var best: (i: Int, x: Float)?
        for i in p.indices {
            let a = p[i], b = p[(i + 1) % p.count]
            guard a.y <= m.y, b.y >= m.y, a.y != b.y else { continue }   // ребро справа от дыры идёт вниз по экрану
            let x = a.x + (m.y - a.y) * (b.x - a.x) / (b.y - a.y)
            if x >= m.x, x < best?.x ?? .infinity { best = (a.x > b.x ? i : (i + 1) % p.count, x) }
        }
        guard let b = best else { return nil }
        // Между ними может оказаться вершина ближе — берём ту, что под самым малым углом.
        let hit = Meters(b.x, m.y), c = p[b.i]
        let t = cross(m, hit, c) > 0 ? [m, hit, c] : [m, c, hit]
        var pick = b.i, tan = Float.infinity
        for i in p.indices where i != b.i && p[i].x > m.x && p[i] != c {
            let q = p[i], prev = p[(i + p.count - 1) % p.count], next = p[(i + 1) % p.count]
            guard cross(prev, q, next) < 0, cross(t[0], t[1], q) >= 0, cross(t[1], t[2], q) >= 0, cross(t[2], t[0], q) >= 0 else { continue }
            let k = abs(q.y - m.y) / (q.x - m.x)
            if k < tan { tan = k; pick = i }
        }
        return pick
    }

    /// Гранёный шар из 42 точек.
    static let ball: (points: [SIMD3<Float>], faces: [UInt32]) = {
        let t: Float = 1.618034
        var p: [SIMD3<Float>] = [[-1, t, 0], [1, t, 0], [-1, -t, 0], [1, -t, 0], [0, -1, t], [0, 1, t], [0, -1, -t], [0, 1, -t], [t, 0, -1], [t, 0, 1], [-t, 0, -1], [-t, 0, 1]]
        let norm = { (v: SIMD3<Float>) in v / (v * v).sum().squareRoot() }
        p = p.map(norm)
        let f: [[Int]] = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
                          [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
        var mid: [Int: Int] = [:], out: [UInt32] = []
        let half = { (a: Int, b: Int) -> Int in
            let k = min(a, b) * 100 + max(a, b)
            if let m = mid[k] { return m }
            p.append(norm(p[a] + p[b])); mid[k] = p.count - 1
            return p.count - 1
        }
        for q in f {
            let a = half(q[0], q[1]), b = half(q[1], q[2]), c = half(q[2], q[0])
            out += [q[0], a, c, q[1], b, a, q[2], c, b, a, b, c].map(UInt32.init)
        }
        return (p, out)
    }()
}

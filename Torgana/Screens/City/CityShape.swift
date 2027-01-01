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

    /// Дом: стены и крыша (форму крыши рисует roof). На стенах uv = (метры вдоль стены и «номер» дома, метры вниз от крыши): по ним шейдер рисует окна.
    mutating func house(_ h: CityHouse, height top: Float) {
        let height = top - h.cap, base = min(h.base, height)
        for (n, raw) in ([h.area.outer] + h.area.holes).enumerated() {
            // Внешний контур — в одну сторону, дворы — в другую: стены всегда смотрят наружу.
            let ring = (CityShape.area(raw) > 0) == (n == 0) ? raw : raw.reversed()
            var along = Float((h.gold ? h.seed + 100 : h.seed) * 1000)   // от 100 — золотые стены без окон
            for i in ring.indices {
                let a = ring[i], b = ring[(i + 1) % ring.count], d = b - a, len = (d.x * d.x + d.y * d.y).squareRoot()
                guard len > 0.05 else { continue }
                let out = SIMD3(d.y / len, 0, -d.x / len), at = UInt32(pos.count)
                pos += [SIMD3(a.x, base, a.y), SIMD3(b.x, base, b.y), SIMD3(b.x, height, b.y), SIMD3(a.x, height, a.y)]
                nor += [out, out, out, out]
                uv += [SIMD2(along, height - base), SIMD2(along + len, height - base), SIMD2(along + len, 0), SIMD2(along, 0)]
                idx += [at, at + 2, at + 1, at, at + 3, at + 2]
                along += len + 7
            }
        }
        roof(h, from: height, to: top)
    }

    /// Крыша; uv.x — «номер» дома (оттенок), uv.y: −1 обычная, −2 золотая.
    private mutating func roof(_ h: CityHouse, from y: Float, to top: Float) {
        let tone = SIMD2(Float(h.seed), h.gold ? Float(-2) : -1), ring = CityShape.area(h.area.outer) > 0 ? h.area.outer : h.area.outer.reversed(), c = h.center
        // Гранями: у каждой своя нормаль, поэтому форма читается даже на маленьком куполе.
        func face(_ p: [SIMD3<Float>]) {
            let a = p[1] - p[0], b = p[2] - p[0]
            var n = SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
            let l = (n * n).sum().squareRoot()
            guard l > 0.001 else { return }
            n /= n.y < 0 ? -l : l
            let at = UInt32(pos.count), up = (a.z * b.x - a.x * b.z) > 0
            pos += p; nor += p.map { _ in n }; uv += p.map { _ in tone }
            for k in 1..<UInt32(p.count - 1) { idx += up ? [at, at + k, at + k + 1] : [at, at + k + 1, at + k] }
        }
        let lift = { (p: Meters, k: Float, y: Float) in SIMD3(c.x + (p.x - c.x) * k, y, c.y + (p.y - c.y) * k) }
        let profile: [(Float, Float)]
        switch h.roof {
        case .flat: flat(h.area, y: top, uv: tone); return
        case .point: profile = [(1, 0), (0, 1)]
        case .dome: profile = [(1, 0), (0.92, 0.38), (0.71, 0.71), (0.38, 0.92), (0, 1)]
        case .onion: profile = [(0.8, 0), (1.08, 0.16), (1.05, 0.32), (0.66, 0.54), (0.2, 0.74), (0, 1)]
        case .ridge(let hip):
            let side = CityShape.length(ring[1] - ring[0]) >= CityShape.length(ring[2] - ring[1]) ? ring : Array(ring[1...]) + [ring[0]]
            let a = (side[3] + side[0]) / 2, b = (side[1] + side[2]) / 2, in_ = hip ? min(0.45, CityShape.length(side[3] - side[0]) / 2 / max(0.1, CityShape.length(b - a))) : 0
            let low = side.map { SIMD3($0.x, y, $0.y) }, p = a + (b - a) * in_, q = b + (a - b) * in_, r1 = SIMD3(p.x, top, p.y), r2 = SIMD3(q.x, top, q.y)
            face([low[0], low[1], r2, r1]); face([low[2], low[3], r1, r2]); face([low[1], low[2], r2]); face([low[3], low[0], r1])
            return
        }
        for (a, b) in zip(profile, profile.dropFirst()) {
            for i in ring.indices {
                let p = ring[i], q = ring[(i + 1) % ring.count], y0 = y + (top - y) * a.1, y1 = y + (top - y) * b.1
                face(b.0 == 0 ? [lift(p, a.0, y0), lift(q, a.0, y0), lift(p, 0, y1)] : [lift(p, a.0, y0), lift(q, a.0, y0), lift(q, b.0, y1), lift(p, b.0, y1)])
            }
        }
    }

    /// Полоса вдоль линии (улица, путь) со скруглением на поворотах; uv = (метры пути, −1…1 поперёк).
    mutating func ribbon(_ line: [Meters], width: Float, y: Float, code: Float = 0, round: Bool = false) {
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
                pos.append(SIMD3(q.x, y, q.y)); nor.append(SIMD3(0, 1, 0)); uv.append(SIMD2(run, s + code * 10))
            }
            if i > 0 { let k = at + UInt32(i) * 2; idx += [k - 2, k - 1, k, k, k - 1, k + 1] }
        }
        if round {   // концы скруглены: соседние куски дороги сходятся без щелей
            for (c, d) in [(p[0], CityShape.unit(p[0] - p[1])), (p[p.count - 1], CityShape.unit(p[p.count - 1] - p[p.count - 2]))] {
                let side = Meters(-d.y, d.x), at = UInt32(pos.count)
                pos.append(SIMD3(c.x, y, c.y)); nor.append(SIMD3(0, 1, 0)); uv.append(SIMD2(0, 0))
                for i in 0...6 {
                    let a = Float(i) / 6 * .pi, q = c + (side * cos(a) + d * sin(a)) * (width / 2)
                    pos.append(SIMD3(q.x, y, q.y)); nor.append(SIMD3(0, 1, 0)); uv.append(SIMD2(0, 0))
                    if i > 0 { idx += [at, at + UInt32(i), at + UInt32(i) + 1] }
                }
            }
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

    /// Точки вдоль линии через равный шаг (ряд деревьев).
    static func beads(_ line: [Meters], step: Float) -> [Meters] {
        var out: [Meters] = [], rest: Float = 0
        for (a, b) in zip(line, line.dropFirst()) {
            let l = length(b - a)
            var at = rest
            while at < l { out.append(a + (b - a) * (at / l)); at += step }
            rest = at - l
        }
        return out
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

    /// Место для номера: середина дома, а у дома буквой «Г» или с двором — точка, которая точно лежит на крыше.
    static func inside(_ r: [Meters], _ c: Meters) -> Meters {
        if contains(r, c) { return c }
        let side = r.indices.max { length(r[$0] - r[($0 + 1) % r.count]) < length(r[$1] - r[($1 + 1) % r.count]) } ?? 0
        let a = r[side], b = r[(side + 1) % r.count], n = unit(Meters(-(b - a).y, (b - a).x)), mid = (a + b) / 2
        return contains(r, mid + n * 6) ? mid + n * 6 : mid - n * 6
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

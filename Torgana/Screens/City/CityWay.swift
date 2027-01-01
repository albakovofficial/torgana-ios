import Foundation

/// Путь по улицам от человека к товару — по той же карте, что и дома. Считается на телефоне.
struct CityWay: Sendable {
    private var points: [Meters] = []
    private var ids: [SIMD2<Int32>: Int] = [:]
    private var links: [[(to: Int, m: Float)]] = []

    /// Точки ближе полуметра — один перекрёсток (соседние квадраты приносят одну улицу дважды).
    private mutating func node(_ p: Meters) -> Int {
        let k = SIMD2(Int32((p.x * 2).rounded()), Int32((p.y * 2).rounded()))
        if let i = ids[k] { return i }
        points.append(p); links.append([]); ids[k] = points.count - 1
        return points.count - 1
    }

    mutating func add(_ streets: [CityStreet]) {
        for s in streets where s.walk {
            var last = node(s.line[0])
            for p in s.line.dropFirst() {
                let n = node(p)
                if n != last {
                    let m = CityShape.length(points[n] - points[last])
                    links[last].append((n, m)); links[n].append((last, m))
                }
                last = n
            }
        }
    }

    /// Линия от a до круга радиусом stop вокруг b: точного места товара не знаем, поэтому до самой точки не ведём.
    func path(from a: Meters, to b: Meters, stop: Float) -> [Meters]? {
        guard let s = nearest(a), let t = nearest(b), s != t else { return nil }
        var dist = [Float](repeating: .infinity, count: points.count), from = [Int](repeating: -1, count: points.count)
        var heap = Heap()
        dist[s] = 0
        heap.push((CityShape.length(points[t] - points[s]), s))
        while let (f, i) = heap.pop() {
            if i == t { break }
            if f > dist[i] + CityShape.length(points[t] - points[i]) + 0.5 { continue }
            for l in links[i] where dist[i] + l.m < dist[l.to] {
                dist[l.to] = dist[i] + l.m; from[l.to] = i
                heap.push((dist[l.to] + CityShape.length(points[t] - points[l.to]), l.to))
            }
        }
        guard dist[t] < .infinity, dist[t] < CityShape.length(b - a) * 4 + 400 else { return nil }
        var line = [points[t]], i = t
        while from[i] >= 0 { i = from[i]; line.append(points[i]) }
        line.append(a)
        line.reverse()
        // Первый заход в круг — конец линии, на самой его границе.
        guard let k = line.indices.dropFirst().first(where: { CityShape.length(line[$0] - b) < stop }) else { line.append(b); return Self.cut(line, b, stop) }
        return Self.cut(Array(line[...k]), b, stop)
    }

    private static func cut(_ line: [Meters], _ c: Meters, _ r: Float) -> [Meters]? {
        guard line.count > 1, CityShape.length(line[0] - c) > r else { return nil }
        let a = line[line.count - 2], b = line[line.count - 1]
        var lo: Float = 0, hi: Float = 1
        for _ in 0..<14 { let m = (lo + hi) / 2; if CityShape.length(a + (b - a) * m - c) > r { lo = m } else { hi = m } }
        return line.dropLast() + [a + (b - a) * lo]
    }

    private func nearest(_ p: Meters) -> Int? {
        var best: (Int, Float)?
        for i in points.indices where !links[i].isEmpty {
            let d = CityShape.length(points[i] - p)
            if d < best?.1 ?? 350 { best = (i, d) }
        }
        return best?.0
    }

    /// Очередь «кто ближе к цели».
    private struct Heap {
        private var a: [(Float, Int)] = []
        mutating func push(_ v: (Float, Int)) {
            a.append(v)
            var i = a.count - 1
            while i > 0, a[i].0 < a[(i - 1) / 2].0 { a.swapAt(i, (i - 1) / 2); i = (i - 1) / 2 }
        }
        mutating func pop() -> (Float, Int)? {
            guard let top = a.first else { return nil }
            let last = a.removeLast()
            if !a.isEmpty {
                a[0] = last
                var i = 0
                while true {
                    var m = i
                    for c in [i * 2 + 1, i * 2 + 2] where c < a.count && a[c].0 < a[m].0 { m = c }
                    if m == i { break }
                    a.swapAt(i, m); i = m
                }
            }
            return top
        }
    }
}

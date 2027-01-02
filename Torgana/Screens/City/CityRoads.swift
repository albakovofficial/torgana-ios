import Foundation

/// Дороги квадрата: полотно с кромкой, разметка, переходы, проезды и дорожки во дворах.
struct CityRoads: Sendable {
    /// Кромка и улицы (плоским цветом), главные и важные дороги (на них разметка), дворы с «зебрами».
    var flat = CityMesh(), grand = CityMesh(), main = CityMesh(), fine = CityMesh()

    init(_ streets: [CityStreet], crossings: [Meters], yards: Bool) {
        // Перекрёсток — точка, откуда расходятся три дороги и больше: на нём разметки нет.
        var knots: [SIMD2<Int32>: (at: Meters, ends: Int, wide: Float, top: CityStreet.Rank)] = [:]
        var along: [SIMD2<Int32>: (dir: Meters, wide: Float)] = [:]
        for s in streets where s.width > 0 {
            if s.rank > .street {
                if yards { fine.tint(.yard) { $0.ribbon(s.line, width: s.width, y: s.rank == .foot ? 0.46 : 0.5, round: s.rank != .foot) } }
                continue
            }
            flat.tint(.edge) { $0.ribbon(s.line, width: s.width + 1.8, y: 0.56, round: true) }
            switch s.rank {
            case .highway, .first: grand.ribbon(s.line, width: s.width, y: 0.8, code: s.code, round: true)
            case .second, .third: main.ribbon(s.line, width: s.width, y: 0.74, code: s.code, round: true)
            default: flat.tint(.small) { $0.ribbon(s.line, width: s.width, y: 0.66, round: true) }
            }
            for (i, p) in s.line.enumerated() {
                let k = Self.key(p), ends = (i > 0 ? 1 : 0) + (i + 1 < s.line.count ? 1 : 0), old = knots[k]
                knots[k] = (p, (old?.ends ?? 0) + ends, max(old?.wide ?? 0, s.width), min(old?.top ?? .foot, s.rank))
                let a = s.line[max(0, i - 1)], b = s.line[min(s.line.count - 1, i + 1)]
                if old == nil || s.width > along[k]?.wide ?? 0 { along[k] = (CityShape.unit(b - a), s.width) }
            }
        }
        for n in knots.values where n.ends > 2 {
            switch n.top {
            case .highway, .first: grand.disc(n.at, r: n.wide / 2, y: 0.88)
            case .second, .third: main.disc(n.at, r: n.wide / 2, y: 0.84)
            default: flat.tint(.small) { $0.disc(n.at, r: n.wide / 2, y: 0.7) }
            }
        }
        for p in crossings {
            guard let s = along[Self.key(p)], s.wide > 4 else { continue }
            fine.tint(.zebra) { $0.zebra(p, along: s.dir, wide: s.wide - 0.8, y: 0.95) }
        }
    }

    /// Точки ближе полуметра — одна: так же их сводит путь.
    private static func key(_ p: Meters) -> SIMD2<Int32> { SIMD2(Int32((p.x * 2).rounded()), Int32((p.y * 2).rounded())) }
}

extension CityMesh {
    mutating func add(_ o: CityMesh) {
        let at = UInt32(pos.count)
        pos += o.pos; nor += o.nor; uv += o.uv; idx += o.idx.map { $0 + at }
    }

    mutating func disc(_ c: Meters, r: Float, y: Float) {
        let at = UInt32(pos.count), n = 14
        pos.append(SIMD3(c.x, y, c.y))
        for i in 0..<n {
            let a: Float = Float(i) / Float(n) * 2 * .pi
            pos.append(SIMD3(c.x + cos(a) * r, y, c.y + sin(a) * r))
        }
        for i in 0...n { nor.append(SIMD3(0, 1, 0)); uv.append(SIMD2(0, 0)); if i < n { idx += [at, at + 1 + UInt32((i + 1) % n), at + 1 + UInt32(i)] } }
    }

    /// Полосы перехода: лежат вдоль дороги, идут поперёк неё.
    mutating func zebra(_ c: Meters, along d: Meters, wide: Float, y: Float) {
        let side = Meters(-d.y, d.x), n = max(2, Int(wide / 1.3)), step = wide / Float(n)
        for i in 0..<n {
            let off: Float = (Float(i) + 0.5) * step - wide / 2, m: Meters = c + side * off
            let a: Meters = d * 1.9, b: Meters = side * (step * 0.25), at = UInt32(pos.count)
            let box: [Meters] = [m - a - b, m + a - b, m + a + b, m - a + b]
            for q in box { pos.append(SIMD3(q.x, y, q.y)); nor.append(SIMD3(0, 1, 0)); uv.append(SIMD2(0, 0)) }
            idx += [at, at + 2, at + 1, at, at + 3, at + 2]
        }
    }
}

import Foundation

/// Город издалека: улицы, большая вода, парки, районы и метро. Одна запись в файле города, десятки килобайт.
struct CityFar: Sendable {
    var water = CityMesh(), parks = CityMesh()
    /// По классам: магистрали, главные, важные, районные и обычные улицы — издалека показываем не все.
    var roads = [CityMesh](repeating: CityMesh(), count: 5)
    /// Названия улиц для двух высот: выше — буквы крупнее и названий меньше.
    var signs: [[CitySign]] = []
    static let signScale: [Float] = [3, 6]
    var areas: [Name] = []
    var stations: [CitySpot] = []

    /// Название района; rank 0 — город, 1 — район, 2 — квартал.
    struct Name: Sendable, Equatable { let text: String, at: Meters, rank: Int }

    init() {}

    init(_ pieces: [CityPiece]) {
        var names: Set<String> = [], streets: [CityStreet] = []
        for e in pieces {
            guard let first = e.lines.first?.points, !first.isEmpty else { continue }
            if e.kind == .point {
                guard let n = e.tags["name"] else { continue }
                if let p = e.tags["place"] {
                    let rank = switch p { case "city", "town": 0; case "suburb", "village": 1; default: 2 }
                    if names.insert(n).inserted { areas.append(Name(text: n, at: first[0], rank: rank)) }
                } else { stations.append(CitySpot(text: n, at: first[0])) }
            } else if let k = e.tags["highway"] {
                guard let rank = CityStreet.Rank(k), rank <= .street else { continue }
                roads[rank.rawValue].thread(first)
                if let n = e.tags["name"], first.count > 1 { streets.append(CityStreet(line: first, width: 1, walk: false, name: n, rank: rank)) }
            } else {
                for a in CityPlan.areas(e) { if e.tags["natural"] == "water" { water.flat(a, y: 0.2) } else { parks.flat(a, y: 0.1) } }
            }
        }
        let all = Meters(repeating: -1e7)
        signs = Self.signScale.map { k in
            let list = CitySign.along(streets, in: all, -all, scale: k)
            return zip(list, CitySign.visible(list, scale: k)).filter(\.1).map(\.0)
        }
    }
}

extension CityMesh {
    /// Дорога без ширины: стороны сходятся на оси, сдвиг записан в нормаль — толщину на экране держит шейдер.
    mutating func thread(_ line: [Meters]) {
        guard line.count > 1 else { return }
        let at = UInt32(pos.count)
        for i in line.indices {
            let a = i > 0 ? CityShape.unit(line[i] - line[i - 1]) : CityShape.unit(line[1] - line[0])
            let b = i + 1 < line.count ? CityShape.unit(line[i + 1] - line[i]) : a
            var n = CityShape.unit(Meters(-(a.y + b.y), a.x + b.x))
            if n == Meters(0, 0) { n = Meters(-a.y, a.x) }
            let wide = 1 / max(0.5, n.x * -a.y + n.y * a.x)
            for s: Float in [-1, 1] { pos.append(SIMD3(line[i].x, 0.3, line[i].y)); nor.append(SIMD3(n.x * wide * s, 0, n.y * wide * s)); uv.append(SIMD2(0, s)) }
            if i > 0 { let k = at + UInt32(i) * 2; idx += [k - 2, k - 1, k, k, k - 1, k + 1] }
        }
    }
}

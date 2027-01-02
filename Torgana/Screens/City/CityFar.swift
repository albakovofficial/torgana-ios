import Foundation

/// Город издалека: улицы, железная дорога, большая вода, парки и всё, что подписано. Одна запись в файле города.
struct CityFar: Sendable {
    var water = CityMesh(), parks = CityMesh(), rails = CityMesh()
    /// По классам: магистрали, главные, важные, районные и обычные улицы — издалека показываем не все.
    var roads = [CityMesh](repeating: CityMesh(), count: 5)
    /// Названия улиц для трёх высот: выше — буквы крупнее и названий меньше.
    var signs: [[CitySign]] = []
    static let signScale: [Float] = [2.2, 4, 7]
    var places: [CityMark] = []

    init(_ pieces: [CityPiece]) {
        var names: Set<String> = [], streets: [CityStreet] = []
        for e in pieces {
            guard let first = e.lines.first?.points, !first.isEmpty else { continue }
            if e.kind == .point {
                guard let n = e.tags["name"], let kind = CityMark.Kind(e.tags), kind == .metro || names.insert(n).inserted else { continue }
                // Пересадочный узел записан точкой на каждой линии — значок один.
                if kind == .metro, places.contains(where: { $0.kind == .metro && CityShape.length($0.at - first[0]) < ($0.text == n ? 400 : 60) }) { continue }
                places.append(CityMark(text: n, at: first[0], kind: kind, icon: e.tags["poi"]))
            } else if let k = e.tags["highway"] {
                guard let rank = CityStreet.Rank(k), rank <= .street else { continue }
                roads[rank.rawValue].thread(first)
                if let n = e.tags["name"], first.count > 1 { streets.append(CityStreet(line: first, width: 1, walk: false, name: n, rank: rank)) }
            } else if e.tags["railway"] != nil {
                rails.thread(first)
            } else {
                for a in CityPlan.areas(e) { if e.tags["natural"] == "water" { water.flat(a, y: 0) } else { parks.flat(a, y: 0) } }
            }
        }
        places.sort { ($0.kind.rawValue, $0.weight, $0.text, $0.at.x) < ($1.kind.rawValue, $1.weight, $1.text, $1.at.x) }
        let all = Meters(repeating: -1e7), big = streets.filter { $0.rank < .street }
        signs = Self.signScale.map { k in
            let list = CitySign.along(k > 5 ? big : streets, in: all, -all, scale: k)
            return zip(list, CitySign.visible(list, scale: k)).filter(\.1).map(\.0)
        }
    }
}

/// Подпись на карте: метро, город, район, ориентир (вокзал, театр, торговый центр) или квартал — в порядке важности.
struct CityMark: Sendable, Equatable {
    enum Kind: Int, Sendable {
        case metro, city, district, sight, quarter

        init?(_ t: [String: String]) {
            switch t["place"] {
            case "city", "town": self = .city
            case "suburb", "village": self = .district
            case .some: self = .quarter
            case nil: if t["station"] != nil { self = .metro } else if t["poi"] != nil { self = .sight } else { return nil }
            }
        }

        /// С какой высоты видно.
        var seen: ClosedRange<Float> {
            switch self { case .metro: 0...8000; case .city: 9000...60_000; case .district: 2300...34_000; case .sight: 0...3600; case .quarter: 1700...8500 }
        }
    }
    let text: String, at: Meters, kind: Kind
    var icon: String?
    /// Вокзал важнее рынка: если подписи спорят за место, остаётся первая.
    var weight: Int { ["rail", "stadium", "theatre", "museum", "mall", "university", "hospital"].firstIndex(of: icon ?? "") ?? 9 }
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
            for s: Float in [-1, 1] { pos.append(SIMD3(line[i].x, 0, line[i].y)); nor.append(SIMD3(n.x * wide * s, 0, n.y * wide * s)); uv.append(SIMD2(0, s)) }
            if i > 0 { let k = at + UInt32(i) * 2; idx += [k - 2, k - 1, k, k, k - 1, k + 1] }
        }
    }
}

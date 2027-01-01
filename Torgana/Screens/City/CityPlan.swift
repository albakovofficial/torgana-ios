import Foundation

// «Город» (1.01.2027): настоящие дома, улицы, парки и вода вокруг человека — открытая карта OpenStreetMap.
// Карту берём квадратами примерно по километру (CityCell): наружу уходит только номер квадрата, не точное место.

/// Метры от начала города: x — на восток, y — на юг (ось z сцены).
typealias Meters = SIMD2<Float>

/// Плоская карта вокруг начальной точки: в пределах десятков километров ошибка незаметна.
struct CityGrid: Sendable, Equatable {
    let lat: Double, lng: Double
    private var k: Double { cos(lat * .pi / 180) * 111_320 }

    func meters(_ la: Double, _ ln: Double) -> Meters { Meters(Float((ln - lng) * k), Float((lat - la) * 111_132)) }
    func degrees(_ m: Meters) -> (lat: Double, lng: Double) { (lat - Double(m.y) / 111_132, lng + Double(m.x) / k) }
}

/// Квадрат карты: 0,01° широты на 0,015° долготы.
struct CityCell: Hashable, Sendable {
    let i: Int, j: Int
    static let dLat = 0.01, dLng = 0.015

    init(i: Int, j: Int) { self.i = i; self.j = j }
    init(lat: Double, lng: Double) { i = Int((lat / Self.dLat).rounded(.down)); j = Int((lng / Self.dLng).rounded(.down)) }

    var south: Double { Double(i) * Self.dLat }
    var west: Double { Double(j) * Self.dLng }
    var key: String { "\(i)_\(j)" }

    func rect(_ g: CityGrid) -> (min: Meters, max: Meters) {
        let a = g.meters(south + Self.dLat, west), b = g.meters(south, west + Self.dLng)
        return (a, b)
    }

    /// Квадраты не дальше r метров от точки, ближние — первыми.
    static func around(_ p: Meters, r: Float, grid: CityGrid) -> [CityCell] {
        let c = grid.degrees(p), mid = CityCell(lat: c.lat, lng: c.lng)
        var out: [(CityCell, Float)] = []
        for di in -2...2 {
            for dj in -2...2 {
                let cell = CityCell(i: mid.i + di, j: mid.j + dj), q = cell.rect(grid)
                let far = CityShape.length(pointwiseMax(Meters(0, 0), pointwiseMax(q.min - p, p - q.max)))
                if far <= r { out.append((cell, far)) }
            }
        }
        return out.sorted { $0.1 < $1.1 }.map(\.0)
    }

    /// Запрос к карте (Overpass QL).
    var query: String {
        let f = { (v: Double) in String(format: "%.4f", locale: Locale(identifier: "en_US_POSIX"), v) }
        let b = "(\(f(south)),\(f(west)),\(f(south + Self.dLat)),\(f(west + Self.dLng)))"
        let what = ["way[\"building\"]", "relation[\"building\"]", "way[\"highway\"]", "way[\"leisure\"=\"park\"]", "relation[\"leisure\"=\"park\"]",
                    "way[\"landuse\"=\"forest\"]", "way[\"natural\"=\"wood\"]", "way[\"natural\"=\"water\"]", "relation[\"natural\"=\"water\"]"]
        return "[out:json][timeout:25];(" + what.map { $0 + b + ";" }.joined() + ");out tags geom;"
    }
}

/// Контур с дырами (двор внутри дома, остров на реке).
struct CityArea: Sendable {
    var outer: [Meters]
    var holes: [[Meters]] = []
}

struct CityHouse: Sendable {
    let area: CityArea
    let height: Float
    let seed: Int
    var center: Meters { area.outer.reduce(Meters(0, 0), +) / Float(max(1, area.outer.count)) }
}

struct CityStreet: Sendable {
    let line: [Meters]
    /// Ширина на рисунке; 0 — дорожка: не рисуем, но идти по ней можно.
    let width: Float
    let walk: Bool
}

/// Всё, что есть в квадрате, — уже в метрах.
struct CityPlan: Sendable {
    var houses: [CityHouse] = []
    var streets: [CityStreet] = []
    var parks: [CityArea] = []
    var water: [CityArea] = []
}

// MARK: - Разбор ответа карты

private struct OSMAnswer: Decodable {
    struct Point: Decodable { let lat: Double, lon: Double }
    struct Member: Decodable { let type: String; let role: String?; let geometry: [Point?]? }
    struct Element: Decodable { let type: String; let id: Int; let tags: [String: String]?; let geometry: [Point?]?; let members: [Member]? }
    let elements: [Element]
    /// Сервер не успел: ответ придёт с пояснением вместо данных.
    let remark: String?
}

extension CityPlan {
    enum Failure: Error { case unfinished }

    init(json: Data, cell: CityCell, grid: CityGrid) throws {
        let a = try JSONDecoder().decode(OSMAnswer.self, from: json)
        if a.elements.isEmpty, a.remark != nil { throw Failure.unfinished }
        let box = cell.rect(grid)
        for e in a.elements {
            guard let tags = e.tags else { continue }
            if let kind = tags["highway"] {
                guard let line = Self.points(e.geometry, grid), line.count > 1, let s = Self.street(kind, tags) else { continue }
                streets.append(CityStreet(line: line, width: s.width, walk: s.walk))
                continue
            }
            for area in Self.areas(e, grid) {
                if let b = tags["building"] {
                    let house = CityHouse(area: area, height: Self.height(b, tags), seed: abs(e.id % 61))
                    // Дом на границе рисует один квадрат — тот, где его середина.
                    let c = house.center
                    if c.x >= box.min.x, c.x < box.max.x, c.y >= box.min.y, c.y < box.max.y { houses.append(house) }
                } else if let cut = CityShape.clip(area, box.min, box.max) {
                    if tags["natural"] == "water" { water.append(cut) } else { parks.append(cut) }
                }
            }
        }
    }

    private static func points(_ g: [OSMAnswer.Point?]?, _ grid: CityGrid) -> [Meters]? {
        g?.compactMap { p in p.map { grid.meters($0.lat, $0.lon) } }
    }

    private static func areas(_ e: OSMAnswer.Element, _ grid: CityGrid) -> [CityArea] {
        if e.type == "way" {
            guard let p = points(e.geometry, grid), let ring = CityShape.ring(p) else { return [] }
            return [CityArea(outer: ring)]
        }
        let parts = { (role: String) in
            CityShape.stitch((e.members ?? []).filter { $0.type == "way" && ($0.role ?? "") == role }.compactMap { points($0.geometry, grid) })
        }
        var out = parts("outer").map { CityArea(outer: $0) }
        for hole in parts("inner") {
            if let i = out.firstIndex(where: { CityShape.contains($0.outer, hole[0]) }) { out[i].holes.append(hole) }
        }
        return out
    }

    private static func street(_ kind: String, _ tags: [String: String]) -> (width: Float, walk: Bool)? {
        if tags["area"] == "yes" { return nil }
        let under = tags["tunnel"] != nil && tags["tunnel"] != "no"
        switch kind.replacingOccurrences(of: "_link", with: "") {
        case "motorway", "trunk": return under ? nil : (22, false)
        case "primary": return (under ? 0 : 18, true)
        case "secondary": return (under ? 0 : 15, true)
        case "tertiary": return (under ? 0 : 12, true)
        case "residential", "unclassified", "living_street", "road": return (under ? 0 : 9, true)
        case "pedestrian": return (under ? 0 : 7, true)
        case "service", "footway", "path", "steps", "track", "cycleway": return (0, tags["foot"] != "no" && tags["access"] != "private")
        default: return nil
        }
    }

    /// Высота: как записана; нет — по этажам; нет и их — обычная для такого дома.
    private static func height(_ kind: String, _ tags: [String: String]) -> Float {
        let num = { (s: String?) -> Float? in s.flatMap { Float($0.replacingOccurrences(of: ",", with: ".").prefix { $0.isNumber || $0 == "." }) } }
        if let h = num(tags["height"]), h > 1 { return min(h, 420) }
        if let n = num(tags["building:levels"]), n > 0 { return min(n * 3.2 + 1.2, 420) }
        switch kind {
        case "garage", "garages", "shed", "kiosk", "roof", "hut", "service": return 3.2
        case "house", "detached", "bungalow", "cabin", "semidetached_house", "terrace": return 6.5
        case "apartments", "dormitory", "hotel": return 16
        case "church", "cathedral", "temple", "mosque": return 20
        default: return 9
        }
    }
}

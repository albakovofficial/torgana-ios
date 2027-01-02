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

/// Кусок города на экране: прямоугольник, повёрнутый вместе с камерой.
struct CityFrame: Sendable {
    var center: Meters, half: Meters, yaw: Float
    private var right: Meters { Meters(cos(yaw), -sin(yaw)) }
    private var down: Meters { Meters(sin(yaw), cos(yaw)) }
    var corners: [Meters] { [(-1, -1), (1, -1), (1, 1), (-1, 1)].map { center + right * (half.x * $0.0) + down * (half.y * $0.1) } }

    func touches(_ lo: Meters, _ hi: Meters) -> Bool {
        let c = (lo + hi) / 2 - center, h = (hi - lo) / 2, x = right, y = down
        let dx = abs(c.x * x.x + c.y * x.y), dy = abs(c.x * y.x + c.y * y.y)
        return dx < half.x + abs(h.x * x.x) + abs(h.y * x.y) && dy < half.y + abs(h.x * y.x) + abs(h.y * y.y)
    }

    func holds(_ p: Meters) -> Bool { touches(p, p) }
    func grown(_ k: Float) -> CityFrame { CityFrame(center: center, half: half * k, yaw: yaw) }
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

    /// Квадраты, которые попадают на экран (рамка — в метрах, повёрнута вместе с камерой), ближние к взгляду — первыми.
    static func seen(_ f: CityFrame, grid: CityGrid) -> [CityCell] {
        let pts = f.corners.map { grid.degrees($0) }, la = pts.map(\.lat), ln = pts.map(\.lng)
        let a = CityCell(lat: la.min()!, lng: ln.min()!), b = CityCell(lat: la.max()!, lng: ln.max()!)
        var out: [(CityCell, Float)] = []
        for i in a.i...min(b.i, a.i + 12) {
            for j in a.j...min(b.j, a.j + 12) {
                let c = CityCell(i: i, j: j), q = c.rect(grid)
                guard f.touches(q.min, q.max) else { continue }
                out.append((c, CityShape.length(pointwiseMax(Meters(0, 0), pointwiseMax(q.min - f.center, f.center - q.max)))))
            }
        }
        return out.sorted { $0.1 < $1.1 }.prefix(36).map(\.0)
    }

    /// Квадраты не дальше r метров от точки — для пути.
    static func around(_ p: Meters, r: Float, grid: CityGrid) -> [CityCell] { seen(CityFrame(center: p, half: Meters(r, r), yaw: 0), grid: grid) }

    /// Запрос к карте (Overpass QL).
    var query: String {
        let f = { (v: Double) in String(format: "%.4f", locale: Locale(identifier: "en_US_POSIX"), v) }
        let b = "(\(f(south)),\(f(west)),\(f(south + Self.dLat)),\(f(west + Self.dLng)))"
        let ways = ["way[\"building\"]", "way[\"building:part\"]", "way[\"highway\"]", "way[\"leisure\"=\"park\"]", "way[\"landuse\"=\"forest\"]", "way[\"natural\"=\"wood\"]",
                    "way[\"natural\"=\"water\"]", "way[\"natural\"=\"tree_row\"]", "node[\"natural\"=\"tree\"]", "node[\"station\"=\"subway\"]", "node[\"highway\"=\"crossing\"]"]
        // Дома с дворами, реки и большие парки записаны из кусков; куски сервер отдаёт только при полном ответе (без слова tags).
        let whole = ["relation[\"building\"]", "relation[\"leisure\"=\"park\"]", "relation[\"natural\"=\"water\"]"]
        let all = { (w: [String]) in "(" + w.map { $0 + b + ";" }.joined() + ");" }
        return "[out:json][timeout:25];" + all(ways) + "out tags geom;" + all(whole) + "out geom;"
    }
}

/// Контур с дырами (двор внутри дома, остров на реке).
struct CityArea: Sendable {
    var outer: [Meters]
    var holes: [[Meters]] = []
}

/// Крыша: плоская, шатёр, купол, луковица или скатная (конёк вдоль дома).
enum CityRoof: Sendable { case flat, point, dome, onion, ridge(hip: Bool) }

struct CityHouse: Sendable {
    let area: CityArea
    var height: Float
    let seed: Int
    /// Часть большого здания может начинаться не с земли: башня стоит на крыше, арка висит над проездом.
    var base: Float = 0
    var roof = CityRoof.flat
    /// Сколько метров сверху занимает крыша.
    var cap: Float = 0
    var gold = false
    var number: String?
    var center: Meters { area.outer.reduce(Meters(0, 0), +) / Float(max(1, area.outer.count)) }
}

struct CityStreet: Sendable {
    let line: [Meters]
    /// Ширина на рисунке; 0 — под землёй: не рисуем, но идти по ней можно.
    let width: Float
    let walk: Bool
    var name: String?
    var rank = Rank.street
    /// Разметка для шейдера: число полос, у односторонней дороги ещё +20; 0 — без разметки.
    var code: Float = 0

    enum Rank: Int, Sendable, Comparable {
        case highway, first, second, third, street, square, yard, foot
        static func < (a: Rank, b: Rank) -> Bool { a.rawValue < b.rawValue }

        init?(_ kind: String) {
            switch kind.replacingOccurrences(of: "_link", with: "") {
            case "motorway", "trunk": self = .highway
            case "primary": self = .first
            case "secondary": self = .second
            case "tertiary": self = .third
            case "residential", "unclassified", "living_street", "road": self = .street
            case "pedestrian": self = .square
            case "service": self = .yard
            case "footway", "path", "steps", "track", "cycleway", "sidewalk": self = .foot
            default: return nil
            }
        }
    }
}

/// Всё, что есть в квадрате, — уже в метрах.
struct CityPlan: Sendable {
    var houses: [CityHouse] = []
    var streets: [CityStreet] = []
    var parks: [CityArea] = []
    var water: [CityArea] = []
    var trees: [Meters] = []
    var stations: [CitySpot] = []
    var crossings: [Meters] = []
    var grounds: [(kind: Ground, area: CityArea)] = []
    var rails: [[Meters]] = []

    /// Чем занята земля: без этого площадь или стадион — просто пустое место.
    enum Ground: String, Sendable { case grass, plaza, pitch, parking }
}

/// Подпись в точке: станция метро, номер дома.
struct CitySpot: Sendable, Equatable {
    let text: String
    let at: Meters
    var height: Float = 0
}

// MARK: - Разбор карты

/// Один предмет открытой карты — откуда бы он ни пришёл: из файла города в приложении или с сервера.
struct CityPiece: Sendable {
    enum Kind: UInt8, Sendable { case point, way, whole }
    let id: Int
    let kind: Kind
    let tags: [String: String]
    /// Линии предмета; у дома с двором или реки их несколько, inner — дыра.
    let lines: [(points: [Meters], inner: Bool)]
}

/// Ответ сервера карты.
private struct OSMAnswer: Decodable {
    struct Point: Decodable { let lat: Double, lon: Double }
    struct Member: Decodable { let type: String; let role: String?; let geometry: [Point?]? }
    struct Element: Decodable { let type: String; let id: Int; let lat: Double?, lon: Double?; let tags: [String: String]?; let geometry: [Point?]?; let members: [Member]? }
    let elements: [Element]
    /// Сервер не успел: ответ придёт с пояснением вместо данных.
    let remark: String?
}

extension CityPlan {
    enum Failure: Error { case unfinished }

    init(json: Data, cell: CityCell, grid: CityGrid) throws {
        let a = try JSONDecoder().decode(OSMAnswer.self, from: json)
        if a.elements.isEmpty, a.remark != nil { throw Failure.unfinished }
        let line = { (g: [OSMAnswer.Point?]?) in (g ?? []).compactMap { p in p.map { grid.meters($0.lat, $0.lon) } } }
        self.init(a.elements.compactMap { e in
            guard let tags = e.tags else { return nil }
            switch e.type {
            case "node": return e.lat.flatMap { la in e.lon.map { CityPiece(id: e.id, kind: .point, tags: tags, lines: [([grid.meters(la, $0)], false)]) } }
            case "way": return CityPiece(id: e.id, kind: .way, tags: tags, lines: [(line(e.geometry), false)])
            default:
                let m = (e.members ?? []).filter { $0.type == "way" && ["outer", "inner", ""].contains($0.role ?? "") }
                return CityPiece(id: e.id, kind: .whole, tags: tags, lines: m.map { (line($0.geometry), $0.role == "inner") })
            }
        }, cell: cell, grid: grid)
    }

    init(_ pieces: [CityPiece], cell: CityCell, grid: CityGrid) {
        let box = cell.rect(grid)
        let mine = { (c: Meters) in c.x >= box.min.x && c.x < box.max.x && c.y >= box.min.y && c.y < box.max.y }
        var parts: [CityHouse] = []
        for e in pieces {
            guard let first = e.lines.first?.points, !first.isEmpty else { continue }
            let tags = e.tags
            if e.kind == .point {
                let p = first[0]
                if tags["natural"] == "tree" { if mine(p) { trees.append(p) } } else if tags["highway"] == "crossing" { if mine(p) { crossings.append(p) } } else if tags["station"] != nil, let n = tags["name"], mine(p) { stations.append(CitySpot(text: n, at: p)) }
                continue
            }
            if tags["railway"] != nil { rails.append(first); continue }
            if tags["natural"] == "tree_row" {
                trees += CityShape.beads(first, step: 9).filter(mine)
                continue
            }
            if let kind = tags["highway"] {
                if first.count > 1, let s = Self.street(first, kind, tags) { streets.append(s) }
                continue
            }
            for area in Self.areas(e) {
                if let b = tags["building"] ?? tags["building:part"] {
                    let house = Self.house(area, b, tags, seed: abs(e.id % 61))
                    // Дом на границе рисует один квадрат — тот, где его середина. Части берём все: они нужны своему дому.
                    if tags["building"] == nil { if b != "no" { parts.append(house) } } else if mine(house.center) { houses.append(house) }
                } else if let cut = CityShape.clip(area, box.min, box.max) {
                    if let g = tags["ground"].flatMap(Ground.init) { grounds.append((g, cut)); continue }
                    if tags["natural"] == "water" { water.append(cut) } else { parks.append(cut) }
                }
            }
        }
        assemble(parts)
    }

    /// Дом, у которого описаны части, складываем из них; если частей мало — оставляем и сам дом, но не выше нижней из них.
    private mutating func assemble(_ parts: [CityHouse]) {
        guard !parts.isEmpty else { return }
        let spots = parts.map { ($0, $0.center, abs(CityShape.area($0.area.outer))) }
        var out: [CityHouse] = []
        for var h in houses {
            let lo = h.area.outer.reduce(h.area.outer[0]) { pointwiseMin($0, $1) }, hi = h.area.outer.reduce(h.area.outer[0]) { pointwiseMax($0, $1) }
            let own = spots.filter { $0.1.x >= lo.x && $0.1.x <= hi.x && $0.1.y >= lo.y && $0.1.y <= hi.y && CityShape.contains(h.area.outer, $0.1) }
            guard !own.isEmpty else { out.append(h); continue }
            let size = abs(CityShape.area(h.area.outer)), ground = own.filter { $0.0.base < 3 }.reduce(Float(0)) { $0 + $1.2 }
            if ground < size * 0.6 {
                h.height = min(h.height, max(6, own.map(\.0.height).min() ?? h.height))
                h.roof = .flat; h.cap = 0
                out.append(h)
            } else if let big = own.indices.max(by: { own[$0].2 < own[$1].2 }) {
                out += own.indices.map { var p = own[$0].0; if $0 == big { p.number = h.number }; return p }
                continue
            }
            out += own.map(\.0)
        }
        houses = out
    }

    private static func house(_ area: CityArea, _ kind: String, _ tags: [String: String], seed: Int) -> CityHouse {
        var h = CityHouse(area: area, height: height(kind, tags), seed: seed)
        h.number = tags["addr:housenumber"]?.replacingOccurrences(of: #"\s*лит\.?\s*"#, with: "", options: .regularExpression)   // «25 литА» → «25А»
        h.base = min(h.height - 0.5, number(tags["min_height"]) ?? number(tags["building:min_level"]).map { $0 * 3.2 } ?? 0)
        let c = h.center, r = area.outer.map { CityShape.length($0 - c) }.reduce(0, +) / Float(area.outer.count)
        let round = area.holes.isEmpty && abs(CityShape.area(area.outer)) > 1.2 * r * r
        let own = number(tags["roof:height"])
        switch tags["roof:shape"] {
        case "pyramidal", "cone", "spire", "tented", "conical": if round { h.roof = .point; h.cap = own ?? r * 1.1 }
        case "dome", "round": if round, area.outer.count > 6 { h.roof = .dome; h.cap = own ?? r }
        case "onion": if round { h.roof = .onion; h.cap = own ?? r * 2.2 }
        case "gabled", "hipped", "half-hipped", "gambrel", "mansard": if area.outer.count == 4, area.holes.isEmpty { h.roof = .ridge(hip: tags["roof:shape"] != "gabled"); h.cap = own ?? min(4, r * 0.45) }
        default: break
        }
        h.cap = min(h.cap, max(0, h.height - h.base - 0.5))
        let paint = (tags["roof:colour"] ?? tags["building:colour"] ?? "").lowercased() + (tags["roof:material"] ?? "")
        // Купола часто записаны стопкой дисков, поэтому золото — по краске и месту наверху, а не по форме. Жёлтый дом золотым не делаем.
        let raised = switch h.roof { case .dome, .onion: true; default: h.base > 5 }
        h.gold = raised && Self.golden(paint) && abs(CityShape.area(area.outer)) < 400
        return h
    }

    private static func golden(_ s: String) -> Bool { ["gold", "ffd7", "ffcc", "daa5", "d4af", "ffd1", "ffdf", "e6c"].contains { s.contains($0) } }

    private static func number(_ s: String?) -> Float? { s.flatMap { Float($0.replacingOccurrences(of: ",", with: ".").prefix { $0.isNumber || $0 == "." }) } }

    static func areas(_ e: CityPiece) -> [CityArea] {
        if e.kind == .way { return CityShape.ring(e.lines[0].points).map { [CityArea(outer: $0)] } ?? [] }
        var out = CityShape.stitch(e.lines.filter { !$0.inner }.map(\.points)).map { CityArea(outer: $0) }
        for hole in CityShape.stitch(e.lines.filter(\.inner).map(\.points)) {
            if let i = out.firstIndex(where: { CityShape.contains($0.outer, hole[0]) }) { out[i].holes.append(hole) }
        }
        return out
    }

    /// Полоса — 3,3 метра. Сколько полос, обычно записано; нет — как у таких дорог бывает.
    private static func street(_ line: [Meters], _ kind: String, _ tags: [String: String]) -> CityStreet? {
        guard tags["area"] != "yes", let rank = CityStreet.Rank(kind) else { return nil }
        let under = tags["tunnel"] != nil && tags["tunnel"] != "no"
        if rank == .highway, under { return nil }
        let one = tags["oneway"] == "yes" || tags["oneway"] == "-1" || rank == .highway, link = kind.hasSuffix("_link")
        let usual: Float = switch rank { case _ where link: 1; case .highway: 3; case .first: one ? 2 : 4; case .second: one ? 2 : 3; default: one ? 1 : 2 }
        let lanes = min(8, max(1, (number(tags["lanes"]) ?? usual).rounded()))
        let width: Float = switch rank { case .street: 7; case .square: 6; case .yard: 4; case .foot: 2; default: max(5.5, lanes * 3.3 + 1) }
        let walk = switch rank { case .highway: false; case .yard, .foot: tags["foot"] != "no" && tags["access"] != "private"; default: true }
        var s = CityStreet(line: line, width: under || kind == "sidewalk" ? 0 : width, walk: walk, name: rank < .yard ? tags["name"] : nil, rank: rank)
        if rank < .street, lanes > 1 { s.code = lanes + (one ? 20 : 0) }
        return s
    }

    /// Высота: как записана; нет — по этажам; нет и их — обычная для такого дома.
    private static func height(_ kind: String, _ tags: [String: String]) -> Float {
        if let h = number(tags["height"]), h > 1 { return min(h, 420) }
        if let n = number(tags["building:levels"]), n > 0 { return min(n * 3.2 + 1.2, 420) }
        switch kind {
        case "garage", "garages", "shed", "kiosk", "roof", "hut", "service": return 3.2
        case "house", "detached", "bungalow", "cabin", "semidetached_house", "terrace": return 6.5
        case "apartments", "dormitory", "hotel": return 16
        case "church", "cathedral", "temple", "mosque": return 20
        default: return 9
        }
    }
}

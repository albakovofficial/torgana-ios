import SceneKit

/// Город сверху: то, что остаётся, когда дома уже не видны, — дороги, вода, парки, районы и кружки с числом товаров.
@MainActor
final class CityOver {
    let node = SCNNode()
    private let map = SCNNode(), names = SCNNode(), bunches = SCNNode()
    private var roads: [SCNNode?] = []
    private var areas: [(area: CityFar.Name, node: SCNNode, size: CGSize)] = []
    private var stations: [Meters] = []
    private var places: [CityPlace] = []
    private var groups: [(at: Meters, node: SCNNode)] = []
    private var level: Float = -1, side: Float = 0
    private(set) var ready = false

    /// С этой высоты товары собираются в кружки, а метро пропадает.
    static let bunch: Float = 2100, metro: Float = 4600
    /// Одна точка экрана в метрах города при высоте в один метр.
    private static let point: Float = 2 * CityLook.half / 850

    init() {
        for n in [map, names, bunches] { node.addChildNode(n) }
        map.isHidden = true
    }

    func set(_ far: CityFar?) {
        for n in [map, names] { n.childNodes.forEach { $0.removeFromParentNode() } }
        (roads, areas, stations, level, ready) = ([], [], [], -1, far != nil)
        guard let far else { return }
        for n in [CityInk.node(far.parks, CityInk.park), CityInk.node(far.water, CityInk.water)] { if let n { map.addChildNode(n) } }
        roads = far.roads.indices.map { k in
            let n = CityInk.node(far.roads[k], CityInk.far[k])
            n?.renderingOrder = 3 - k   // главные дороги — поверх остальных
            if let n { map.addChildNode(n) }
            return n
        }
        stations = far.stations.map(\.at)
        areas = far.areas.sorted { ($0.rank, $0.text) < ($1.rank, $1.text) }.map { a in
            let img = CityWords.draw(a.text, size: a.rank == 0 ? 19 : a.rank == 1 ? 15 : 13, ink: UIColor(hex: a.rank == 2 ? 0x9A9DA9 : 0xD5D7DE))
            let p = SCNPlane(width: img.size.width, height: img.size.height), n = SCNNode(geometry: p)
            p.materials = [CityInk.plain(img, depth: false)]
            n.constraints = [SCNBillboardConstraint()]
            n.renderingOrder = 9
            n.castsShadow = false
            n.simdPosition = SIMD3(a.at.x, 2, a.at.y)
            names.addChildNode(n)
            return (a, n, img.size)
        }
    }

    func set(_ list: [CityPlace]) { places = list; level = -1 }

    func look(_ l: CityLook) {
        let d = l.distance
        map.isHidden = d < 1450 || !ready
        map.opacity = CGFloat(CityLook.step(d, 1450...1950))
        for (k, r) in roads.enumerated() where k > 1 { r?.opacity = CGFloat(1 - CityLook.step(d, k == 3 ? 11_000...17_000 : 26_000...40_000)) }
        // Раскладываем заново, только когда высота заметно изменилась: надписи не мигают под пальцем.
        let now = (log2(d) * 2.5).rounded() / 2.5
        if now != level || abs(l.yaw - side) > 0.35 { level = now; side = l.yaw; arrange(pow(2, now), l.yaw) }
        for a in areas where !a.node.isHidden { a.node.simdScale = SIMD3(repeating: d * Self.point) }
        for g in groups { g.node.simdScale = SIMD3(repeating: d * Self.point) }
    }

    private func arrange(_ d: Float, _ yaw: Float) {
        let p = d * Self.point, right = Meters(cos(yaw), -sin(yaw)), down = Meters(sin(yaw), cos(yaw))
        var busy: [(Meters, Float)] = d < Self.metro ? stations.map { ($0, 34 * p) } : []
        for a in areas {
            let on = switch a.area.rank { case 0: d > 8000; case 1: d > 2300 && d < 32_000; default: d > 1700 && d < 8000 }
            let w = Float(a.size.width) * p / 2
            a.node.isHidden = !on || busy.contains { o in
                let v = o.0 - a.area.at
                return abs(v.x * right.x + v.y * right.y) < o.1 + w + 8 * p && abs(v.x * down.x + v.y * down.y) < 30 * p
            }
            if !a.node.isHidden { busy.append((a.area.at, w)) }
        }
        groups.forEach { $0.node.removeFromParentNode() }
        groups = d < Self.bunch ? [] : Self.group(places, 44 * p).map { at, n in
            let b = CityInk.bunch(n)
            b.simdPosition = SIMD3(at.x, 3, at.y)
            bunches.addChildNode(b)
            return (at, b)
        }
    }

    /// Места ближе r метров — один кружок; стоит посередине своих товаров.
    nonisolated static func group(_ list: [CityPlace], _ r: Float) -> [(Meters, Int)] {
        var out: [(sum: Meters, n: Int)] = []
        for p in list {
            let n = max(1, p.items.count), near = out.indices.min { CityShape.length(out[$0].sum / Float(out[$0].n) - p.at) < CityShape.length(out[$1].sum / Float(out[$1].n) - p.at) }
            if let k = near, CityShape.length(out[k].sum / Float(out[k].n) - p.at) < r { out[k].sum += p.at * Float(n); out[k].n += n } else { out.append((p.at * Float(n), n)) }
        }
        return out.map { ($0.sum / Float($0.n), $0.n) }
    }

    /// Кружок под пальцем.
    func bunch(near p: Meters, _ d: Float) -> Meters? {
        groups.map { ($0.at, CityShape.length($0.at - p)) }.filter { $0.1 < 30 * d * Self.point }.min { $0.1 < $1.1 }?.0
    }
}

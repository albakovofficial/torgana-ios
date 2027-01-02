import SceneKit

/// Город сверху: то, что остаётся, когда дома уже не видны, — дороги, вода, парки, районы и кружки с числом товаров.
@MainActor
final class CityOver {
    let node = SCNNode()
    private let map = SCNNode(), names = SCNNode(), bunches = SCNNode(), lines = SCNNode()
    private var roads: [SCNNode?] = []
    private var areas: [(area: CityFar.Name, node: SCNNode, size: CGSize)] = []
    private var stations: [Meters] = []
    private var signs: [[CitySign]] = []
    private var shown: [(sign: CitySign, node: SCNNode)] = []
    private var pictures: [String: UIImage] = [:]
    private var spot = Meters(0, 0), rank = -1
    private var places: [CityPlace] = []
    private var groups: [(at: Meters, node: SCNNode)] = []
    private var level: Float = -1, side: Float = 0
    private(set) var ready = false

    /// С этой высоты товары собираются в кружки, а метро пропадает.
    static let bunch: Float = 2100, metro: Float = 6500
    /// Одна точка экрана в метрах города при высоте в один метр.
    private static let point: Float = 2 * CityLook.half / 850

    init() {
        for n in [map, lines, names, bunches] { node.addChildNode(n) }
        map.isHidden = true
    }

    func set(_ far: CityFar?) {
        for n in [map, names, lines] { n.childNodes.forEach { $0.removeFromParentNode() } }
        (roads, areas, stations, level, ready) = ([], [], [], -1, far != nil)
        (signs, shown, rank, pictures) = (far?.signs ?? [], [], -1, [:])
        guard let far else { return }
        for n in [CityInk.node(far.parks, CityInk.park), CityInk.node(far.water, CityInk.water)] { if let n { map.addChildNode(n) } }
        roads = far.roads.indices.map { k in
            let n = CityInk.node(far.roads[k], CityInk.far[k])
            n?.renderingOrder = 4 - k   // главные дороги — поверх остальных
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

    func look(_ l: CityLook, me: Meters?) {
        let d = l.distance
        map.isHidden = d < 1450 || !ready
        map.opacity = CGFloat(CityLook.step(d, 1450...1950))
        for (k, r) in roads.enumerated() where k > 1 { r?.opacity = CGFloat(1 - CityLook.step(d, k == 4 ? 5500...8500 : k == 3 ? 11_000...17_000 : 26_000...40_000)) }
        if roads.count > 4 { roads[4]?.isHidden = d > 8500 }
        write(l)
        // Раскладываем заново, только когда высота заметно изменилась: надписи не мигают под пальцем.
        let now = (log2(d) * 2.5).rounded() / 2.5
        if now != level || abs(l.yaw - side) > 0.35 { level = now; side = l.yaw; arrange(pow(2, now), l.yaw, me) }
        for a in areas where !a.node.isHidden { a.node.simdScale = SIMD3(repeating: d * Self.point) }
        for g in groups { g.node.simdScale = SIMD3(repeating: d * Self.point) }
    }

    private func arrange(_ d: Float, _ yaw: Float, _ me: Meters?) {
        let p = d * Self.point, right = Meters(cos(yaw), -sin(yaw)), down = Meters(sin(yaw), cos(yaw))
        var busy: [(Meters, Float)] = d < Self.metro ? stations.map { ($0, 34 * p) } : []
        let heaps = d < Self.bunch ? [] : Self.group(places, 44 * p)
        busy += heaps.map { ($0.0, 20 * p) }   // название не прячется под кружком и под «Вы здесь»
        if let me { busy.append((me, 46 * p)) }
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
        groups = heaps.map { at, n in
            let b = CityInk.bunch(n)
            b.simdPosition = SIMD3(at.x, 3, at.y)
            bunches.addChildNode(b)
            return (at, b)
        }
    }

    /// Названия главных улиц: рисуем только те, что в кадре, и меняем набор с высотой.
    private func write(_ l: CityLook) {
        let d = l.distance, now = d < 2000 || d > 9000 || signs.isEmpty ? -1 : d < 4200 ? 0 : 1
        if now != rank || CityShape.length(l.target - spot) > d * 0.25 {
            rank = now
            spot = l.target
            var old = shown
            let want = now < 0 ? [] : signs[now].filter { CityShape.length($0.at - l.target) < d * 0.62 }
            shown = want.map { s in
                if let i = old.firstIndex(where: { $0.sign == s }) { return old.remove(at: i) }
                let img = pictures[s.text] ?? CityWords.draw(s.text, size: 20, ink: UIColor(hex: 0x9EA1AD)), n = CityWords.flat(img)
                pictures[s.text] = img
                n.simdPosition = SIMD3(s.at.x, 1.2, s.at.y)
                lines.addChildNode(n)
                return (s, n)
            }
            old.forEach { $0.node.removeFromParentNode() }
        }
        let right = Meters(cos(l.yaw), -sin(l.yaw)), base: Float = now == 0 ? 2900 : 5800, k = now < 0 ? 1 : CityFar.signScale[now] * min(1.35, max(0.72, d / base))
        for s in shown {
            let v = s.sign.dir.x * right.x + s.sign.dir.y * right.y < 0 ? -s.sign.dir : s.sign.dir
            s.node.eulerAngles.y = atan2(-v.y, v.x)
            s.node.simdScale = SIMD3(repeating: k * CitySign.size)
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

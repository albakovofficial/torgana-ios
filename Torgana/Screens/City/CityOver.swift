import SceneKit

/// Детали вида издалека, готовые для видеочипа. Строятся в стороне; после этого их трогает только главный поток.
struct CityFarShapes: @unchecked Sendable {
    let water, parks, rails: SCNGeometry?, roads: [SCNGeometry?]
    let signs: [[CitySign]], places: [CityMark]

    init(_ f: CityFar) {
        water = CityInk.shape(f.water); parks = CityInk.shape(f.parks); rails = CityInk.shape(f.rails)
        roads = f.roads.map(CityInk.shape)
        signs = f.signs; places = f.places
    }
}

/// Город сверху: улицы, вода и парки под квадратами — пока квадрат не готов, на его месте уже есть карта. И товары кружками.
@MainActor
final class CityOver {
    let node = SCNNode()
    private let map = SCNNode(), bunches = SCNNode(), ink: CityInk
    private var roads: [(rank: Int, node: SCNNode)] = []
    private var places: [CityPlace] = []
    private(set) var groups: [(at: Meters, node: SCNNode)] = []
    private var level: Float = -1
    private(set) var ready = false

    /// С этой высоты товары собираются в кружки.
    static let bunch: Float = 2000

    init(_ i: CityInk) {
        ink = i
        node.addChildNode(map)
        node.addChildNode(bunches)
    }

    /// Порядок слоёв — номером, а не высотой: земля −40, вода и парки, кромки всех дорог, затем полотно от мелких к главным.
    func set(_ far: CityFarShapes?) -> [SCNNode] {
        map.childNodes.forEach { $0.removeFromParentNode() }
        roads = []
        ready = far != nil
        guard let far else { return [] }
        var out = [CityInk.node(far.parks, ink.farParks, order: -39), CityInk.node(far.water, ink.farWater, order: -38), CityInk.node(far.rails, ink.farRails, order: -37)].compactMap { $0 }
        for k in far.roads.indices {
            guard let g = far.roads[k], let twin = g.copy() as? SCNGeometry else { continue }
            for n in [CityInk.node(twin, ink.farEdge[k], order: -30 - k), CityInk.node(g, ink.farRoad[k], order: -20 - k)].compactMap({ $0 }) { roads.append((k, n)); out.append(n) }
        }
        return out
    }

    func show(_ nodes: [SCNNode]) { nodes.forEach(map.addChildNode) }

    func set(_ list: [CityPlace]) { places = list; level = -1 }

    /// covered — все квадраты в кадре готовы: упрощённая карта под ними больше не нужна. Возвращает, поменялись ли кружки.
    func look(_ l: CityLook, covered: Bool) -> Bool {
        let d = l.distance
        map.isHidden = covered && d < CityLook.plates.upperBound
        for r in roads where r.rank > 1 { r.node.isHidden = d > (r.rank == 4 ? 8500 : r.rank == 3 ? 17_000 : 38_000) }
        let now = (log2(d) * 2.5).rounded() / 2.5, new = now != level
        if new { level = now; gather(pow(2, now) / d * l.point, d) }
        for g in groups { g.node.simdScale = SIMD3(repeating: l.point) }
        return new
    }

    private func gather(_ p: Float, _ d: Float) {
        groups.forEach { $0.node.removeFromParentNode() }
        groups = d < Self.bunch ? [] : Self.group(places, 46 * p).map { at, n in
            let b = ink.bunch(n)
            b.simdPosition = SIMD3(at.x, 4, at.y)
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
    func bunch(near p: Meters, _ l: CityLook) -> Meters? {
        groups.map { ($0.at, CityShape.length($0.at - p)) }.filter { $0.1 < 30 * l.point }.min { $0.1 < $1.1 }?.0
    }
}

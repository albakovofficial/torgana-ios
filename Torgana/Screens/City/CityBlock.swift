import Foundation

/// Готовый квадрат города: детали для рисования и улицы для пути. Собирается не на главном потоке.
struct CityBlock: Sendable {
    let cell: CityCell
    var houses = CityMesh(), roads = CityMesh(), parks = CityMesh(), trees = CityMesh(), water = CityMesh()
    var streets: [CityStreet] = []
    /// Середина, половина ширины и высота домов: по ним выбираем, с какой стороны смотреть на товар.
    var bulks: [SIMD4<Float>] = []

    /// clear — места товаров: дома в этом круге делаем низкими площадками, чтобы товар был виден и не стоял «в чужой квартире».
    init(cell: CityCell, plan: CityPlan, clear: [Meters], radius: Float) {
        self.cell = cell
        streets = plan.streets
        for h in plan.houses {
            let c = h.center
            let open = clear.contains { s in CityShape.length(s - c) < radius || CityShape.contains(h.area.outer, s) || h.area.outer.contains { CityShape.length($0 - s) < radius * 0.6 } }
            houses.house(h, height: open ? 1.2 : max(2.5, h.height))
            if !open, h.height > 9 {
                let r = h.area.outer.reduce(Float(0)) { max($0, CityShape.length($1 - c)) }
                bulks.append(SIMD4(c.x, c.y, r * 0.75, h.height))
            }
        }
        for s in plan.streets where s.width > 0 { roads.ribbon(s.line, width: s.width, y: 0.5) }
        var seed = UInt32(truncatingIfNeeded: cell.i &* 7919 &+ cell.j &* 104_729) | 1
        let rnd = { () -> Float in seed = seed &* 1_664_525 &+ 1_013_904_223; return Float(seed >> 8) / Float(1 << 24) }
        var left = 420
        for a in plan.parks {
            parks.flat(a, y: 0.25)
            let lo = a.outer.reduce(a.outer[0]) { pointwiseMin($0, $1) }, hi = a.outer.reduce(a.outer[0]) { pointwiseMax($0, $1) }
            let want = min(left, 160, Int(abs(CityShape.area(a.outer)) / 190))
            for _ in 0..<want {
                let p = Meters(lo.x + rnd() * (hi.x - lo.x), lo.y + rnd() * (hi.y - lo.y)), r = 3 + rnd() * 2.6
                guard CityShape.contains(a.outer, p), !a.holes.contains(where: { CityShape.contains($0, p) }),
                      !clear.contains(where: { CityShape.length($0 - p) < radius }) else { continue }
                trees.tree(p, r: r)
                left -= 1
            }
        }
        for a in plan.water { water.flat(a, y: 0.35) }
    }
}

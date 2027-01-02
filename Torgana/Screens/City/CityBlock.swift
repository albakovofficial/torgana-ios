import Foundation

/// Готовый квадрат города: детали для рисования и улицы для пути. Собирается не на главном потоке.
/// full — с объёмными домами, деревьями и дворами; иначе лёгкий: плоская карта со следами домов для взгляда сверху.
struct CityBlock: Sendable {
    let cell: CityCell
    let full: Bool
    /// Всё плоское одним куском, главные дороги с разметкой, следы домов.
    var flat = CityMesh(), grand = CityMesh(), main = CityMesh(), plates = CityMesh()
    var houses = CityMesh(), trees = CityMesh(), fine = CityMesh()
    var streets: [CityStreet] = []
    /// Подписи: улицы вдоль дорог, станции, номера на крышах.
    var signs: [CitySign] = []
    var stations: [CitySpot] = []
    var numbers: [CitySpot] = []
    /// Середина, половина ширины и высота домов: по ним выбираем, с какой стороны смотреть на товар.
    var bulks: [SIMD4<Float>] = []

    /// clear — места товаров: дома в этом круге делаем низкими площадками, чтобы товар был виден и не стоял «в чужой квартире».
    init(cell: CityCell, grid: CityGrid, plan: CityPlan, clear: [Meters], radius: Float, full: Bool = true) {
        self.cell = cell
        self.full = full
        streets = plan.streets
        stations = plan.stations
        for a in plan.parks { flat.tint(.park) { $0.flat(a, y: 0.1) } }
        for g in plan.grounds {
            let (t, y): (CityTint, Float) = switch g.kind { case .grass: (.grass, 0.15); case .plaza: (.plaza, 0.2); case .parking: (.parking, 0.25); case .pitch: (.pitch, 0.3) }
            flat.tint(t) { $0.flat(g.area, y: y) }
        }
        for a in plan.water { flat.tint(.water) { $0.flat(a, y: 0.36) } }
        for r in plan.rails { flat.tint(.rail) { $0.ribbon(r, width: 2.6, y: 0.43) } }
        let roads = CityRoads(plan.streets, crossings: full ? plan.crossings : [], yards: full)
        flat.add(roads.flat)
        (grand, main, fine) = (roads.grand, roads.main, roads.fine)
        for h in plan.houses where h.base < 1 { plates.flat(h.area, y: 1) }
        guard full else { return }
        let box = cell.rect(grid)
        signs = CitySign.along(plan.streets, in: box.min, box.max)
        for h in plan.houses {
            let c = h.center
            let open = clear.contains { s in CityShape.length(s - c) < radius || CityShape.contains(h.area.outer, s) || h.area.outer.contains { CityShape.length($0 - s) < radius * 0.6 } }
            if open, h.base > 1 { continue }   // башни и своды над расчищенным местом не висят в воздухе
            var low = h
            if open { low.cap = 0; low.roof = .flat }
            houses.house(low, height: open ? 1.2 : max(2.5, h.height))
            if let n = h.number, abs(CityShape.area(h.area.outer)) > 120 { numbers.append(CitySpot(text: n, at: CityShape.inside(h.area.outer, c), height: open ? 1.2 : max(2.5, h.height))) }
            if !open, h.height > 9 {
                let r = h.area.outer.reduce(Float(0)) { max($0, CityShape.length($1 - c)) }
                bulks.append(SIMD4(c.x, c.y, r * 0.75, h.height))
            }
        }
        var seed = UInt32(truncatingIfNeeded: cell.i &* 7919 &+ cell.j &* 104_729) | 1
        let rnd = { () -> Float in seed = seed &* 1_664_525 &+ 1_013_904_223; return Float(seed >> 8) / Float(1 << 24) }
        var left = 320
        let solid = plan.houses.filter { $0.base < 1 }.map { h in let c = h.center; return (h.area.outer, c, h.area.outer.reduce(Float(0)) { max($0, CityShape.length($1 - c)) }) }
        for a in plan.parks {
            let lo = a.outer.reduce(a.outer[0]) { pointwiseMin($0, $1) }, hi = a.outer.reduce(a.outer[0]) { pointwiseMax($0, $1) }
            let want = min(left, 120, Int(abs(CityShape.area(a.outer)) / 260))
            for _ in 0..<want {
                let p = Meters(lo.x + rnd() * (hi.x - lo.x), lo.y + rnd() * (hi.y - lo.y)), r = 2.6 + rnd() * 2.2
                guard CityShape.contains(a.outer, p), !a.holes.contains(where: { CityShape.contains($0, p) }),
                      !clear.contains(where: { CityShape.length($0 - p) < radius }),
                      !solid.contains(where: { CityShape.length($0.1 - p) < $0.2 && CityShape.contains($0.0, p) }) else { continue }
                trees.tree(p, r: r)
                left -= 1
            }
        }
        for p in plan.trees.prefix(700) where !clear.contains(where: { CityShape.length($0 - p) < radius }) { trees.tree(p, r: 2.2 + rnd() * 1.4) }
    }
}

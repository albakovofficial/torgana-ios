import Foundation

/// Метры от точки отсчёта: x — на восток, y — на юг.
typealias Meters = SIMD2<Float>

extension Meters {
    var length: Float { (x * x + y * y).squareRoot() }
}

/// Перевод градусов в метры вокруг точки, где открыли карту.
struct CityGrid: Sendable, Equatable {
    let lat: Double, lng: Double
    private var k: Double { cos(lat * .pi / 180) * 111_320 }

    func meters(_ la: Double, _ ln: Double) -> Meters { Meters(Float((ln - lng) * k), Float((lat - la) * 111_132)) }
    func degrees(_ m: Meters) -> (lat: Double, lng: Double) { (lat - Double(m.y) / 111_132, lng + Double(m.x) / k) }
}

/// Объявление на карте.
struct CityItem: Identifiable, Equatable {
    let card: ListingCard
    let place: String
    let at: Meters
    var id: Int { card.id }
    var price: String { VariantText.price(card.sale?.price ?? card.price, unit: card.priceUnit, from: card.variants?.priceFrom == true) }
}

/// Место на карте: одно объявление или несколько рядом.
struct CityPlace: Equatable {
    /// Круг — это и точность места: точный адрес продавца не показываем.
    static let radius: Float = 46
    let at: Meters
    let items: [CityItem]

    /// Объявления ближе полусотни метров друг к другу (одно метро, один дом) — одно место.
    static func group(_ items: [CityItem]) -> [CityPlace] {
        var spots: [(Meters, [CityItem])] = []
        for i in items {
            if let k = spots.firstIndex(where: { ($0.0 - i.at).length < radius * 2 }) { spots[k].1.append(i) } else { spots.append((i.at, [i])) }
        }
        return spots.map { CityPlace(at: $0.0, items: $0.1) }
    }

    /// Издалека: места ближе r метров — один кружок с числом, посередине своих товаров.
    static func bunch(_ list: [CityPlace], _ r: Float) -> [(at: Meters, count: Int)] {
        var out: [(sum: Meters, n: Int)] = []
        for p in list {
            let n = max(1, p.items.count), far = out.map { ($0.sum / Float($0.n) - p.at).length }, near = out.indices.min { far[$0] < far[$1] }
            if let k = near, far[k] < r { out[k].sum += p.at * Float(n); out[k].n += n } else { out.append((p.at * Float(n), n)) }
        }
        return out.map { ($0.sum / Float($0.n), $0.n) }
    }
}

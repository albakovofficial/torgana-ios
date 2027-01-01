import SwiftUI

/// Сцена «Города»: чья карта под товарами. Что на ней стоит и куда смотреть, решает CityModel — одинаково для обеих.
@MainActor
protocol CityStage: AnyObject {
    /// Камера остановилась на новом месте.
    var onMove: (Meters) -> Void { get set }
    var target: Meters { get }
    var distance: Float { get }
    func open(_ grid: CityGrid)
    func place(_ list: [CityPlace])
    func select(_ item: CityItem?)
    func setMe(_ p: Meters?, accuracy: Float)
    func aim(_ p: Meters, _ d: Float?, seconds: Double)
    func overview(_ me: Meters, _ thing: Meters?, seconds: Double)
    func face(_ p: Meters)
    func clear()
}

extension CityStage {
    func aim(_ p: Meters, seconds: Double) { aim(p, nil, seconds: seconds) }
}

/// Место на карте: одно объявление или несколько рядом.
struct CityPlace {
    /// Круг — это и точность места: точный адрес продавца не показываем.
    static let radius: Float = 46
    let at: Meters
    let items: [CityItem]
}

/// Чья карта: наша (дома рисуем сами) или Яндекс — проба для сравнения (1.01.2027).
enum CityMaker: String, CaseIterable {
    case ours = "Наша", yandex = "Яндекс"

    @MainActor var stage: any CityStage { self == .ours ? CityScene() : YandexStage() }
}

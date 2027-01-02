import XCTest
@testable import Torgana

/// «Город» на карте Яндекса: градусы и метры сходятся, товары собираются в места и кружки, модели читаются.
final class CityTests: XCTestCase {
    func testDegreesAndMeters() {
        let g = CityGrid(lat: 59.935, lng: 30.325)
        for (la, lo) in [(59.935, 30.325), (59.905, 30.513), (55.7558, 37.6173), (43.585, 39.723)] {
            let d = g.degrees(g.meters(la, lo))
            XCTAssertEqual(d.lat, la, accuracy: 0.00002)
            XCTAssertEqual(d.lng, lo, accuracy: 0.00004)
        }
        XCTAssertEqual(g.meters(59.945, 30.325).y, -1111, accuracy: 2, "север — вверх")
    }

    /// Издалека товары рядом — одним кружком с общим числом.
    func testBunches() {
        let place = { (x: Float) in CityPlace(at: Meters(x, 0), items: []) }
        let b = CityPlace.bunch([place(0), place(50), place(900)], 200)
        XCTAssertEqual(b.map(\.count), [2, 1])
        XCTAssertEqual(b[0].at.x, 25, accuracy: 0.1)
        XCTAssertTrue(CityPlace.bunch([], 200).isEmpty)
    }

    /// Модель для карты Яндекса — целый файл glTF: заголовок, длина и обе части на месте.
    @MainActor func testModelsForEverySection() throws {
        for id in ["dogs", "furniture", "jewelry", "gadgets", "phones", "cars", "coins", "vacancies", "такого раздела нет"] {
            for dark in [true, false] {
                let d = try XCTUnwrap(CityModels.glb(id, size: 42, dark: dark), id), word = { (at: Int) in d.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: at, as: UInt32.self) } }
                XCTAssertEqual(word(0), 0x4654_6C67, id)
                XCTAssertEqual(Int(word(8)), d.count, id)
                let head = Int(word(12)), json = try JSONSerialization.jsonObject(with: d[20..<(20 + head)]) as? [String: Any]
                XCTAssertEqual((json?["meshes"] as? [Any])?.count, 1, id)
                XCTAssertEqual(Int(word(20 + head)) + 28 + head, d.count, id)
            }
        }
    }

    @MainActor func testPicturesOnMap() {
        for dark in [true, false] {
            XCTAssertGreaterThan(CityInk.card("8 500 ₽", nil, dark: dark).size.height, 150)
            XCTAssertGreaterThan(CityInk.person("Вы здесь", dark: dark).size.width, 60)
            XCTAssertGreaterThan(CityInk.bunch(120, dark: dark).size.width, CityInk.bunch(1, dark: dark).size.width)
        }
    }
}

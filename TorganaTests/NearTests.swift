import XCTest
@testable import Torgana

/// «Рядом»: ответ сервера (lib/near.js) разбирается, расстояние подписано как на сайте.
final class NearTests: XCTestCase {
    private func card(km: Double?) throws -> ListingCard {
        let k = km.map { "\($0)" } ?? "null"
        return try JSONDecoder().decode(ListingCard.self, from: Data(#"{"id":1,"title":"Стол","price":1000,"km":\#(k)}"#.utf8))
    }

    func testDistanceText() throws {
        for (km, text) in [(0.0, "рядом"), (0.9, "≈ 900 м"), (1.0, "≈ 1 км"), (7.4, "≈ 7,4 км"), (23.7, "≈ 24 км")] { XCTAssertEqual(try card(km: km).kmText, text) }
        XCTAssertNil(try card(km: nil).kmText)
        XCTAssertNil(try JSONDecoder().decode(ListingCard.self, from: Data(#"{"id":1,"title":"Стол"}"#.utf8)).kmText)
    }

    func testResponse() throws {
        let json = #"{"place":{"city":"Назрань","metro":"","by":"city","known":true,"at":{"lat":43.2,"lng":44.8}},"km":50,"stops":[3,10],"total":3,"cities":2,"radar":{"w":350,"h":244,"rx":156,"ry":111,"rings":[0.5,1],"towns":[{"name":"Магас","n":2,"km":7,"dx":210,"dy":160,"x":220,"y":182,"w":74}]},"groups":[{"id":"city","total":1,"items":[{"id":1,"title":"Стол","km":null}]},{"id":"towns","total":2,"items":[{"id":2,"title":"Диван","km":7.4}]}]}"#
        let r = try JSONDecoder().decode(NearResponse.self, from: Data(json.utf8))
        XCTAssertEqual(r.groups.map(\.id), ["city", "towns"])
        XCTAssertEqual(r.radar.towns.first?.name, "Магас")
        XCTAssertEqual(r.groups[1].items[0].kmText, "≈ 7,4 км")
    }

    func testAskSendsOnlyWhatIsNeeded() throws {
        let body = try JSONSerialization.jsonObject(with: JSONEncoder().encode(NearAsk(city: "Казань", km: 50, category: ""))) as? [String: Any]
        XCTAssertEqual(Set(body?.keys.map { $0 } ?? []), ["city", "km", "category"])
    }

    /// 26.12: место определяют один раз — новый запуск берёт его с iPhone и сразу спрашивает сервер по нему.
    @MainActor func testPlaceIsRemembered() {
        let d = UserDefaults.standard, was = d.array(forKey: "nearHere")
        defer { d.set(was, forKey: "nearHere") }
        d.set([59.86, 30.27], forKey: "nearHere")
        let m = NearModel()
        XCTAssertEqual(m.here, Spot(lat: 59.86, lng: 30.27))
        XCTAssertEqual(m.ask(city: "Москва").lat, 59.86)
        m.cityChanged()
        XCTAssertNil(NearModel().here)
    }

    /// Место объявления: туда и обратно, как на сервере; без места — null, а не пропуск (иначе сервер оставил бы прежнее).
    func testEditorPlaceJSON() {
        let p = EditorPlace(text: "Невский проспект", spot: Spot(lat: 59.934, lng: 30.335))
        XCTAssertEqual(EditorPlace(json: p.json), p)
        XCTAssertEqual(EditorPlace().json["point"], .null)
        XCTAssertTrue(EditorPlace(json: ["district": .null]).isEmpty)
    }
}

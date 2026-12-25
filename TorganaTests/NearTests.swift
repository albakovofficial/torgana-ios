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
}

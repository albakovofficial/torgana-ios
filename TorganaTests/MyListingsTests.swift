import XCTest
@testable import Torgana

// 2.3: «Объявления · Черновики · Архив» — ссылки, разделы Архива, черновики с сервера.
@MainActor
final class MyListingsTests: XCTestCase {
    private func listings(_ json: String) throws -> [MyListing] { try JSONDecoder().decode([MyListing].self, from: Data(json.utf8)) }

    func testLinksOpenTheRightPart() {
        let s = MyListingsStore()
        XCTAssertTrue(s.open("drafts")); XCTAssertEqual(s.tab, .drafts)
        XCTAssertTrue(s.open("sold")); XCTAssertEqual(s.tab, .archive); XCTAssertEqual(s.kind, .sold)
        XCTAssertTrue(s.open("archived")); XCTAssertEqual(s.kind, .archived)
        XCTAssertTrue(s.open("pending")); XCTAssertEqual(s.tab, .live); XCTAssertEqual(s.status, .pending)
        XCTAssertFalse(s.open("нет такого"))
        XCTAssertEqual(SiteLink.resolve("/new?draft=5"), .tab(.post, [], list: "5"))
        XCTAssertEqual(SiteLink.resolve("/new"), .tab(.post, []))
    }

    func testArchiveKeepsSoldOffAndExpired() throws {
        let s = MyListingsStore()
        s.items = try listings(#"[{"id":1,"title":"А","status":"active"},{"id":2,"title":"Б","status":"sold"},{"id":3,"title":"В","status":"archived","expiresAt":1000},{"id":4,"title":"Г","status":"archived","expiresAt":99999999999999},{"id":5,"title":"Д","status":"archived"}]"#)
        XCTAssertEqual(s.count(MyTab.live), 1)
        XCTAssertEqual(s.count(MyTab.archive), 4)
        XCTAssertEqual(s.archived(.expired).map(\.id), [3])
        XCTAssertEqual(s.archived(.off).map(\.id), [4, 5])
        XCTAssertEqual(s.kinds, [.archived, .off, .expired, .sold])
        XCTAssertEqual(s.statuses, [.active], "пустых статусов не показываем")
    }

    func testDraftItemName() throws {
        let d = try JSONDecoder().decode(DraftItem.self, from: Data(#"{"id":7,"title":"","section":"Велосипеды","photo":null,"price":null,"filled":1,"steps":5,"left":["фото"],"updatedAt":1,"expiresAt":2}"#.utf8))
        XCTAssertEqual(d.name, "Без названия · Велосипеды")
        XCTAssertNil(d.priceText)
    }

    func testVariantsComeBackFromServerDraft() throws {
        let x = try JSONDecoder().decode(JSONValue.self, from: Data(#"{"items":[{"color":"Белый","photos":["a.jpg"],"sizes":[{"v":"M","price":1200,"qty":3},{"v":"L","out":true}]}]}"#.utf8))
        let v = try XCTUnwrap(VariantDraft(json: x))
        XCTAssertTrue(v.on)
        XCTAssertEqual(v.items[0].photos, ["a.jpg"])
        XCTAssertEqual(v.items[0].sizes[0].price, "1200")
        XCTAssertEqual(v.items[0].sizes[0].qty, "3")
        XCTAssertTrue(v.items[0].sizes[1].out)
        XCTAssertNil(VariantDraft(json: .null))
    }
}

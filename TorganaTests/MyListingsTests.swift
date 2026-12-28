import XCTest
@testable import Torgana

// 2.3: «Объявления · Черновики · Архив» — ссылки, разделы Архива, черновики с сервера.
@MainActor
final class MyListingsTests: XCTestCase {
    private func listings(_ json: String) throws -> [MyListing] { try JSONDecoder().decode([MyListing].self, from: Data(json.utf8)) }

    func testLinksOpenTheRightPart() {
        XCTAssertEqual(MyPlace(key: "drafts")?.tab, .drafts)
        XCTAssertEqual(MyPlace(key: "sold")?.tab, .archive)
        XCTAssertEqual(MyPlace(key: "sold")?.kind, .sold)
        XCTAssertEqual(MyPlace(key: "archived")?.kind, .archived)
        XCTAssertEqual(MyPlace(key: "pending")?.tab, .live)
        XCTAssertEqual(MyPlace(key: "pending")?.status, .pending)
        XCTAssertNil(MyPlace(key: "нет такого"))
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
        XCTAssertEqual(s.kinds(.archived), [.archived, .off, .expired, .sold])
        XCTAssertEqual(s.statuses(.active), [.active], "пустых статусов не показываем")
    }

    /// 28.12: отклонённое насовсем — отдельно от того, что нужно исправить.
    func testDeclinedApartFromToFix() throws {
        let s = MyListingsStore()
        s.items = try listings(#"[{"id":1,"title":"А","status":"rejected"},{"id":2,"title":"Б","status":"rejected","rejectFinal":true}]"#)
        XCTAssertEqual(s.shown(.rejected).map(\.id), [1])
        XCTAssertEqual(s.shown(.declined).map(\.id), [2])
        XCTAssertEqual(s.toFix.map(\.id), [1])
        XCTAssertEqual(s.statuses(.active), [.active, .rejected, .declined])
        XCTAssertEqual(MyPlace(key: "declined")?.status, .declined)
        XCTAssertEqual(SiteLink.resolve("/admin?status=declined"), .push(.admin(.listings(.declined))))
    }

    /// Поддержка удалила сообщение: ответ сервера несёт его номер; без поля — как раньше.
    func testSupportGone() throws {
        XCTAssertEqual(try JSONDecoder().decode(SupportData.self, from: Data(#"{"messages":[],"gone":[3,4]}"#.utf8)).gone, [3, 4])
        XCTAssertNil(try JSONDecoder().decode(SupportData.self, from: Data(#"{"messages":[]}"#.utf8)).gone)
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

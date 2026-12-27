import XCTest
@testable import Torgana

// Быстрый вход (2.4): последние ответы сервера на диске — экран при запуске не ждёт сеть.
final class KeptTests: XCTestCase {
    private let path = "/api/test-kept"
    private struct Box: Codable, Equatable { let n: Int }

    override func tearDown() { Kept.forget(path); Kept.flush(); super.tearDown() }

    func testRemembersAndForgets() throws {
        XCTAssertNil(Kept.read(path, as: Box.self))
        Kept.write(path, [:], Data(#"{"n":7}"#.utf8)); Kept.flush()
        XCTAssertEqual(Kept.read(path, as: Box.self), Box(n: 7))
        Kept.write(path, [:], Data(#"{"n":8}"#.utf8)); Kept.flush()
        XCTAssertEqual(Kept.read(path, as: Box.self), Box(n: 8), "новый ответ — вместо прежнего")
        Kept.forget(path); Kept.flush()
        XCTAssertNil(Kept.read(path, as: Box.self))
    }

    func testAnotherQueryIsAnotherFile() {
        XCTAssertEqual(Kept.file(path, ["city": "Казань", "limit": "24"]), Kept.file(path, ["limit": "24", "city": "Казань"]))
        XCTAssertNotEqual(Kept.file(path, ["city": "Казань"]), Kept.file(path, ["city": "Москва"]))
        XCTAssertLessThan(Kept.file(path, ["city": "Петропавловск-Камчатский"]).lastPathComponent.utf8.count, 255)
    }

    func testOldAndBrokenAreNotShown() throws {
        Kept.write(path, [:], Data(#"{"n":1}"#.utf8)); Kept.flush()
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-8 * 86400)], ofItemAtPath: Kept.file(path, [:]).path)
        XCTAssertNil(Kept.read(path, as: Box.self), "старше недели")
        Kept.write(path, [:], Data("обрыв".utf8)); Kept.flush()
        XCTAssertNil(Kept.read(path, as: Box.self))
    }

    /// Главная: лента с прошлого раза видна до ответа сервера; у поиска (keep: false) — нет.
    @MainActor func testFeedShowsLastPage() {
        var q = SearchQuery(); q.city = "Тестоград"
        let first = q.params.merging(["limit": "24", "offset": "0"]) { _, b in b }
        XCTAssertFalse(Feed(keep: true).restore(q))
        Kept.write("/api/listings", first, Data(#"{"items":[{"id":5,"title":"Стол","price":100,"city":"Тестоград","category":"home"}],"total":1}"#.utf8)); Kept.flush()
        let f = Feed(keep: true)
        XCTAssertTrue(f.restore(q)); XCTAssertEqual(f.items.map(\.id), [5]); XCTAssertTrue(f.old)
        XCTAssertFalse(Feed().restore(q))
        try? FileManager.default.removeItem(at: Kept.file("/api/listings", first))
    }
}

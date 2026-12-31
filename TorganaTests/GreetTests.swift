import XCTest
@testable import Torgana

/// Новость окном при входе (сайт 1.158.0): приходит в /api/me, каждому один раз.
final class GreetTests: XCTestCase {
    func testPopupInMe() throws {
        let r = try JSONDecoder().decode(MeResponse.self, from: Data(#"{"user":null,"popup":{"id":21,"title":"С Новым годом!","body":"Текст","image":"/assets/news/newyear.webp","button":"Спасибо!"},"unread":0,"fresh":null,"notices":0,"news":0,"badge":0}"#.utf8))
        XCTAssertEqual(r.popup, NewsPopup(id: 21, title: "С Новым годом!", body: "Текст", image: "/assets/news/newyear.webp", button: "Спасибо!"))
        XCTAssertNil(try JSONDecoder().decode(MeResponse.self, from: Data(#"{"user":null,"popup":null,"unread":0}"#.utf8)).popup)
        XCTAssertNil(try JSONDecoder().decode(MeResponse.self, from: Data(#"{"user":null,"unread":0}"#.utf8)).popup, "сайт до 1.158.0")
    }

    func testNoticeLink() {
        XCTAssertEqual(Greet.newsId("/notices?news=18"), 18); XCTAssertNil(Greet.newsId("/notices")); XCTAssertNil(Greet.newsId("/l/18?news=1"))
    }

    func testOnce() {
        XCTAssertTrue(Greet.isNew(21, seen: 0)); XCTAssertFalse(Greet.isNew(21, seen: 21)); XCTAssertTrue(Greet.isNew(22, seen: 21))
    }
}

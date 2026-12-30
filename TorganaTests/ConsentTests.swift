import XCTest
@testable import Torgana

/// Окно «Мы обновили согласие»: только тем, кого просит сервер, и не чаще раза в три дня.
final class ConsentTests: XCTestCase {
    func testDue() {
        let now = Date()
        XCTAssertTrue(ConsentAsk.due(ask: true, later: nil, now: now))
        XCTAssertFalse(ConsentAsk.due(ask: false, later: nil, now: now), "новое согласие уже есть")
        XCTAssertFalse(ConsentAsk.due(ask: nil, later: nil, now: now), "сайт до 1.156.0")
        XCTAssertFalse(ConsentAsk.due(ask: true, later: now.addingTimeInterval(-86400), now: now), "вчера нажали «Позже»")
        XCTAssertTrue(ConsentAsk.due(ask: true, later: now.addingTimeInterval(-3 * 86400 - 1), now: now))
    }
}

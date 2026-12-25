import XCTest
@testable import Torgana

/// Когда можно просить оценку: три дня с установки, 60 дней между просьбами, не в день неудачи.
final class RateAskTests: XCTestCase {
    func testAllowed() {
        let d = RateAsk.day, now = 1000 * d
        XCTAssertTrue(RateAsk.allowed(now: now, first: now - 3 * d, last: 0, bad: 0))
        XCTAssertFalse(RateAsk.allowed(now: now, first: 0, last: 0, bad: 0))
        XCTAssertFalse(RateAsk.allowed(now: now, first: now - 2 * d, last: 0, bad: 0))
        XCTAssertFalse(RateAsk.allowed(now: now, first: now - 90 * d, last: now - 59 * d, bad: 0))
        XCTAssertTrue(RateAsk.allowed(now: now, first: now - 90 * d, last: now - 60 * d, bad: now - 2 * d))
        XCTAssertFalse(RateAsk.allowed(now: now, first: now - 90 * d, last: 0, bad: now - d / 2))
    }
}

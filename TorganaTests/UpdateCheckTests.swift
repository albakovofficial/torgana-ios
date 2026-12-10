import XCTest
@testable import Torgana

// Экран «Пора обновиться» — только когда в App Store версия новее установленной (сравнение по числам).
final class UpdateCheckTests: XCTestCase {
    func testNewer() {
        XCTAssertTrue(UpdateCheck.isNewer("1.2", than: "1.1"))
        XCTAssertTrue(UpdateCheck.isNewer("1.10", than: "1.9"))
        XCTAssertTrue(UpdateCheck.isNewer("2.0", than: "1.12"))
        XCTAssertTrue(UpdateCheck.isNewer("1.1.1", than: "1.1"))
    }

    func testNotNewer() {
        XCTAssertFalse(UpdateCheck.isNewer("1.1", than: "1.1"))
        XCTAssertFalse(UpdateCheck.isNewer("1.1", than: "1.2"))   // в TestFlight версия бывает новее, чем в App Store
        XCTAssertFalse(UpdateCheck.isNewer("1.9", than: "1.10"))
    }
}

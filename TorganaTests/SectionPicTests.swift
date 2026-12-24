import XCTest
@testable import Torgana

/// Картинки разделов и подразделов лежат в приложении и раскодируются (webp).
@MainActor
final class SectionPicTests: XCTestCase {
    func testCategories() {
        for id in ["transport", "realty", "jobs", "services", "electronics", "personal", "home", "hobby", "collectibles", "animals", "business"] {
            XCTAssertNotNil(SectionPic.category(id), id)
        }
    }

    func testSubs() {
        for id in Array(SubName.short.keys) + ["cars", "phones", "laptops", "dogs", "cats", "coins"] { XCTAssertNotNil(SectionPic.sub(id), id) }
    }
}

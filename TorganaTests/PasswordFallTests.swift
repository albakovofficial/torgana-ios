import XCTest
@testable import Torgana

// Падение точек: сначала на месте, падают вниз, катятся только вправо и без рывков, к концу растаяли.
final class PasswordFallTests: XCTestCase {
    private let fall = PasswordFall(width: 330, count: 9, fieldHalf: 25)

    func testStartsInPlace() {
        let p = fall.dot(3, x0: PasswordFall.x0(3), at: 0)
        XCTAssertEqual(p.x, PasswordFall.x0(3))
        XCTAssertEqual(p.y, -25)
        XCTAssertEqual(p.opacity, 1)
    }

    func testMovesSmoothlyRightward() {
        var prev = fall.dot(0, x0: PasswordFall.x0(0), at: 0)
        for f in 1...Int(PasswordFall.duration * 120) {
            let p = fall.dot(0, x0: PasswordFall.x0(0), at: Double(f) / 120)
            XCTAssertGreaterThanOrEqual(p.x, prev.x - 0.001, "точка не катится назад")
            XCTAssertLessThan(abs(p.x - prev.x) + abs(p.y - prev.y), 12, "нет рывков между кадрами")
            prev = p
        }
    }

    func testAllGoneByTheEnd() {
        XCTAssertLessThan(fall.lastArrival() + 0.25, PasswordFall.duration)
        for i in 0..<9 { XCTAssertEqual(fall.dot(i, x0: PasswordFall.x0(i), at: PasswordFall.duration).opacity, 0, accuracy: 0.001) }
    }

    func testLineFlashesThenTilts() {
        XCTAssertTrue(PasswordFall.flash(0.02))
        XCTAssertEqual(PasswordFall.tilt(0.2), 11, accuracy: 0.01)
        XCTAssertEqual(PasswordFall.tilt(1), 4, accuracy: 0.01)
    }
}

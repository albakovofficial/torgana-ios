import XCTest
@testable import Torgana

// Плашки «Про»: стоят до старта, падают без рывков, ложатся в стопку (первая — ниже всех), взлетают на место.
final class TariffFallTests: XCTestCase {
    private let n = 4
    private func home(_ i: Int) -> ChipPose { ChipPose(x: 15, y: 200 + CGFloat(i) * 92, r: 0) }
    private func slot(_ i: Int) -> ChipPose { TariffFall.slot(i, of: n, homeX: 15, foot: 560) }

    func testWaitsBeforeFalling() {
        let f = TariffFall.fall(0, from: home(0), to: slot(0), at: 0.2)
        XCTAssertFalse(f.started)
        XCTAssertEqual(f.pose, home(0))
    }

    func testFirstChipLandsLowest() {
        XCTAssertGreaterThan(slot(0).y, slot(1).y)
        XCTAssertEqual(slot(0).y - slot(1).y, TariffFall.pitch)
    }

    func testFallsSmoothlyAndLands() {
        for i in 0..<n {
            var prev = TariffFall.fall(i, from: home(i), to: slot(i), at: 0).pose
            for f in 1...(3 * 120) {
                let p = TariffFall.fall(i, from: home(i), to: slot(i), at: Double(f) / 120).pose
                XCTAssertLessThan(abs(p.x - prev.x) + abs(p.y - prev.y), 40, "нет рывков между кадрами")
                prev = p
            }
            let end = TariffFall.fall(i, from: home(i), to: slot(i), at: 3)
            XCTAssertTrue(end.landed)
            XCTAssertEqual(end.pose.y, slot(i).y, accuracy: 0.01)
            XCTAssertEqual(end.pose.r, slot(i).r, accuracy: 0.01)
        }
    }

    func testSectionShutsOnShopAndOpensOnPro() {
        XCTAssertEqual(TariffFall.section(full: 300, from: 300, falling: true, at: 0.2), 300)
        XCTAssertEqual(TariffFall.section(full: 300, from: 300, falling: true, at: 2), 0, accuracy: 0.01)
        XCTAssertEqual(TariffFall.section(full: 300, from: 0, falling: false, at: 0), 0, accuracy: 0.01)
        XCTAssertEqual(TariffFall.section(full: 300, from: 0, falling: false, at: 1), 300, accuracy: 0.01)
    }

    func testRisesTopOfStackFirstAndSettles() {
        XCTAssertLessThan(TariffFall.riseStart(n - 1, of: n), TariffFall.riseStart(0, of: n))
        let end = TariffFall.rise(2, of: n, from: slot(2), to: home(2), at: 2)
        XCTAssertTrue(end.landed)
        XCTAssertEqual(end.pose.y, home(2).y, accuracy: 0.01)
        XCTAssertEqual(end.pose.r, 0, accuracy: 0.01)
    }
}

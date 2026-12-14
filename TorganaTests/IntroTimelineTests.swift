import XCTest
@testable import Torgana

// Заставка-монета: первый кадр неподвижный, монета делает ровно один оборот, лента проступает посреди оборота,
// в конце заставка растаяла; «Уменьшение движения» — без вращения и коротко.
final class IntroTimelineTests: XCTestCase {
    func testStartsStill() {
        let f = IntroTimeline.frame(0)
        XCTAssertEqual(f.angle, 0, accuracy: 0.001)
        XCTAssertEqual(f.lift, 0, accuracy: 0.001)
        XCTAssertEqual(f.shown, 1, accuracy: 0.001)
    }

    func testLeavesWhileStillSpinning() {
        let t = IntroTimeline.leave + 0.1
        let f = IntroTimeline.frame(t)
        XCTAssertLessThan(f.shown, 1)
        XCTAssertLessThan(f.angle, 359, "лента проступает, пока монета ещё вращается")
        XCTAssertGreaterThan(f.angle, 90)
    }

    func testEndsGone() {
        XCTAssertEqual(IntroTimeline.frame(IntroTimeline.duration).shown, 0, accuracy: 0.001)
        XCTAssertLessThanOrEqual(IntroTimeline.duration, 3.8)
    }

    func testReducedMotionDoesNotSpin() {
        for t in stride(from: 0.0, through: IntroTimeline.reducedDuration, by: 0.1) {
            XCTAssertEqual(IntroTimeline.frame(t, reduced: true).angle, 0, accuracy: 0.001)
        }
        XCTAssertEqual(IntroTimeline.frame(IntroTimeline.reducedDuration, reduced: true).shown, 0, accuracy: 0.001)
    }
}

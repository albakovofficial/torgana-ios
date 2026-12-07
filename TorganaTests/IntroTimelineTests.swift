import XCTest
@testable import Torgana

// Заставка при запуске: раскадровка начинается с пустого фона, части собираются по порядку и без перелёта,
// в конце заставка растаяла — и всё это укладывается в полторы секунды с небольшим.
@MainActor
final class IntroTimelineTests: XCTestCase {
    private let timeline = IntroTimeline.full

    func testStartsFromEmptyLaunchScreen() {
        let first = timeline.value(time: 0)
        XCTAssertEqual(first.bar, 0, accuracy: 0.001)
        XCTAssertEqual(first.stem, 0, accuracy: 0.001)
        XCTAssertEqual(first.smile, 0, accuracy: 0.001)
        XCTAssertEqual(first.word, 0, accuracy: 0.001)
        XCTAssertEqual(first.shown, 1, accuracy: 0.001)
    }

    func testEndsAssembledAndGone() {
        XCTAssertLessThanOrEqual(timeline.duration, 1.6)
        let last = timeline.value(time: timeline.duration)
        for (part, value) in [("bar", last.bar), ("stem", last.stem), ("smile", last.smile), ("word", last.word), ("rise", last.rise)] {
            XCTAssertEqual(value, 1, accuracy: 0.001, part)
        }
        XCTAssertEqual(last.shown, 0, accuracy: 0.001)
    }

    /// Перекладина раньше ножки, ножка раньше улыбки, улыбка раньше слова; ни одна доля не выходит за 0…1 (без «увеличений»).
    func testPartsGoInOrderWithoutOvershoot() {
        func firstTime(_ part: KeyPath<IntroFrame, CGFloat>) -> Double {
            stride(from: 0.0, through: timeline.duration, by: 0.01).first { timeline.value(time: $0)[keyPath: part] > 0.05 } ?? .infinity
        }
        XCTAssertLessThan(firstTime(\.bar), firstTime(\.stem))
        XCTAssertLessThan(firstTime(\.stem), firstTime(\.smile))
        XCTAssertLessThan(firstTime(\.smile), firstTime(\.word))
        XCTAssertLessThan(firstTime(\.word), firstTime(\.rise))
        for time in stride(from: 0.0, through: timeline.duration, by: 0.01) {
            let f = timeline.value(time: time)
            for value in [f.bar, f.stem, f.smile, f.word, f.rise, f.shown] {
                XCTAssert((-0.001...1.001).contains(value), "кадр \(time) с: \(value)")
            }
        }
    }

    func testReducedMotionIsShortAndStill() {
        let reduced = IntroTimeline.reduced
        XCTAssertLessThanOrEqual(reduced.duration, 0.7)
        XCTAssertEqual(reduced.value(time: 0).word, 1, accuracy: 0.001)
        XCTAssertEqual(reduced.value(time: reduced.duration).shown, 0, accuracy: 0.001)
    }
}

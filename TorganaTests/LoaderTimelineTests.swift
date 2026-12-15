import XCTest
@testable import Torgana

// Загрузка Торганы: идёт по кругу, пока данных нет; исчезает только после полной заливки знака;
// никогда не разворачивается назад (данные во время «сереет» — шаг до конца и новая заливка).
final class LoaderTimelineTests: XCTestCase {
    typealias L = LoaderTimeline

    func testStartsGrayAndAppears() {
        let f = L.frame(0, done: nil)
        XCTAssertEqual(f.appear, 0, accuracy: 0.001)
        XCTAssertEqual(f.head - f.tail, 0, accuracy: 0.001)
        XCTAssertEqual(L.frame(L.appear, done: nil).appear, 1, accuracy: 0.001)
    }

    func testRunsForeverWithoutData() {
        for t in stride(from: 0.5, through: 60, by: 0.05) {
            XCTAssertEqual(L.frame(t, done: nil).out, 0, accuracy: 0.0001, "без данных загрузка не тает (t = \(t))")
        }
    }

    func testDataDuringFillFinishesSameFill() {
        let done = 2 * L.period + 0.3          // идёт заливка третьего круга
        let full = L.full(after: done)
        XCTAssertEqual(full, 2 * L.period + L.fill, accuracy: 0.0001)
        XCTAssertEqual(L.frame(full, done: done).head, 1, accuracy: 0.0001)
        XCTAssertEqual(L.frame(L.end(done: done), done: done).out, 1, accuracy: 0.0001)
    }

    func testDataWhileGrayingGoesOnToNextFullFill() {
        let done = L.fill + L.hold + 0.1       // знак начал сереть
        XCTAssertEqual(L.full(after: done), L.period + L.fill, accuracy: 0.0001)
        // серый идёт только вперёд: хвост не уменьшается до конца круга
        var last = 0.0
        for t in stride(from: done, to: L.period, by: 0.01) {
            let tail = L.frame(t, done: done).tail
            XCTAssertGreaterThanOrEqual(tail, last - 0.0001, "без разворота назад (t = \(t))")
            last = tail
        }
        XCTAssertEqual(L.frame(L.period + L.fill / 2, done: done).out, 0, accuracy: 0.0001, "не тает посреди новой заливки")
    }

    func testFadesOnlyWhenFullyColored() {
        for done in stride(from: 0.0, through: 6, by: 0.07) {
            for t in stride(from: done, through: L.end(done: done), by: 0.02) {
                let f = L.frame(t, done: done)
                if f.out > 0 { XCTAssertEqual(f.head - f.tail, 1, accuracy: 0.0001, "тает только целиком цветной знак") }
            }
        }
    }

    func testReducedMotionStillAndShort() {
        XCTAssertEqual(L.frame(0.7, done: nil, reduced: true).head - L.frame(0.7, done: nil, reduced: true).tail, 1, accuracy: 0.0001)
        XCTAssertEqual(L.frame(1 + L.fade, done: 1, reduced: true).out, 1, accuracy: 0.0001)
    }
}

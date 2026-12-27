import SwiftUI
import XCTest
@testable import Torgana

// Поле входа: пароль, который подставил iPhone («Связка ключей»), не теряется при перерисовке экрана; очистка из карточки работает.
@MainActor
final class FigureInputTests: XCTestCase {
    private final class Box: ObservableObject {
        @Published var value = ""
        @Published var redraw = 0
    }

    private struct Host: View {
        @ObservedObject var box: Box
        let step: FigStep
        var body: some View {
            FigureInput(step: step, value: $box.value, focused: .constant(false), shown: false, locked: false, resign: box.redraw < 0, grab: false) {}
                .frame(width: 300, height: 58)
        }
    }

    private func field(in v: UIView) -> UITextField? {
        if let f = v as? UITextField { return f }
        for s in v.subviews { if let f = field(in: s) { return f } }
        return nil
    }

    func testFilledPasswordSurvivesRedraw() async throws {
        let box = Box()
        let step = FigStep(id: "p", fig: .lock, kind: .password, title: "", sub: "", content: .password, cta: "", valid: { !$0.isEmpty }, submit: { _ in .step("") })
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
        window.rootViewController = UIHostingController(rootView: Host(box: box, step: step))
        window.isHidden = false
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        let f = try XCTUnwrap(field(in: window))

        f.text = "Torgana26-long-pass"          // так подставляет система: без события о вводе
        box.redraw += 1
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(f.text, "Torgana26-long-pass", "перерисовка стёрла подставленный пароль")
        XCTAssertEqual(box.value, "Torgana26-long-pass", "карточка не узнала о подставленном пароле")

        box.value = ""                          // карточка очистила поле («не подошёл»)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(f.text ?? "", "")
    }

    /// Меню «Вставить» iPhone показывает у места курсора: пустое место — меню нет (28.12). Пробелы вокруг почты не мешают.
    func testCaretHasPlaceAndPastedEmailIsClean() async throws {
        let box = Box()
        let step = FigStep(id: "e", fig: .mail, kind: .email, title: "", sub: "", content: .emailAddress, cta: "", valid: { !$0.isEmpty }, submit: { _ in .step("") })
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
        window.rootViewController = UIHostingController(rootView: Host(box: box, step: step))
        window.isHidden = false
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        let f = try XCTUnwrap(field(in: window))
        XCTAssertGreaterThan(f.caretRect(for: f.beginningOfDocument).height, 10)
        f.text = " name@mail.ru "
        f.sendActions(for: .editingChanged)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(f.text, "name@mail.ru"); XCTAssertEqual(box.value, "name@mail.ru")
        // Длинный адрес (28.12): буквы помещаются по высоте и видны целиком по ширине; цвет — обычный, не прозрачный.
        f.text = "konstantin.konstantinov1990@yandex.ru"
        f.sendActions(for: .editingChanged)
        try await Task.sleep(for: .milliseconds(300))
        let size = ((f.text ?? "") as NSString).size(withAttributes: [.font: f.font as Any])
        XCTAssertLessThanOrEqual(size.width, f.bounds.width); XCTAssertLessThan(size.height, f.bounds.height)
        XCTAssertGreaterThan(UIColor(cgColor: (f.textColor ?? .clear).cgColor).cgColor.alpha, 0.9)
    }

    func testLoaderArcIsSmooth() {
        var last = LoaderArc.at(0)
        for t in stride(from: 0.01, through: 13, by: 0.01) {
            let a = LoaderArc.at(t)
            XCTAssertLessThan(abs(a.length - last.length), 8, "длина дуги прыгает (t = \(t))")
            let step = (a.start - last.start + 720).truncatingRemainder(dividingBy: 360)
            XCTAssertLessThan(step, 12, "дуга прыгает (t = \(t))")
            last = a
        }
    }
}

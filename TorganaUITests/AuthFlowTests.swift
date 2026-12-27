import XCTest

/// Вход паролем пальцем и клавиатурой: неверный пароль → ошибка → верный → экран входа закрылся сам. Демо-сервер в режиме
/// AUTH_FLOW=1 (ci/demo-server.js, порт 8788) ведёт себя как torgana.ru. Долгий тест: ночью, при правке экранов входа и
/// по галочке «auth». Регистрацию и вход целиком каждый раз проверяет сам экран (LoginView.autopilot, шаг в ios.yml).
final class AuthFlowTests: XCTestCase {
    @MainActor
    private func launch(_ route: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-base", "http://127.0.0.1:8788", "-route", route, "-freshSession", "YES", "-calmRing", "YES"]
        app.launch()
        return app
    }

    /// Кнопка карточки: она должна быть видна над клавиатурой (карточка приподнимается сама).
    @MainActor
    private func tapGo(_ app: XCUIApplication) {
        let go = app.buttons["auth-go"]
        XCTAssertTrue(go.waitForExistence(timeout: 10))
        // Подсказка симулятора «Speed up your typing…» в первый раз закрывает клавиатуру — убираем её.
        let tip = app.buttons["Continue"]
        if tip.exists { tip.tap() }
        for _ in 0..<10 where !go.isHittable { sleep(1) }   // карточка приподнимается над клавиатурой плавно
        if go.isHittable { go.tap(); return }
        let texts = app.staticTexts.allElementsBoundByIndex.prefix(14).map(\.label).filter { !$0.isEmpty }
        print("AUTH-FLOW: кнопка не нажимается, на экране: \(texts.joined(separator: " | ")), кнопка \(go.frame), окно \(app.windows.firstMatch.frame)")
        XCTFail("кнопка «дальше» спрятана под клавиатурой")
        app.typeText("\n")   // дальше — клавишей «Далее» на клавиатуре
    }

    /// Ждём, что экран входа закрылся; каждые 4 с печатаем, что на экране (для разбора на CI).
    @MainActor
    private func waitEntered(_ app: XCUIApplication, _ what: String) {
        for i in 0..<25 {
            if !app.buttons["auth-go"].exists { print("AUTH-FLOW: \(what) — экран входа закрылся через ~\(i * 4) с"); return }
            let texts = app.staticTexts.allElementsBoundByIndex.prefix(14).map(\.label).filter { !$0.isEmpty }
            print("AUTH-FLOW: \(what) +\(i * 4) с, на экране: \(texts.joined(separator: " | "))")
            sleep(4)
        }
        print("AUTH-FLOW-DUMP \(app.debugDescription.prefix(6000))")
        XCTFail("\(what): экран входа не закрылся за 100 с")
    }

    /// Напечатать в поле и убедиться, что напечаталось: на медленном Mac клавиатура теряет буквы и фокус.
    @MainActor
    private func type(_ text: String, into field: XCUIElement, _ app: XCUIApplication, secure: Bool = false) {
        for attempt in 1...4 {
            field.tap()
            _ = app.keyboards.firstMatch.waitForExistence(timeout: 20)
            let old = (field.value as? String) ?? ""
            if !old.isEmpty && old != field.placeholderValue { field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count + 2)) }
            field.typeText(text)
            let now = (field.value as? String) ?? ""
            if secure ? now.count == text.count : now == text { return }
            print("AUTH-FLOW: напечаталось не то (попытка \(attempt)), знаков \(now.count) из \(text.count)")
        }
        XCTFail("не получилось напечатать в поле \(field.identifier)")
    }

    /// Дождаться элемента; системное «Сохранить пароль?» закрываем; не дождались — печатаем экран.
    @MainActor
    private func expect(_ element: XCUIElement, _ app: XCUIApplication, _ message: String, timeout: Int = 90) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<(timeout / 5) {
            if element.waitForExistence(timeout: 5) { return }
            for b in [app.buttons["Not Now"], springboard.buttons["Not Now"]] where b.exists { print("AUTH-FLOW: закрыли «Сохранить пароль?»"); b.tap() }
        }
        print("AUTH-FLOW-DUMP \(app.debugDescription.prefix(6000))")
        XCTFail(message)
    }

    /// Долгое нажатие на пустое поле почты → «Вставить» → адрес на месте (28.12, видео владельца: меню не появлялось).
    @MainActor
    func testPasteEmail() throws {
        UIPasteboard.general.string = "name@mail.ru"
        let app = launch("/login")
        let email = app.textFields["auth-email"]
        expect(email, app, "экран входа не открылся", timeout: 150)
        email.tap()
        _ = app.keyboards.firstMatch.waitForExistence(timeout: 20)
        let paste = app.menuItems.matching(NSPredicate(format: "label IN %@", ["Paste", "Вставить"])).firstMatch
        for _ in 0..<4 where !paste.exists { email.press(forDuration: 1.3); _ = paste.waitForExistence(timeout: 6) }
        if !paste.exists { print("AUTH-FLOW-DUMP \(app.debugDescription.prefix(6000))") }
        XCTAssertTrue(paste.exists, "меню «Вставить» не появилось")
        paste.tap()
        for _ in 0..<10 where (email.value as? String) != "name@mail.ru" { sleep(1) }
        XCTAssertEqual(email.value as? String, "name@mail.ru")
    }

    @MainActor
    func testLoginWithWrongThenRightPassword() throws {
        let app = launch("/login")
        let email = app.textFields["auth-email"]
        expect(email, app, "экран входа не открылся", timeout: 150)
        type("ivan@example.com", into: email, app)
        tapGo(app)

        let password = app.secureTextFields["auth-password"]
        expect(password, app, "нет шага «Пароль»")
        type("wrong-pass", into: password, app, secure: true)
        tapGo(app)
        expect(app.staticTexts["Неверный пароль"], app, "ошибка пароля не показана")

        type("Password123", into: password, app, secure: true)
        tapGo(app)

        waitEntered(app, "вход паролем")
    }
}

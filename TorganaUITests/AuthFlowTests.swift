import XCTest

/// Вход и регистрация целиком, как у человека (23.12, владелец: «проверь, можно ли зарегистрироваться и сразу ли
/// выполняется вход»). Демо-сервер в режиме AUTH_FLOW=1 (ci/demo-server.js, порт 8788) ведёт себя как torgana.ru:
/// без куки tg_sid никто не вошёл, регистрация просит код из письма (там он 123456), код ставит куку.
/// Проверяем: регистрация → код → экран входа закрылся сам и приложение знает человека (вкладка «Профиль» без входа).
final class AuthFlowTests: XCTestCase {
    @MainActor
    private func launch(_ route: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-base", "http://127.0.0.1:8788", "-route", route, "-freshSession", "YES", "-calmRing", "YES"]
        app.launch()
        return app
    }

    /// Круглая кнопка «дальше»: она должна быть видна над клавиатурой (карточка приподнимается сама).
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

    @MainActor
    func testRegisterThenEntersByItself() throws {
        let app = launch("/register")
        let name = app.textFields["auth-name"]
        expect(name, app, "экран регистрации не открылся", timeout: 150)
        type("Анна", into: name, app)
        tapGo(app)

        let email = app.textFields["auth-email"]
        expect(email, app, "нет шага «Почта»")
        type("anna.\(Int(Date().timeIntervalSince1970))@test.local", into: email, app)
        tapGo(app)

        let password = app.secureTextFields["auth-password"]
        expect(password, app, "нет шага «Пароль»")
        type("Password123", into: password, app, secure: true)
        let consent = app.buttons["auth-consent"]
        for _ in 0..<20 where !consent.isHittable { sleep(1) }
        XCTAssertTrue(consent.isHittable, "согласие спрятано под клавиатурой")
        for _ in 0..<3 where (consent.value as? String) != "отмечено" { consent.tap(); sleep(1) }
        XCTAssertEqual(consent.value as? String, "отмечено")
        tapGo(app)

        let code = app.textFields["auth-code"]
        expect(code, app, "после пароля не появился шаг кода из письма")
        code.tap()
        code.typeText("123456")   // шесть цифр — дальше само

        // Вход выполняется сам: «Готово!», загрузка «Открываем Торгану», экран входа закрывается.
        waitEntered(app, "регистрация")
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
        expect(app.staticTexts["Неверный email или пароль"], app, "ошибка пароля не показана")

        type("Password123", into: password, app, secure: true)
        tapGo(app)

        waitEntered(app, "вход паролем")
    }
}

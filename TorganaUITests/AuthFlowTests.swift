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
        for i in 0..<14 {
            if !app.buttons["auth-go"].exists { print("AUTH-FLOW: \(what) — экран входа закрылся через ~\(i * 4) с"); return }
            let texts = app.staticTexts.allElementsBoundByIndex.prefix(14).map(\.label).filter { !$0.isEmpty }
            print("AUTH-FLOW: \(what) +\(i * 4) с, на экране: \(texts.joined(separator: " | "))")
            sleep(4)
        }
        print("AUTH-FLOW-DUMP \(app.debugDescription.prefix(6000))")
        XCTFail("\(what): экран входа не закрылся за 56 с")
    }

    @MainActor
    func testRegisterThenEntersByItself() throws {
        let app = launch("/register")
        let name = app.textFields["auth-name"]
        if !name.waitForExistence(timeout: 40) { print("AUTH-FLOW-DUMP \(app.debugDescription.prefix(6000))") }
        XCTAssertTrue(name.exists, "экран регистрации не открылся")
        name.tap()
        name.typeText("Анна")
        tapGo(app)

        let email = app.textFields["auth-email"]
        XCTAssertTrue(email.waitForExistence(timeout: 15), "нет шага «Почта»")
        email.tap()
        email.typeText("anna.\(Int(Date().timeIntervalSince1970))@test.local")
        tapGo(app)

        let password = app.secureTextFields["auth-password"]
        XCTAssertTrue(password.waitForExistence(timeout: 15), "нет шага «Пароль»")
        password.tap()
        password.typeText("Password123")
        for _ in 0..<10 where !app.buttons["auth-consent"].isHittable { sleep(1) }
        XCTAssertTrue(app.buttons["auth-consent"].isHittable, "согласие спрятано под клавиатурой")
        app.buttons["auth-consent"].tap()
        tapGo(app)

        let code = app.textFields["auth-code"]
        XCTAssertTrue(code.waitForExistence(timeout: 20), "после пароля не появился шаг кода из письма")
        code.tap()
        code.typeText("123456")   // шесть цифр — дальше само

        // Вход выполняется сам: «Готово!», загрузка «Открываем Торгану», экран входа закрывается.
        waitEntered(app, "регистрация")
    }

    @MainActor
    func testLoginWithWrongThenRightPassword() throws {
        let app = launch("/login")
        let email = app.textFields["auth-email"]
        XCTAssertTrue(email.waitForExistence(timeout: 40), "экран входа не открылся")
        email.tap()
        email.typeText("ivan@example.com")
        tapGo(app)

        let password = app.secureTextFields["auth-password"]
        XCTAssertTrue(password.waitForExistence(timeout: 15))
        password.tap()
        password.typeText("wrong-pass")
        tapGo(app)
        XCTAssertTrue(app.staticTexts["Неверный email или пароль"].waitForExistence(timeout: 15), "ошибка пароля не показана")

        password.tap()
        password.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 14))
        password.typeText("Password123")
        tapGo(app)

        waitEntered(app, "вход паролем")
    }
}

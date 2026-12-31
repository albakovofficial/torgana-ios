import XCTest

/// Карточка пользователя в модерации (25.12): решения нажимаются пальцем — подтвердить бизнес по пунктам, одобрить витрину,
/// удалить профиль временно и восстановить. Демо-сервер (ci/demo-server.js, порт 8787) запоминает решения и, как настоящий,
/// не подтверждает бизнес без отметки на каждом пункте. Запускается, когда меняли экраны модерации, или по «auth».
final class ModerationTests: XCTestCase {
    /// Прокрутить до кнопки: она должна быть целиком выше нижнего меню.
    @MainActor
    private func tap(_ el: XCUIElement, _ app: XCUIApplication, _ what: String) {
        XCTAssertTrue(el.waitForExistence(timeout: 40), "нет кнопки «\(what)»")
        let limit = app.windows.firstMatch.frame.height - 130
        for _ in 0..<14 where !(el.isHittable && el.frame.maxY < limit) { app.swipeUp(velocity: .slow) }
        print("MOD: нажимаем «\(what)» \(el.frame)")
        el.tap()
    }

    @MainActor
    private func expect(_ el: XCUIElement, _ app: XCUIApplication, _ message: String) {
        if el.waitForExistence(timeout: 40) { print("MOD: \(message) — да"); return }
        print("MOD-DUMP \(app.debugDescription.prefix(7000))")
        XCTFail(message)
    }

    @MainActor
    private func button(_ app: XCUIApplication, starts text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
    }

    @MainActor
    func testUserCardDecisions() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-base", "http://127.0.0.1:8787", "-route", "/admin/u/2"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Мария Кузнецова"].waitForExistence(timeout: 150), "карточка не открылась")

        tap(app.buttons["Проверить и подтвердить"], app, "Проверить и подтвердить")
        let ok = app.buttons["Подтвердить"]
        expect(ok, app, "окно проверки бизнеса открылось")
        XCTAssertFalse(ok.isEnabled, "без отметок подтвердить нельзя")
        for t in ["Нашёл ИНН", "Название в заявке", "ОГРН или ОГРНИП"] { button(app, starts: t).tap() }
        XCTAssertTrue(ok.isEnabled, "после всех отметок кнопка включается")
        ok.tap()
        expect(app.staticTexts["подтверждён"], app, "бизнес подтверждён")

        tap(app.buttons["Одобрить витрину"], app, "Одобрить витрину")
        XCTAssertTrue(app.buttons["Одобрить витрину"].waitForNonExistence(timeout: 40), "витрина одобрена — блок ушёл")
        print("MOD: витрина одобрена — да")

        tap(app.buttons["Удалить"], app, "Удалить")
        let soft = button(app, starts: "Удалить аккаунт")
        expect(soft, app, "окно «Удалить» открылось")
        soft.tap()
        let del = app.buttons["Удалить аккаунт"]
        expect(del, app, "окно с причиной открылось после выбора")
        for _ in 0..<4 where !del.isHittable { app.swipeUp() }
        del.tap()
        let back = app.buttons["Восстановить"]
        let t = Date()
        expect(back, app, "аккаунт удалён, есть «Восстановить»")
        print("MOD: карточка обновилась за \(Int(Date().timeIntervalSince(t))) с")
        tap(back, app, "Восстановить")
        let yes = app.alerts.buttons["Восстановить"]
        expect(yes, app, "окно «Восстановить аккаунт?» открылось")
        yes.tap()
        XCTAssertTrue(app.buttons["Восстановить"].waitForNonExistence(timeout: 60), "аккаунт восстановлен")
        print("MOD: аккаунт восстановлен — да")
    }

    /// 31.12: «Разобрать» — задачи по одной; «Потом» убирает в конец, решение открывает следующую.
    @MainActor
    func testStackAndRemoval() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-base", "http://127.0.0.1:8787", "-route", "/admin"]
        app.launch()
        tap(app.buttons["Разобрать"], app, "Разобрать")
        expect(app.staticTexts["Позвали поддержку"], app, "первой — самая срочная задача")
        tap(app.buttons["Потом"], app, "Потом")
        expect(app.staticTexts["Спор по сделке"], app, "после «Потом» — следующая")
        XCTAssertTrue(app.staticTexts["Позвали поддержку"].waitForNonExistence(timeout: 20), "отложенная ушла из карточки")

        // Своё объявление: одна кнопка вместо «Продано» и «Снять», причина, покупатель, итог.
        app.terminate()
        app.launchArguments = ["-base", "http://127.0.0.1:8787", "-route", "/l/43"]
        app.launch()
        tap(app.buttons["Продано или снять"], app, "Продано или снять")
        let here = button(app, starts: "Продано на Торгане")
        expect(here, app, "шторка «Почему снимаете?» открылась")
        here.tap()
        let oleg = button(app, starts: "Олег")
        expect(oleg, app, "спросили, кому продали")
        oleg.tap()
        expect(app.staticTexts["С продажей!"], app, "итог показан")
        app.buttons["Готово"].tap()
        XCTAssertTrue(app.staticTexts["С продажей!"].waitForNonExistence(timeout: 20), "шторка закрылась")
    }

    /// 1 января 2027: «Вход и безопасность» — завершить чужой сеанс, сменить почту двумя кодами; неверный код не пускает дальше.
    @MainActor
    func testSignInSecurity() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-base", "http://127.0.0.1:8787", "-route", "/profile/settings#sp"]
        app.launch()
        let pc = button(app, starts: "Chrome, Windows")
        expect(pc, app, "сеансы загрузились")
        pc.tap()
        let end = app.buttons["Завершить сеанс"]
        expect(end, app, "сведения о сеансе открылись")
        end.tap()
        XCTAssertTrue(button(app, starts: "Chrome, Windows").waitForNonExistence(timeout: 40), "завершённый сеанс ушёл из списка")

        button(app, starts: "Электронная почта").tap()
        expect(app.staticTexts["Подтвердите текущую почту"], app, "шаг 1 — текущая почта")
        let code = app.textFields["mail-code"]
        expect(code, app, "поле кода")
        code.tap(); code.typeText("000000")
        expect(app.staticTexts["Неверный код — проверьте цифры"], app, "неверный код — ошибка")
        XCTAssertTrue(app.staticTexts["Подтвердите текущую почту"].exists, "с неверным кодом дальше не пройти")
        code.typeText("482915")
        expect(app.staticTexts["Укажите новую почту"], app, "шаг 2 — новый адрес")
        let send = app.buttons["Получить код"]
        XCTAssertFalse(send.isEnabled, "без адреса и пароля код не отправить")
        let mail = app.textFields["mail-new"]; mail.tap(); mail.typeText("name@yandex.ru")
        let pass = app.secureTextFields["mail-pass"]; pass.tap(); pass.typeText("Password1")
        XCTAssertTrue(send.isEnabled)
        send.tap()
        expect(app.staticTexts["Подтвердите новую почту"], app, "шаг 3 — новая почта")
        let code2 = app.textFields["mail-code"]; code2.tap(); code2.typeText("705193")
        expect(app.staticTexts["Электронная почта изменена"], app, "почта изменена")
        app.buttons["Готово"].tap()
        expect(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "name@yandex.ru")).firstMatch, app, "в разделе — новый адрес")
    }
}

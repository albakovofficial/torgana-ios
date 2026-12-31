import XCTest
@testable import Torgana

/// «Вход и безопасность»: разбор ответа сервера и подписи сеансов.
final class SignInTests: XCTestCase {
    func testDecodeAndNotes() throws {
        let now = Date().timeIntervalSince1970 * 1000
        let json = """
        {"email":"name@mail.ru","emailVerified":true,"emailFixed":false,"mail":true,"sessions":[
          {"id":"a","device":"iPhone 15 Pro","app":true,"phone":true,"createdAt":1,"seenAt":\(now),"current":true},
          {"id":"b","device":"Chrome, Windows","app":false,"phone":false,"createdAt":1,"seenAt":\(now),"current":false}]}
        """
        let r = try JSONDecoder().decode(SignInInfo.self, from: Data(json.utf8))
        XCTAssertEqual(r.sessions[0].note, "Приложение Торгана")
        XCTAssertTrue(r.sessions[1].note.hasPrefix("Был активен сегодня в "), r.sessions[1].note)
    }

    func testTime() {
        let old = Date().addingTimeInterval(-5 * 86400).timeIntervalSince1970 * 1000
        XCTAssertFalse(SignInSession.time(old).contains(" в "), "давний сеанс — только день")
    }

    func testDeviceModel() { XCTAssertTrue(DeviceModel.id.hasPrefix("iPhone") || DeviceModel.id.hasPrefix("iPad"), DeviceModel.id) }
}

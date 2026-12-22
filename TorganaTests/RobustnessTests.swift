import XCTest
@testable import Torgana

// Надёжность в плохой сети: отправленное не задваивается, объявление после обрыва не публикуется второй раз,
// адрес из push понимается в любом виде.
final class RobustnessTests: XCTestCase {
    private func msg(_ id: Int, _ body: String, mine: Bool = true, at: Double, reply: Int? = nil, state: Message.SendState? = nil) -> Message {
        Message(id: id, mine: mine, body: body, photo: nil, video: nil, file: nil, kind: nil, offerId: nil,
                reply: reply.map { Quote(id: $0, mine: false, body: "", photo: nil, video: false, file: false, kind: nil) },
                createdAt: at, read: nil, editedAt: nil, sendState: state)
    }

    /// Сервер принял сообщение, а ответ потерялся: копия из очереди уходит, повторной отправки нет.
    func testSettleRemovesDeliveredCopy() {
        let t = 1_700_000_000_000.0
        let outbox = [msg(-1, "Да", at: t, state: .waiting), msg(-2, "Когда удобно?", at: t + 1000, state: .waiting)]
        let left = ChatModel.settle(outbox, arrived: [msg(10, "Да", at: t + 400)])
        XCTAssertEqual(left.map(\.id), [-2])
    }

    /// Два одинаковых «Да» подряд: пришло одно — закрывает одну копию, вторая ещё ждёт.
    func testSettleMatchesOneToOne() {
        let t = 1_700_000_000_000.0
        let outbox = [msg(-1, "Да", at: t, state: .sending), msg(-2, "Да", at: t + 500, state: .sending)]
        XCTAssertEqual(ChatModel.settle(outbox, arrived: [msg(11, "Да", at: t + 300)]).map(\.id), [-2])
    }

    /// Чужое сообщение с тем же текстом, ответ на другое и давнее своё — не копии.
    func testSettleIgnoresOthers() {
        let t = 1_700_000_000_000.0
        let outbox = [msg(-1, "Ок", at: t, reply: 5, state: .waiting)]
        let arrived = [msg(12, "Ок", mine: false, at: t), msg(13, "Ок", at: t, reply: 6), msg(14, "Ок", at: t - 60 * 60_000, reply: 5)]
        XCTAssertEqual(ChatModel.settle(outbox, arrived: arrived).count, 1)
    }

    private func mine(_ json: String) throws -> [MyListing] { try JSONDecoder().decode(MyListings.self, from: Data(json.utf8)).items }

    /// После обрыва: объявление с тем же названием и обложкой, созданное после отправки, — то самое.
    func testCreatedListingRecognised() throws {
        let items = try mine(#"{"items":[{"id":7,"title":"Велосипед","photo":"/uploads/old.jpg","createdAt":1000},{"id":9,"title":"Велосипед ","photo":"/uploads/ab12_t.jpg","createdAt":200000}]}"#)
        XCTAssertEqual(EditorModel.match(items, title: "Велосипед", cover: "ab12.jpg", since: 190_000), 9)
        XCTAssertNil(EditorModel.match(items, title: "Самокат", cover: "ab12.jpg", since: 190_000))
        XCTAssertNil(EditorModel.match(items, title: "Велосипед", cover: "zz.jpg", since: 190_000))
        XCTAssertNil(EditorModel.match(items, title: "Велосипед", cover: "ab12.jpg", since: 400_000))
    }

    /// Адрес в push: путь, полный адрес сайта, www — одно и то же; чужой сайт — никуда.
    func testPushPath() {
        XCTAssertEqual(PushManager.path("/messages/4"), "/messages/4")
        XCTAssertEqual(PushManager.path("messages/4"), "/messages/4")
        XCTAssertEqual(PushManager.path("https://torgana.ru/l/5?x=1"), "/l/5?x=1")
        XCTAssertEqual(PushManager.path("https://www.torgana.ru/profile/settings#sn"), "/profile/settings#sn")
        XCTAssertNil(PushManager.path("https://example.com/l/5"))
        XCTAssertNil(PushManager.path(""))
    }

    /// 22.12: приложение 1.4 на сайте 1.117 — новые адреса повторяются по прежним.
    func testLegacyPaths() {
        XCTAssertEqual(API.legacy("/api/admin/trades"), "/api/admin/reputation")
        XCTAssertEqual(API.legacy("/api/my/trades"), "/api/my/reputation")
        XCTAssertEqual(API.legacy("/api/admin/users/7/fraud"), "/api/admin/users/7/rep-reset")
        XCTAssertNil(API.legacy("/api/admin/listings"))
    }
}

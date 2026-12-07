import XCTest
@testable import Torgana

// «Для бизнеса» (GET /api/my/business): ответ боевого сервера читается целиком, а непонятная запись в списке
// не ломает экран (ошибка 7.12: id платежа — UUID-строка, приложение ждало число — «Не загрузилось»).
final class BusinessDecodeTests: XCTestCase {
    private let json = """
    {"plan":null,"prices":{"shop":{"1":490,"3":1290,"12":4490},"pro":{"1":1490,"3":3990,"12":13990},"promo":{"3":99},"boost":{"xl":99},"proDiscount":30},
     "ready":true,"biz":null,"trial":false,"trialWhy":"",
     "shop":{"plan":"official","official":true,"name":"Торгана","cover":null,"about":"","hours":"","address":"","site":"","delivery":"","pins":[]},
     "pinned":[],
     "promotions":[{"id":1,"listingId":5,"title":"Велосипед","status":"active","endsAt":1765000000000,"shows":10,"clicks":2,"note":""},
                   {"id":"не число","title":null}],
     "payments":[{"id":"2c0f6a3e-000f-5000-9000-1b6d2f3a4c5e","kind":"plan","item":{"plan":"pro","months":1},"title":"Тариф «Магазин Про»",
                  "amount":1490,"status":"succeeded","method":"СБП","refunded":0,"test":false,"createdAt":1764000000000,"paidAt":null,"applied":true,"error":""}]}
    """

    func testRealResponseDecodes() throws {
        let h = try JSONDecoder().decode(BizHub.self, from: Data(json.utf8))
        XCTAssertNil(h.plan)
        XCTAssertEqual(h.prices?.month("pro"), 1490)
        XCTAssertEqual(h.shop.official, true)
        XCTAssertEqual(h.payments?.first?.id, "2c0f6a3e-000f-5000-9000-1b6d2f3a4c5e")
        XCTAssertEqual(h.promotions?.count, 1, "непонятная запись пропущена, остальное на месте")
    }

    func testBrokenOptionalBlockDoesNotFailScreen() throws {
        let broken = #"{"plan":"не тот вид","prices":[],"shop":{"cover":null},"payments":"нет"}"#
        let h = try JSONDecoder().decode(BizHub.self, from: Data(broken.utf8))
        XCTAssertNil(h.plan)
        XCTAssertNil(h.prices)
        XCTAssertEqual(h.payments?.count, 0)
    }
}

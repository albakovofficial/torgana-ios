import XCTest
@testable import Torgana

// Страница объявления (GET /api/listings/:id): ошибка 18.12 — у вошедшего покупателя сервер прислал rejectFinal: 0,
// приложение ждало true/false и показывало «Не открылось — Не удалось прочитать ответ сервера».
final class ListingDecodeTests: XCTestCase {
    private func response(rejectFinal: String) -> String {
        """
        {"listing":{"id":75,"title":"Ремонт станков","description":"Выезд","category":"services","price":800000,"priceUnit":"шт",
          "sale":null,"city":"Москва","condition":"","delivery":false,"bargain":1,"exchange":"0","status":"active","views":1,"favCount":0,
          "publishAt":null,"expiresAt":null,"subcategory":"repair","attrs":{"where":"Выезд к клиенту"},
          "specs":[{"key":"where","label":"Где","value":"Выезд к клиенту"}],"variants":null,"metro":null,"district":"","video":"/uploads/432b4046a20d085687472fa38e91f1c8.mp4",
          "createdAt":1797518397855,"updatedAt":1797518397855,"photos":["/uploads/a.jpg"],"isFav":false,"isOwner":false,"demo":false,
          "rejectReason":"","rejectFinal":\(rejectFinal),"flags":"","vin":"","vinMasked":""},
         "seller":{"id":42,"name":"Станкоремонт","avatar":null,"activeCount":1,"demo":false,
          "rep":{"level":0,"levelName":"Новичок","deals":0,"newbie":true,"tags":[],"marks":[]},
          "badges":{"phone":false,"biz":null,"tm":null,"shop":true,"official":false,"first":{"no":9,"form":"m","own":""}},
          "followers":0,"following":false},
         "similar":[],"market":null,"promo":null,"boost":null,"review":null}
        """
    }

    func testNumberInsteadOfBoolDoesNotBreakPage() throws {
        for (raw, want) in [("0", false), ("1", true), ("false", false), ("true", true), ("null", nil)] as [(String, Bool?)] {
            let r = try JSONDecoder().decode(ListingResponse.self, from: Data(response(rejectFinal: raw).utf8))
            XCTAssertEqual(r.listing.rejectFinal, want, "rejectFinal: \(raw)")
            XCTAssertEqual(r.listing.bargain, true)
            XCTAssertEqual(r.listing.exchange, false)
            XCTAssertEqual(r.seller?.badges?.shop, true)
            XCTAssertEqual(r.listing.video, "/uploads/432b4046a20d085687472fa38e91f1c8.mp4", "видео объявления — первым слайдом")
        }
    }
}

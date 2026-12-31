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
            XCTAssertNil(r.listing.videoInfo, "старый сервер videoInfo не присылает")
        }
    }

    // Видео после обработки на сервере: video — общий плейлист HLS, videoInfo — качества, обложка, длительность.
    private func response(video: String) -> String {
        response(rejectFinal: "false").replacingOccurrences(of: "\"video\":\"/uploads/432b4046a20d085687472fa38e91f1c8.mp4\"", with: video)
    }

    func testVideoInfoReady() throws {
        let json = response(video: """
        "video":"/uploads/hls/ab12/master.m3u8","videoInfo":{"state":"ready","duration":27.4,"width":964,"height":1532,"poster":"/uploads/hls/ab12/poster.jpg",
          "qualities":[{"height":360,"url":"/uploads/hls/ab12/360.m3u8","bitrate":790000},{"height":720,"url":"/uploads/hls/ab12/720.m3u8","bitrate":2400000},
                       {"height":964,"url":"/uploads/hls/ab12/964.m3u8","bitrate":3900000}]}
        """)
        let l = try JSONDecoder().decode(ListingResponse.self, from: Data(json.utf8)).listing
        XCTAssertEqual(l.video, "/uploads/hls/ab12/master.m3u8")
        XCTAssertEqual(l.videoInfo?.state, "ready")
        XCTAssertEqual(l.videoInfo?.duration, 27.4)
        XCTAssertEqual(l.videoInfo?.width, 964)
        XCTAssertEqual(l.videoInfo?.height, 1532)
        XCTAssertEqual(l.videoInfo?.poster, "/uploads/hls/ab12/poster.jpg")
        XCTAssertEqual(l.videoInfo?.qualities.map(\.height), [360, 720, 964])
        XCTAssertEqual(l.videoInfo?.qualities.last?.bitrate, 3900000)
    }

    func testVideoInfoNeverBreaksPage() throws {
        // Видео ещё обрабатывается: адреса нет, состояние есть.
        var l = try JSONDecoder().decode(ListingResponse.self, from: Data(response(video: "\"video\":null,\"videoInfo\":{\"state\":\"processing\"}").utf8)).listing
        XCTAssertNil(l.video)
        XCTAssertEqual(l.videoInfo?.state, "processing")
        XCTAssertEqual(l.videoInfo?.qualities, [])
        // Видео нет.
        l = try JSONDecoder().decode(ListingResponse.self, from: Data(response(video: "\"video\":null,\"videoInfo\":null").utf8)).listing
        XCTAssertNil(l.videoInfo)
        // Блок не того вида и поля не тех типов: страница открывается, непонятное пропущено.
        l = try JSONDecoder().decode(ListingResponse.self, from: Data(response(video: "\"video\":\"/uploads/a.mp4\",\"videoInfo\":\"oops\"").utf8)).listing
        XCTAssertEqual(l.video, "/uploads/a.mp4")
        XCTAssertNil(l.videoInfo?.state)
        l = try JSONDecoder().decode(ListingResponse.self, from: Data(response(video: """
        "video":"/uploads/a.mp4","videoInfo":{"state":"raw","duration":"долго","width":null,"poster":7,"qualities":[{"height":"hd"},{"height":720,"bitrate":"много"},{"height":360}]}
        """).utf8)).listing
        XCTAssertEqual(l.videoInfo?.state, "raw")
        XCTAssertNil(l.videoInfo?.duration)
        XCTAssertNil(l.videoInfo?.poster)
        XCTAssertEqual(l.videoInfo?.qualities.map(\.height), [360], "записи с непонятными полями пропущены")
    }

    // Выбранное качество плеер держит потолком по размеру кадра: «720p» у вертикального видео 964×1532 — это 720×1144.
    func testQualityCap() {
        let frame = CGSize(width: 964, height: 1532)
        let cap = ListingPlayer.cap(720, frame: frame)
        XCTAssertTrue(cap.width >= 720 && cap.height >= 1144, "само качество под потолок проходит")
        XCTAssertTrue(cap.width < 964 && cap.height < 1532, "следующее — нет")
        let wide = ListingPlayer.cap(360, frame: CGSize(width: 1920, height: 1080))
        XCTAssertTrue(wide.width >= 640 && wide.height >= 360 && wide.height < 720)
        let list = [VideoQuality(height: 360), VideoQuality(height: 720), VideoQuality(height: 964)]
        XCTAssertEqual(ListingPlayer.nearest(CGSize(width: 720, height: 1144), in: list), 720)
        XCTAssertEqual(ListingPlayer.nearest(CGSize(width: 1532, height: 964), in: list), 964)
        XCTAssertNil(ListingPlayer.nearest(.zero, in: list), "размер кадра ещё неизвестен")
    }

    // 31.12: платные метки приходят в boost.tags; у своих объявлений сервер шлёт в boost список покупок — карточка не ломается.
    func testBoostTags() throws {
        func card(_ boost: String) throws -> ListingCard {
            try JSONDecoder().decode(ListingCard.self, from: Data(#"{"id":1,"title":"Телефон","boost":\#(boost)}"#.utf8))
        }
        XCTAssertEqual(try card(#"{"xl":false,"frame":false,"tags":["Есть гарантия","С чеком"]}"#).boost?.tags, ["Есть гарантия", "С чеком"])
        XCTAssertNil(try card(#"[{"id":3,"kinds":["tags"],"tags":["С чеком"]}]"#).boost?.tags)
        XCTAssertNil(try card("null").boost)
    }

    // XL — отдельным рядом во всю ширину; без дыры перед ней и без потерянных карточек; у проданной — обычная карточка.
    func testRowsWithXL() throws {
        func card(_ id: Int, _ xl: Bool, status: String = "active") throws -> ListingCard {
            try JSONDecoder().decode(ListingCard.self, from: Data(#"{"id":\#(id),"title":"Т","status":"\#(status)","boost":{"xl":\#(xl),"frame":false,"tags":[],"photos":["/a.jpg"],"more":2,"desc":"О"}}"#.utf8))
        }
        let ids = { (c: [ListingCard], n: Int) in ListingGrid.rows(c, cols: n).map { $0.map(\.id) } }
        let xl3 = try [card(1, false), card(2, false), card(3, true), card(4, false)]
        XCTAssertEqual(ids(xl3, 2), [[1, 2], [3], [4]])
        XCTAssertEqual(ids(try [card(1, false), card(2, true), card(3, false), card(4, false)], 2), [[1, 3], [2], [4]], "пара — раньше XL")
        XCTAssertEqual(ids(try [card(1, false), card(2, true)], 2), [[1], [2]], "последняя страница — ничего не потеряли")
        XCTAssertEqual(ids(xl3, 1), [[1], [2], [3], [4]])
        XCTAssertFalse(try card(5, true, status: "sold").isXL)
        XCTAssertEqual(try card(6, true).boost?.more, 2)
    }
}

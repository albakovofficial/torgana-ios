import XCTest
@testable import Torgana

// Поддержка с номерами вопросов (29.12) и ссылка «Поделиться».
final class SupportTests: XCTestCase {
    private func decode<T: Decodable>(_ json: String) throws -> T { try JSONDecoder().decode(T.self, from: Data(json.utf8)) }

    func testQuestions() throws {
        let r: SupportQuestions = try decode("""
        {"items":[{"id":2,"no":1002,"name":"Вопрос","state":"answered","closesAt":1798740000000,"closedAt":null,"why":"","about":{"ref":"l1","kind":"listing","title":"Велосипед","sub":"34 000 ₽","photo":"/uploads/a.jpg","url":"/l/1","adminUrl":"/admin/l/1","topic":"ads"},"text":"Почему отклонили?","at":1,"unread":1},
        {"id":1,"no":1001,"name":"Вопрос","state":"closed","closesAt":null,"closedAt":1798300000000,"why":"quiet","about":null,"text":"Код","at":1,"unread":0}]}
        """)
        XCTAssertEqual(r.items.map(\.closed), [false, true])
        XCTAssertEqual(r.items[0].title, "Вопрос № 1002")
        XCTAssertEqual(r.items[0].about?.title, "Велосипед")
        XCTAssertEqual(r.items[1].reason, "3 дня не было сообщений.")
        XCTAssertEqual(["waiting", "work", "answered", "closed"].map(SupportQuestion.word), ["Открыт", "Открыт", "Есть ответ", "Закрыт"])
    }

    /// Ответы сайта до 1.152.0 — без вопросов: чат и список сообщений работают как раньше.
    func testOldServer() throws {
        let d: SupportData = try decode(#"{"messages":[{"id":1,"mine":true,"body":"Привет","createdAt":1}]}"#)
        XCTAssertNil(d.question)
        let s: SentMessage = try decode(#"{"message":{"id":1,"mine":true,"body":"Привет","createdAt":1}}"#)
        XCTAssertNil(s.question)
        let row: SupportSummary = try decode(#"{"lastBody":"Привет","updatedAt":1,"lastMine":1,"unread":0}"#)
        XCTAssertNil(row.state)
    }

    /// Про цену размещения и тарифы в приложении не говорим.
    func testFaqWithoutPayment() {
        XCTAssertFalse(AppConfig.shown(["Сколько стоит размещение?", "Для частных лиц — бесплатно и без лимитов."]))
        XCTAssertFalse(AppConfig.shown(["Что ещё?", "Платными могут быть тарифы для бизнеса."]))
        XCTAssertTrue(AppConfig.shown(["Сколько висит объявление?", "30 дней. Потом его можно бесплатно опубликовать снова."]))
    }

    /// «Поделиться» и «Скопировать» — только адрес, без названия и цены.
    @MainActor func testSharedLinkIsOnlyURL() {
        let url = URL(string: "https://torgana.ru/l/132")!
        let link = SharedLink(url: url, title: "Щенок · девочка")
        let sheet = UIActivityViewController(activityItems: [link], applicationActivities: nil)
        XCTAssertEqual(link.activityViewControllerPlaceholderItem(sheet) as? URL, url)
        XCTAssertEqual(link.activityViewController(sheet, itemForActivityType: .message) as? URL, url)
        XCTAssertEqual(link.activityViewController(sheet, itemForActivityType: nil) as? URL, url)
        XCTAssertEqual(link.activityViewController(sheet, itemForActivityType: .copyToPasteboard) as? String, "https://torgana.ru/l/132")
    }
}

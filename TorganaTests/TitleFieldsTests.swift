import XCTest
@testable import Torgana

// Название из характеристик во всех разделах (сайт 1.71.0): поля названия помечены title, общие подсказки — под «*»,
// старые ответы сервера (без title) читаются как прежде.
final class TitleFieldsTests: XCTestCase {
    private let json = """
    {"id":"vacancies","name":"Вакансии","summary":["schedule"],"card":["employment"],"auto":true,"variants":null,"fields":[
      {"key":"position","label":"Должность","type":"text","max":30,"placeholder":"Например: повар","req":true,"title":true,"color":false,"fixed":false,
       "suggest":{"*":["Повар","Курьер"]}},
      {"key":"schedule","label":"График","type":"select","options":["Полный день","Удалённо"],"req":true,"title":false,"color":false,"fixed":false},
      {"key":"old","label":"Старое поле","type":"select","options":["Да"]}]}
    """

    func testTitleFlagAndSharedHintsDecode() throws {
        let s = try JSONDecoder().decode(Subcategory.self, from: Data(json.utf8))
        XCTAssertEqual(s.auto, true)
        let position = try XCTUnwrap(s.fields?.first { $0.key == "position" })
        XCTAssertEqual(position.title, true)
        XCTAssertEqual(position.suggest?["*"], ["Повар", "Курьер"])
        XCTAssertEqual(s.fields?.first { $0.key == "schedule" }?.title, false)
        XCTAssertNil(s.fields?.first { $0.key == "old" }?.title, "поле без title от старого сервера — тоже читается")
    }
}

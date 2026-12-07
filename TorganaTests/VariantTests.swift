import XCTest
@testable import Torgana

// Варианты (сайт 1.70.0): разбор ответа сервера, цена «от …», диапазон «S–XL», форма редактора и тело для сервера.
@MainActor
final class VariantTests: XCTestCase {
    private func plain(_ s: String) -> String { s.replacingOccurrences(of: "\u{00A0}", with: " ") }

    private let json = """
    {"axis":{"key":"size","label":"Размер","unit":""},"base":9900,"priceFrom":true,"items":[
      {"color":"Чёрный","photos":["/uploads/a.jpg"],"sizes":[{"v":"S","label":"S","price":7900,"out":false},{"v":"M","label":"M","price":9900,"out":true},{"v":"L","label":"L","price":9900,"out":false}]},
      {"color":"Белый","photos":[],"sizes":[{"v":"M","label":"M","price":9900,"out":true}]}]}
    """

    private func decoded() throws -> ListingVariants { try JSONDecoder().decode(ListingVariants.self, from: Data(json.utf8)) }

    func testDecodeAndPrice() throws {
        let v = try decoded()
        XCTAssertTrue(v.named)
        XCTAssertFalse(v.items[1].inStock, "у белого всё закончилось")
        let none = v.price(item: 0, size: nil)
        XCTAssertEqual(none.value, 7900)
        XCTAssertTrue(none.from, "в наличии разные цены — «от»")
        XCTAssertEqual(v.price(item: 0, size: "L").value, 9900)
        XCTAssertFalse(v.price(item: 0, size: "L").from)
        XCTAssertEqual(plain(VariantText.price(7900, unit: nil, from: true)), "от 7 900 ₽")
    }

    func testPickStartsAtColorInStock() throws {
        let v = try decoded()
        let p = VariantPick.initial(v, owner: false)
        XCTAssertEqual(p.item, 0)
        XCTAssertNil(p.size, "в наличии два размера — выбирает покупатель")
        XCTAssertEqual(VariantPick(item: 0, size: "S").text(v), "Чёрный, S")
    }

    func testRangeLikeServer() {
        XCTAssertEqual(VariantText.range(["S", "M", "XL"]), "S–XL")
        XCTAssertEqual(VariantText.range(["128 ГБ", "512 ГБ"]), "128–512 ГБ")
        XCTAssertEqual(VariantText.range(["1–3 года", "3–7 лет"]), "1–3 года, 3–7 лет")
        XCTAssertEqual(VariantText.range(["M"]), "M")
    }

    func testDraftRoundTrip() throws {
        let d = EditorModel.variantDraft(try decoded())
        XCTAssertTrue(d.on)
        XCTAssertEqual(d.items[0].photos, ["a.jpg"], "фото — имена файлов")
        XCTAssertEqual(d.items[0].sizes.map(\.price), ["7900", "", ""], "цена, равная общей, — пусто")
        XCTAssertEqual(d.items[0].sizes.map(\.out), [false, true, false])
        XCTAssertFalse(EditorModel.variantDraft(nil).on)
    }

    func testEditsByColorIdSurviveRemoval() {
        let m = EditorModel(editId: nil)
        let a = VariantDraft.Item(color: "Чёрный", sizes: [.init(v: "M")]), b = VariantDraft.Item(color: "Белый", sizes: [.init(v: "S")])
        m.variants = VariantDraft(on: true, items: [a, b])
        m.setPrice("12 9a00", of: "M", in: a.id)
        XCTAssertEqual(m.price(of: "M", in: a.id), "12900", "только цифры")
        m.removeColor(a.id)
        m.setPrice("1", of: "M", in: a.id)          // цвет уже убран — ничего не происходит, без падения
        m.setOut(true, of: "S", in: b.id)
        XCTAssertEqual(m.variants.items.count, 1)
        XCTAssertTrue(m.variants.items[0].sizes[0].out)
        m.setColor("Белый", in: b.id)
        XCTAssertEqual(m.variants.items[0].color, "", "повторное нажатие снимает цвет")
    }

    func testOldDraftWithoutVariantsStillDecodes() throws {
        let old = #"{"photos":[],"category":"home","sub":"","title":"Стол","text":"","price":"","priceUnit":"","condition":"","city":"","attrs":{},"delivery":false,"bargain":true,"exchange":false,"step":1}"#
        let d = try JSONDecoder().decode(EditorDraft.self, from: Data(old.utf8))
        XCTAssertNil(d.variants)
        XCTAssertEqual(d.category, "home", "черновик прежней версии (со своим названием) читается — название больше не храним")
    }
}

import XCTest
@testable import Torgana

// Награды и коллекция (2.4): каталог, рисунки и ответы сервера.
final class StyleTests: XCTestCase {
    func testEveryItemHasArt() {
        for x in StyleItem.list(.frame) where !x.item.isEmpty { XCTAssertNotNil(FrameArt.named(x.item), x.item) }
        for x in StyleItem.list(.cover) where !x.item.isEmpty { XCTAssertTrue(StyleCover.known(x.item), x.item) }
        for x in StyleItem.list(.name) where !x.item.isEmpty { XCTAssertNotNil(ShinyName.palettes[x.item], x.item) }
        for x in StyleItem.list(.fx) { XCTAssertNotNil(DealArt(rawValue: x.item), x.item) }
        for x in StyleItem.list(.ava) where !x.item.isEmpty { XCTAssertNotNil(SpriteSheet.avatars[x.item], x.item); image("ava-\(x.item)"); image("ava-\(x.item)-s") }
        for x in StyleItem.list(.wall) where !x.item.isEmpty { XCTAssertNotNil(ChatWall.tints[x.item], x.item); image("wall-\(x.item)") }
        for x in StyleItem.list(.icon) { image("icon-\(x.item.isEmpty ? "plain" : x.item)") }
        for a in Award.all { image("cup-\(a.id)"); image("spin-\(a.id)"); XCTAssertFalse(StyleItem.gifts(a.id).isEmpty, a.id) }
        for s in Stickers.sets.values.joined() { XCTAssertNotNil(Stickers.text[s], s); image("st-\(s)"); image("st-\(s)-s") }
        for id in ["mount", "space"] { image("cover-\(id)") }
        XCTAssertEqual(StyleItem.season.count, 7)
    }
    private func image(_ n: String) { XCTAssertNotNil(Bundle.main.path(forResource: n, ofType: "webp"), "нет рисунка \(n)") }

    func testUnknownStyleIsIgnored() throws {   // сервер новее приложения
        let s = try JSONDecoder().decode(PersonStyle.self, from: Data(#"{"ava":"yeti","frame":"dragon","cover":"","name":"plasma"}"#.utf8))
        XCTAssertNil(s.avatarId); XCTAssertEqual(s.frameId, "dragon"); XCTAssertNil(s.coverId); XCTAssertNil(s.nameId)
        let p = try JSONDecoder().decode(Person.self, from: Data(#"{"id":1,"name":"Анна"}"#.utf8))
        XCTAssertNil(p.style, "старый сервер поля не присылает")
        let m = try JSONDecoder().decode(Message.self, from: Data(#"{"id":1,"mine":true,"body":"Привет!","sticker":"hi"}"#.utf8))
        XCTAssertEqual(m.sticker, "hi")
    }

    func testSpriteSheet() {
        let a = SpriteSheet.avatar("cat")
        XCTAssertEqual(a.rows, 5); XCTAssertEqual(a.rect(9), CGRect(x: 0.125, y: 0.2, width: 0.125, height: 0.2))
        XCTAssertEqual(SpriteSheet.sticker("hi").count, 1); XCTAssertEqual(SpriteSheet.sticker("c_fly").rows, 4)
    }

    func testLinks() {
        XCTAssertEqual(SiteLink.resolve("/style"), .tab(.profile, [.style(.win)]))
        XCTAssertEqual(SiteLink.resolve("/style/col"), .tab(.profile, [.style(.col)]))
        XCTAssertEqual(SiteLink.resolve("/style/season"), .tab(.profile, [.season]))
        XCTAssertEqual(SiteLink.resolve("/style/try/frame/dragon"), .tab(.profile, [.style(.col), .tryOn(.frame, "dragon")]))
    }
}

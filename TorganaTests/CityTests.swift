import SceneKit
import XCTest
@testable import Torgana

/// «Город»: карта разбирается, крыши закрывают дом целиком, путь идёт по улицам, наружу уходит квадрат, а не место.
final class CityTests: XCTestCase {
    private let grid = CityGrid(lat: 55.7565, lng: 37.613)

    private func roof(_ a: CityArea) -> Float {
        let (p, t) = CityShape.triangles(a)
        return stride(from: 0, to: t.count, by: 3).reduce(Float(0)) { s, i in
            let x = p[Int(t[i])], y = p[Int(t[i + 1])], z = p[Int(t[i + 2])]
            return s + abs((y.x - x.x) * (z.y - x.y) - (y.y - x.y) * (z.x - x.x)) / 2
        }
    }

    func testRoofs() {
        let box: [Meters] = [Meters(0, 0), Meters(20, 0), Meters(20, 10), Meters(0, 10)]
        XCTAssertEqual(roof(CityArea(outer: box)), 200, accuracy: 0.1)
        XCTAssertEqual(roof(CityArea(outer: box.reversed())), 200, accuracy: 0.1, "обход в другую сторону")
        let corner: [Meters] = [Meters(0, 0), Meters(20, 0), Meters(20, 10), Meters(8, 10), Meters(8, 30), Meters(0, 30)]
        XCTAssertEqual(roof(CityArea(outer: corner)), 360, accuracy: 0.1)
        let yard = CityArea(outer: [Meters(0, 0), Meters(40, 0), Meters(40, 40), Meters(0, 40)], holes: [[Meters(10, 10), Meters(30, 10), Meters(30, 30), Meters(10, 30)]])
        XCTAssertEqual(roof(yard), 1200, accuracy: 0.1, "двор внутри дома остаётся пустым")
    }

    func testRingsAreStitchedAndCut() throws {
        let rings = CityShape.stitch([[Meters(0, 0), Meters(10, 0)], [Meters(0, 10), Meters(0, 0)], [Meters(10, 0), Meters(10, 10), Meters(0, 10)]])
        XCTAssertEqual(rings.count, 1)
        XCTAssertEqual(abs(CityShape.area(rings[0])), 100, accuracy: 0.1)
        let river = CityArea(outer: [Meters(-500, 10), Meters(500, 10), Meters(500, 30), Meters(-500, 30)])
        XCTAssertEqual(abs(CityShape.area(try XCTUnwrap(CityShape.clip(river, Meters(0, 0), Meters(100, 100))).outer)), 2000, accuracy: 1)
        XCTAssertNil(CityShape.clip(river, Meters(0, 50), Meters(100, 100)))
    }

    func testAnswer() throws {
        let c = CityCell(lat: 55.7565, lng: 37.613)
        let json = #"{"elements":[{"type":"way","id":7,"tags":{"building":"yes","building:levels":"5"},"geometry":[{"lat":55.7565,"lon":37.613},{"lat":55.7565,"lon":37.6135},{"lat":55.7568,"lon":37.6135},{"lat":55.7568,"lon":37.613},{"lat":55.7565,"lon":37.613}]},{"type":"way","id":8,"tags":{"highway":"residential"},"geometry":[{"lat":55.7565,"lon":37.613},{"lat":55.757,"lon":37.614}]},{"type":"way","id":9,"tags":{"highway":"proposed"},"geometry":[{"lat":55.7565,"lon":37.613},{"lat":55.757,"lon":37.614}]}]}"#
        let p = try CityPlan(json: Data(json.utf8), cell: c, grid: grid)
        XCTAssertEqual(p.houses.count, 1)
        XCTAssertEqual(p.houses[0].height, 17.2, accuracy: 0.01)
        XCTAssertEqual(p.streets.count, 1, "улица, которой ещё нет, не рисуется")
        XCTAssertThrowsError(try CityPlan(json: Data(#"{"elements":[],"remark":"runtime error"}"#.utf8), cell: c, grid: grid))
        XCTAssertFalse(CityBlock(cell: c, grid: grid, plan: p, clear: [], radius: 40).houses.isEmpty)
    }

    /// Башня из частей: части заменяют дом, купол сужается кверху, дворы у больших домов просим целиком.
    func testPartsRoofsAndSigns() throws {
        let c = CityCell(lat: 55.7565, lng: 37.613)
        let ring = { (r: Double) in (0...8).map { k in "{\"lat\":\(55.7565 + r * sin(Double(k % 8) * .pi / 4)),\"lon\":\(37.613 + r * 1.77 * cos(Double(k % 8) * .pi / 4))}" }.joined(separator: ",") }
        let way = { (id: Int, tags: String, r: Double) in "{\"type\":\"way\",\"id\":\(id),\"tags\":{\(tags)},\"geometry\":[\(ring(r))]}" }
        let json = "{\"elements\":[" + [way(1, "\"building\":\"yes\",\"height\":\"40\",\"addr:housenumber\":\"7к2\"", 0.0002), way(2, "\"building:part\":\"yes\",\"height\":\"20\"", 0.00019),
                                     way(3, "\"building:part\":\"yes\",\"height\":\"40\",\"min_height\":\"20\",\"roof:shape\":\"dome\",\"roof:colour\":\"gold\"", 0.00008),
                                     "{\"type\":\"node\",\"id\":4,\"lat\":55.7566,\"lon\":37.6131,\"tags\":{\"station\":\"subway\",\"name\":\"Тверская\"}}"].joined(separator: ",") + "]}"
        let p = try CityPlan(json: Data(json.utf8), cell: c, grid: grid)
        XCTAssertEqual(p.houses.map(\.height).sorted(), [20, 40], "сам дом не рисуется поверх своих частей")
        XCTAssertEqual(p.houses.compactMap(\.number), ["7к2"], "номер достаётся самой большой части")
        XCTAssertEqual(p.houses.first { $0.height == 40 }?.gold, true)
        XCTAssertEqual(p.stations.map(\.text), ["Тверская"])
        let b = CityBlock(cell: c, grid: grid, plan: p, clear: [], radius: 40)
        XCTAssertEqual(b.houses.pos.map(\.y).max() ?? 0, 40, accuracy: 0.01)
        XCTAssertTrue(c.query.contains("relation[\"building\"]") && c.query.hasSuffix("out geom;"), "без полного ответа пропадают дома с дворами")
        XCTAssertEqual(CitySign.short("улица Пушкина"), "ул. Пушкина")
        let lo = Meters(-500, -500), hi = Meters(500, 500), street = { (x: Float) in CityStreet(line: [Meters(x, -200), Meters(x, 0), Meters(x, 200)], width: 12, walk: true, name: "улица Пушкина") }
        let signs = CitySign.along([street(0), street(20)], in: lo, hi)
        XCTAssertEqual(CitySign.visible(signs).filter { $0 }.count, 1, "две стороны одной улицы — одно название")
    }

    /// Города в приложении: центр каждого открывается без сети; за городом файла нет — спросим сервер.
    func testCitiesInsideApp() throws {
        for (name, la, lo, least) in [("Москва", 55.7565, 37.613, 200), ("Петербург", 59.935, 30.325, 200), ("Казань", 55.7895, 49.1185, 100), ("Уфа", 54.735, 55.958, 50), ("Грозный", 43.318, 45.694, 50)] {
            let c = CityCell(lat: la, lng: lo), g = CityGrid(lat: la, lng: lo), t = Date.now
            let p = CityPlan(try XCTUnwrap(CityPack.pieces(c, grid: g), name), cell: c, grid: g)
            XCTAssertGreaterThan(p.houses.count, least, name)
            XCTAssertFalse(p.streets.isEmpty, name)
            XCTAssertLessThan(-t.timeIntervalSinceNow, 15, name)   // отладочная сборка на медленном Mac; в обычной — сотые доли секунды
        }
        XCTAssertNil(CityPack.pieces(CityCell(lat: 60, lng: 90), grid: grid))
        XCTAssertNil(CityPack.read(Data([9, 0, 0, 0, 1]), CityCell(lat: 55, lng: 37), grid), "битый файл — не падаем")
    }

    /// Приближаем и поворачиваем двумя пальцами: место под ними не уезжает; высоко карта ложится плоско.
    func testZoomKeepsPlaceUnderFingers() {
        let l = CityLook(target: Meters(100, 50), distance: 900, yaw: 0.7), w: Float = 393, h: Float = 852
        for k: Float in [0.1, 0.5, 2, 4] {
            let z = l.zoomed(k, turn: 0.3, at: 80, 200, w, h, far: CityLook.far)
            XCTAssertLessThan(CityShape.length(z.ground(80, 200, w, h) - l.ground(80, 200, w, h)), 0.5, "\(k)")
        }
        XCTAssertEqual(l.zoomed(0.001, at: 0, 0, w, h, far: 2000).distance, 2000)
        XCTAssertLessThanOrEqual(CityCell.seen(l.frame(w, h).grown(1.1), grid: grid).count, 6, "вблизи строим только то, что в кадре")
        XCTAssertLessThan(CityCell.seen(CityLook(distance: 5900).frame(w, h).grown(1.1), grid: grid).count, 30)
    }

    /// Полосы — из карты, на перекрёстке разметки нет, переход лежит на дороге.
    func testRoadsHaveLanesAndCrossings() throws {
        let c = CityCell(lat: 55.7565, lng: 37.613)
        let json = #"{"elements":[{"type":"way","id":1,"tags":{"highway":"primary","lanes":"4"},"geometry":[{"lat":55.7565,"lon":37.612},{"lat":55.7565,"lon":37.613},{"lat":55.7565,"lon":37.614}]},{"type":"way","id":2,"tags":{"highway":"residential"},"geometry":[{"lat":55.7565,"lon":37.613},{"lat":55.757,"lon":37.613}]},{"type":"node","id":3,"lat":55.7565,"lon":37.613,"tags":{"highway":"crossing"}},{"type":"way","id":4,"tags":{"highway":"service"},"geometry":[{"lat":55.757,"lon":37.613},{"lat":55.757,"lon":37.614}]}]}"#
        let p = try CityPlan(json: Data(json.utf8), cell: c, grid: grid)
        XCTAssertEqual(p.streets[0].width, 14.2, accuracy: 0.01)
        XCTAssertEqual(p.streets[0].code, 4)
        XCTAssertEqual(p.streets.map(\.code).dropFirst(), [0, 0], "во дворах и на улочках полос не рисуем")
        XCTAssertEqual(p.crossings.count, 1)
        XCTAssertTrue(p.stations.isEmpty, "переход — не станция метро")
        let r = CityRoads(p.streets, crossings: p.crossings, yards: true)
        XCTAssertFalse(r.flat.isEmpty || r.fine.isEmpty)
        XCTAssertEqual(r.grand.pos.map(\.y).max() ?? 0, 0.88, accuracy: 0.001, "на перекрёстке — чистый асфальт")
        let light = CityBlock(cell: c, grid: grid, plan: p, clear: [], radius: 40, full: false)
        XCTAssertTrue(light.fine.isEmpty && light.houses.isEmpty && !light.flat.isEmpty, "сверху — только плоская карта")
    }

    /// Весь город сверху лежит в приложении; товары рядом — одним кружком.
    func testCityFromAbove() throws {
        for (name, la, lo) in [("Москва", 55.7565, 37.613), ("Казань", 55.7895, 49.1185), ("Сочи", 43.585, 39.723)] {
            let f = try XCTUnwrap(CityPack.far(CityCell(lat: la, lng: lo), grid: CityGrid(lat: la, lng: lo)), name)
            XCTAssertTrue(f.roads[1...3].allSatisfy { !$0.isEmpty } && !f.water.isEmpty && f.places.contains { $0.kind == .district || $0.kind == .quarter } && f.places.contains { $0.kind == .sight }, name)
        }
        XCTAssertNil(CityPack.far(CityCell(lat: 60, lng: 90), grid: grid))
        let place = { (x: Float) in CityPlace(at: Meters(x, 0), items: []) }
        XCTAssertEqual(CityOver.group([place(0), place(50), place(900)], 200).count, 2)
    }

    func testOnlySquareLeavesPhone() {
        let c = CityCell(lat: 55.75654321, lng: 37.61312345)
        XCTAssertTrue(c.query.contains("(55.7500,37.6050,55.7600,37.6200)"), c.query)
        XCTAssertFalse(c.query.contains("7565") || c.query.contains("6131"))
    }

    func testWayGoesByStreets() throws {
        var w = CityWay()
        w.add([CityStreet(line: [Meters(0, 0), Meters(300, 0), Meters(300, 300)], width: 9, walk: true), CityStreet(line: [Meters(0, 0), Meters(300, 300)], width: 22, walk: false)])
        let line = try XCTUnwrap(w.path(from: Meters(0, 5), to: Meters(300, 290), stop: 46))
        let length = zip(line, line.dropFirst()).reduce(Float(0)) { $0 + CityShape.length($1.1 - $1.0) }
        XCTAssertEqual(length, 300 + 290 - 46 + 5, accuracy: 3, "по улице, не напрямик по шоссе, и не дальше круга товара")
        XCTAssertNil(w.path(from: Meters(0, 0), to: Meters(5000, 5000), stop: 46))
    }

    /// Место известно примерно — широкий круг; с хорошим обзором — товар не за домом.
    @MainActor func testSceneHoldsPersonAndFacesThing() {
        let s = CityScene(.day)
        s.setMe(Meters(0, 0), accuracy: 400)
        s.setMe(Meters(5, 5), accuracy: 8)
        s.overview(Meters(0, 0), Meters(300, 0), seconds: 0)
        XCTAssertEqual(s.target.x, 165, accuracy: 1, "человек и товар в одном кадре")
        s.face(Meters(0, 0))
        s.setWay([Meters(0, 0), Meters(50, 0)])
        s.clear()
    }

    @MainActor func testModelsForEverySection() throws {
        for id in ["dogs", "furniture", "jewelry", "gadgets", "phones", "cars", "coins", "vacancies"] {
            let m = try XCTUnwrap(CityModels.geometry(id), id)
            XCTAssertGreaterThan(m.0.elements[0].primitiveCount, 50, id)
            XCTAssertGreaterThan(m.height, 0.2, id)
        }
        XCTAssertNotNil(CityModels.geometry("такого раздела нет"), "незнакомый раздел — общая модель")
    }

    /// Владелец, 2.01: «очень лагает». Пока карта летит над Петербургом и строит дома, главный поток не должен замирать.
    @MainActor func testMapDoesNotFreezeWhileBuilding() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first), window = UIWindow(windowScene: scene)
        let s = CityScene(.night), v = SCNView(frame: CGRect(x: 0, y: 0, width: 393, height: 852)), g = CityGrid(lat: 59.935, lng: 30.325)
        window.rootViewController = UIViewController()
        window.rootViewController?.view.addSubview(v)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        v.scene = s.scene; v.pointOfView = s.camera; v.isPlaying = true
        s.view = v
        let far = await Task.detached { CityPack.far(CityCell(lat: 59.935, lng: 30.325), grid: g).map(CityFarShapes.init) }.value
        let pulse = Pulse()
        pulse.stage = "вид издалека"
        await s.set(far: far)
        // Первый показ: в приложении он скрыт заставкой.
        s.aim(Meters(0, 0), 900, seconds: 0)
        await s.add(try await CityMap.shared.block(CityCell(lat: 59.935, lng: 30.325), grid: g, clear: [], radius: 37, full: true))
        try await Task.sleep(for: .milliseconds(700))
        pulse.reset()
        for (to, high) in [(Meters(0, 0), Float(900)), (Meters(700, 400), 1500), (Meters(1500, 900), 3200), (Meters(2600, 2400), 5200), (Meters(2600, 2400), 800), (Meters(1900, 3000), 700)] {
            pulse.stage = "полёт на \(Int(high))"
            s.aim(to, high, seconds: 0.8)
            for c in CityCell.seen(s.frame.grown(1.1), grid: g) where !s.has(c, full: high < 1950) {
                let b = try await CityMap.shared.block(c, grid: g, clear: [], radius: 37, full: high < 1950)
                pulse.stage = "ставим \(c.key) на \(Int(high))"
                await s.add(b)
                pulse.stage = "после \(c.key) на \(Int(high))"
            }
            try await Task.sleep(for: .milliseconds(900))
        }
        pulse.stop()
        let worst = pulse.gaps.sorted { $0.0 > $1.0 }.prefix(7).map { "\(Int($0.0 * 1000)) \($0.1)" }
        print("CITY-PULSE кадров \(pulse.gaps.count), дольше 50 мс: \(pulse.gaps.filter { $0.0 > 0.05 }.count), худшие, мс: \(worst)")
        XCTAssertLessThan(pulse.gaps.map(\.0).max() ?? 0, 0.35, "экран замирает, пока строятся дома")
    }
}

/// Считает, сколько прошло между кадрами главного потока.
@MainActor private final class Pulse: NSObject {
    private(set) var gaps: [(Double, String)] = []
    var stage = ""
    private var last = CACurrentMediaTime(), link: CADisplayLink?
    override init() {
        super.init()
        link = CADisplayLink(target: self, selector: #selector(beat))
        link?.add(to: .main, forMode: .common)
    }
    func reset() { gaps = [] }
    func stop() { link?.invalidate() }
    @objc private func beat() { let t = CACurrentMediaTime(); gaps.append((t - last, stage)); last = t }
}

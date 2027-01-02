import SceneKit

/// Место с товаром: зелёная модель раздела в круге; выбрали — на её месте фото из объявления и цена.
/// Несколько объявлений в одном месте — одна модель и число.
@MainActor
final class CityThing {
    private static let size: Float = 42
    let node = SCNNode()
    let place: CityPlace
    var at: Meters { place.at }
    var items: [CityItem] { place.items }
    private let model = SCNNode()
    private let card = SCNNode()
    private let tilt = SCNNode()
    private let stand = SCNNode()
    private var scale: Float = 1
    private let photo = SCNNode()
    private var plate: SCNNode?
    private var count: SCNNode?
    private var shown: Int?
    private var modelTop: Float = 30
    private let ring: SCNNode, ink: CityInk
    /// Цена над моделью — у ближайших к человеку: остальные места тихие, чтобы не пестрило.
    private var near = false

    init(_ place: CityPlace, _ ink: CityInk) {
        self.place = place
        self.ink = ink
        ring = ink.circle(ink.paint.ring, radius: CityPlace.radius, fill: 0.14)
        let at = place.at, items = place.items
        node.simdPosition = SIMD3(at.x, 1.6, at.y)
        node.addChildNode(ring)
        if let (g, h) = CityModels.geometry(items[0].card.subcategory ?? "all") {
            g.materials = [ink.thing]
            model.geometry = g
            model.simdScale = SIMD3(repeating: Self.size)
            model.eulerAngles.y = -0.35
            modelTop = h * Self.size
        }
        // Модель всегда стоит к зрителю вполоборота: ребром велосипед или картину не узнать.
        let face = SCNBillboardConstraint()
        face.freeAxes = .Y
        stand.constraints = [face]
        stand.addChildNode(model)
        node.addChildNode(stand)
        // Сквозь дома модель видна слабым силуэтом — товар не теряется за высоким домом.
        if let g = model.geometry?.copy() as? SCNGeometry {
            g.materials = [ink.ghost]
            let n = SCNNode(geometry: g)
            n.castsShadow = false
            n.renderingOrder = 5      // после домов, но до самой модели: где её видно, она ляжет поверх
            model.renderingOrder = 6
            model.addChildNode(n)
        }
        card.addChildNode(tilt)
        tilt.addChildNode(photo)
        tilt.eulerAngles.x = -0.62   // смотрим сверху — фото чуть запрокинуто к зрителю, иначе выглядит сплющенным
        let turn = SCNBillboardConstraint()
        turn.freeAxes = .Y
        card.constraints = [turn]
        card.isHidden = true
        node.addChildNode(card)
        tag()
    }

    /// Плашка над моделью: цена, число объявлений или и то и другое.
    private func tag() {
        count?.removeFromParentNode()
        count = nil
        let many = items.count > 1 ? "\(items.count) \(Fmt.plural(items.count, "объявление", "объявления", "объявлений"))" : items[0].price
        guard near || items.count > 1 else { return }
        let n = ink.label(near ? many : String(items.count))
        n.simdPosition.y = modelTop * scale + 5
        n.isHidden = shown != nil
        node.addChildNode(n)
        count = n
    }

    func bring(near on: Bool) { if on != near { near = on; tag() } }

    /// Плашки держат размер на экране: чем дальше камера, тем они крупнее в городе.
    func labels(_ k: Float, scale s: Float) {
        if s != scale {   // совсем близко модель и фото меньше: иначе закроют весь двор
            scale = s
            stand.simdScale = SIMD3(repeating: s)
            tilt.simdScale = SIMD3(repeating: s)
            count?.simdPosition.y = modelTop * s + 5
        }
        count?.simdScale = SIMD3(repeating: k * 0.84)
        plate?.simdScale = SIMD3(repeating: k / s)
    }

    func show(_ item: CityItem?, k: Float) {
        guard item?.id != shown else { return }
        let was = shown
        shown = item?.id
        plate?.removeFromParentNode()
        plate = nil
        count?.isHidden = item != nil
        ring.removeAllActions()
        ring.opacity = 1
        guard let item else {
            card.runAction(.sequence([.scale(to: 0.01, duration: 0.18), .hide()]))
            model.isHidden = false
            model.runAction(.scale(to: CGFloat(Self.size), duration: 0.28))
            return
        }
        if was == nil {
            model.runAction(.sequence([.scale(to: 0.01, duration: 0.2), .hide()]))
            card.removeAllActions()
            card.isHidden = false
            card.simdScale = SIMD3(repeating: 0.01)
            let up = SCNAction.scale(to: 1.25, duration: 0.32)
            up.timingMode = .easeOut
            card.runAction(.sequence([.wait(duration: 0.16), up]))
        }
        // Круг выбранного товара мягко дышит.
        let slow = SCNAction.fadeOpacity(to: 0.55, duration: 1.3), back = SCNAction.fadeOpacity(to: 1, duration: 1.3)
        slow.timingMode = .easeInEaseOut; back.timingMode = .easeInEaseOut
        ring.runAction(.repeatForever(.sequence([slow, back])))
        let p = ink.label(item.price, bright: true)
        p.simdScale = SIMD3(repeating: k / scale)
        tilt.addChildNode(p)
        plate = p
        frame(nil)
        guard let url = API.shared.media(item.card.photo) else { return }
        Task { [weak self] in
            guard let img = await ImageCache.shared.load(url, px: 768), let self, self.shown == item.id else { return }
            self.frame(img)
        }
    }

    /// Фото в тонкой рамке на ножке; пока грузится — тёмная карточка.
    private func frame(_ img: UIImage?) {
        photo.childNodes.forEach { $0.removeFromParentNode() }
        let ratio = img.map { min(1.25, max(0.75, $0.size.width / max(1, $0.size.height))) } ?? 0.85
        let h: CGFloat = ratio > 1 ? 34 : 40, w = h * ratio
        plate?.simdPosition = SIMD3(0, Float(h) + 10, 1)   // цена — над верхним краем фото
        let back = SCNPlane(width: w + 2, height: h + 2), pic = SCNPlane(width: w, height: h)
        back.cornerRadius = 4; pic.cornerRadius = 3.2
        back.materials = [CityInk.plain(CityInk.lime)]
        pic.materials = [CityInk.plain(img.map { Self.crop($0, ratio) } ?? UIColor(hex: 0x24262C))]
        let leg = SCNNode(geometry: SCNPlane(width: 1, height: 7)), a = SCNNode(geometry: back), b = SCNNode(geometry: pic)
        leg.geometry?.materials = [CityInk.plain(CityInk.lime)]
        leg.simdPosition.y = 3.5
        a.simdPosition = SIMD3(0, Float(h / 2) + 7, 0)
        b.simdPosition = SIMD3(0, Float(h / 2) + 7, 0.4)
        for (k, n) in [leg, a, b].enumerated() {
            n.castsShadow = false
            n.renderingOrder = 14 + k   // после пути: линия не просвечивает через фото
            photo.addChildNode(n)
        }
    }

    private static func crop(_ img: UIImage, _ ratio: CGFloat) -> UIImage {
        let s = img.size, k = max(ratio / s.width, 1 / s.height) * 640
        return CityInk.draw(CGSize(width: 640 * ratio / 3, height: 640 / 3)) { r, _ in
            let w = s.width * k / 3, h = s.height * k / 3
            img.draw(in: CGRect(x: (r.width - w) / 2, y: (r.height - h) / 2, width: w, height: h))
        }
    }
}

/// Место на карте: одно объявление или несколько рядом.
struct CityPlace {
    /// Круг — это и точность места: точный адрес продавца не показываем.
    static let radius: Float = 46
    let at: Meters
    let items: [CityItem]
}

/// Объявление на карте города.
struct CityItem: Identifiable, Equatable {
    let card: ListingCard
    let place: String
    let at: Meters
    var id: Int { card.id }
    var price: String { VariantText.price(card.sale?.price ?? card.price, unit: card.priceUnit, from: card.variants?.priceFrom == true) }
}

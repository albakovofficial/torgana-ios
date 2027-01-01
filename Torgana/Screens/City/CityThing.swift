import SceneKit

/// Место с товаром: зелёная модель раздела в круге; выбрали — на её месте фото из объявления и цена.
/// Несколько объявлений в одном месте — одна модель и число.
@MainActor
final class CityThing {
    /// Круг — это и точность места: точный адрес продавца не показываем.
    nonisolated static let radius: Float = 46
    private static let size: Float = 42
    let node = SCNNode()
    let at: Meters
    let items: [CityItem]
    private let model = SCNNode()
    private let card = SCNNode()
    private let tilt = SCNNode()
    private let photo = SCNNode()
    private var plate: SCNNode?
    private var count: SCNNode?
    private var shown: Int?
    private var modelTop: Float = 30

    init(at: Meters, items: [CityItem]) {
        self.at = at
        self.items = items
        node.simdPosition = SIMD3(at.x, 1.6, at.y)
        node.addChildNode(CityInk.circle(CityInk.lime, radius: Self.radius))
        if let (g, h) = CityModels.geometry(items[0].card.subcategory ?? "all") {
            model.geometry = g
            model.simdScale = SIMD3(repeating: Self.size)
            model.eulerAngles.y = -0.35
            modelTop = h * Self.size
        }
        // Модель всегда стоит к зрителю вполоборота: ребром велосипед или картину не узнать.
        let stand = SCNNode(), face = SCNBillboardConstraint()
        face.freeAxes = .Y
        stand.constraints = [face]
        stand.addChildNode(model)
        node.addChildNode(stand)
        // Сквозь дома модель видна слабым силуэтом — товар не теряется за высоким домом.
        if let g = model.geometry?.copy() as? SCNGeometry {
            g.materials = [CityInk.ghost]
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
        if items.count > 1 {
            let n = CityInk.label(String(items.count), fill: CityInk.lime, ink: CityInk.onLime)
            n.simdPosition.y = modelTop + 4
            node.addChildNode(n)
            count = n
        }
    }

    /// Плашки держат размер на экране: чем дальше камера, тем они крупнее в городе.
    func labels(_ k: Float) {
        count?.simdScale = SIMD3(repeating: k)
        plate?.simdScale = SIMD3(repeating: k)
    }

    func show(_ item: CityItem?, k: Float) {
        guard item?.id != shown else { return }
        let was = shown
        shown = item?.id
        plate?.removeFromParentNode()
        plate = nil
        count?.isHidden = item != nil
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
        let p = CityInk.label(item.price, fill: CityInk.lime, ink: CityInk.onLime)
        p.simdScale = SIMD3(repeating: k)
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

/// Объявление на карте города.
struct CityItem: Identifiable, Equatable {
    let card: ListingCard
    let place: String
    let at: Meters
    var id: Int { card.id }
    var price: String { VariantText.price(card.sale?.price ?? card.price, unit: card.priceUnit, from: card.variants?.priceFrom == true) }
}

import SceneKit

/// Картинка подписи: что написать и как. Рисуется не на главном потоке — карта в это время не ждёт.
struct CityPicture: Sendable, Hashable {
    enum Look: Sendable, Hashable { case street, mark(CityMark.Kind, icon: String?) }
    let text: String, look: Look

    func draw(_ p: CityPaint) -> UIImage {
        let halo = UIColor(hex: p.halo), strong = UIColor(hex: p.label), quiet = UIColor(hex: p.soft)
        switch look {
        case .street: return Self.word(text, 20, quiet, halo)
        case .mark(.city, _): return Self.word(text, 20, strong, halo)
        case .mark(.district, _): return Self.word(text, 15.5, strong, halo)
        case .mark(.quarter, _): return Self.word(text, 13.5, quiet, halo)
        case .mark(.metro, _): return Self.badge(text, 13.5, strong, halo, UIColor(hex: 0xC8463C)) { r in
            let m = NSAttributedString(string: "М", attributes: [.font: UIFont(name: "Onest-Bold", size: 13) ?? .boldSystemFont(ofSize: 13), .foregroundColor: UIColor.white]), s = m.size()
            m.draw(at: CGPoint(x: r.midX - s.width / 2, y: r.midY - s.height / 2))
        }
        case .mark(.sight, let icon):
            return Self.badge(text, 12.5, quiet, halo, UIColor(hex: p.dark ? 0x5A6172 : 0x7C8597)) { r in
                let names = ["rail": "tram.fill", "mall": "bag.fill", "theatre": "theatermasks.fill", "museum": "building.columns.fill", "hospital": "cross.fill", "university": "graduationcap.fill", "stadium": "sportscourt.fill", "market": "basket.fill"]
                guard let i = UIImage(systemName: names[icon ?? ""] ?? "mappin", withConfiguration: UIImage.SymbolConfiguration(pointSize: 9.5, weight: .bold))?.withTintColor(.white, renderingMode: .alwaysOriginal) else { return }
                i.draw(at: CGPoint(x: r.midX - i.size.width / 2, y: r.midY - i.size.height / 2))
            }
        }
    }

    /// Буквы с обводкой под цвет карты: читаются и на дороге, и поверх крыши.
    private static func word(_ text: String, _ size: CGFloat, _ ink: UIColor, _ halo: UIColor) -> UIImage {
        let font = UIFont(name: "Onest-SemiBold", size: size) ?? .systemFont(ofSize: size, weight: .semibold)
        let back = NSAttributedString(string: text, attributes: [.font: font, .strokeColor: halo, .strokeWidth: 20, .foregroundColor: halo])
        let front = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: ink]), s = front.size()
        return CityInk.draw(CGSize(width: ceil(s.width) + 8, height: size * 1.5)) { r, _ in
            let at = CGPoint(x: 4, y: (r.height - s.height) / 2)
            back.draw(at: at)
            front.draw(at: at)
        }
    }

    /// Значок в круге и подпись под ним.
    private static func badge(_ text: String, _ size: CGFloat, _ ink: UIColor, _ halo: UIColor, _ fill: UIColor, _ icon: (CGRect) -> Void) -> UIImage {
        let w = word(text, size, ink, halo), side: CGFloat = 21
        return CityInk.draw(CGSize(width: max(w.size.width, side), height: side + w.size.height)) { r, _ in
            let c = CGRect(x: r.midX - side / 2, y: 0, width: side, height: side)
            halo.setFill(); UIBezierPath(ovalIn: c).fill()
            fill.setFill(); UIBezierPath(ovalIn: c.insetBy(dx: 1.2, dy: 1.2)).fill()
            icon(c)
            w.draw(at: CGPoint(x: (r.width - w.size.width) / 2, y: side))
        }
    }
}

/// Готовые картинки подписей. Чего нет — рисуем в стороне и зовём, когда готово.
@MainActor
final class CityPictures {
    private let paint: CityPaint
    private var ready: [CityPicture: SCNMaterial] = [:]
    private var sizes: [CityPicture: CGSize] = [:]
    init(_ p: CityPaint) { paint = p }

    func get(_ k: CityPicture) -> (SCNMaterial, CGSize)? { ready[k].flatMap { m in sizes[k].map { (m, $0) } } }

    func need(_ list: [CityPicture], then done: @escaping @MainActor () -> Void) {
        let new = Set(list).filter { ready[$0] == nil }, paint = paint
        guard !new.isEmpty else { done(); return }
        if ready.count > 900 { ready = ready.filter { list.contains($0.key) } }   // за долгую прогулку картинок не копим
        Task {
            let made = await Task.detached(priority: .userInitiated) { new.map { ($0, $0.draw(paint)) } }.value
            for (k, img) in made { ready[k] = CityInk.plain(img, depth: false); sizes[k] = img.size }
            done()
        }
    }

    /// Плоскость с картинкой; height — высота в метрах, нет — в точках картинки.
    func plane(_ k: CityPicture, height: CGFloat? = nil) -> SCNNode? {
        guard let (m, s) = get(k) else { return nil }
        let h = height ?? s.height, p = SCNPlane(width: s.width * h / s.height, height: h)
        p.materials = [m]
        let n = SCNNode(geometry: p)
        n.castsShadow = false
        return n
    }
}

/// Метро, районы и ориентиры: показываем то, что в кадре и не налезает друг на друга; важное — первым.
@MainActor
final class CityLabels {
    let node = SCNNode()
    private let pictures: CityPictures
    private var all: [CityMark] = []
    private var shown: [Int: SCNNode] = [:]
    private var last: CityLook?
    private var turn = 0

    init(_ p: CityPictures) { pictures = p }

    func set(_ list: [CityMark]) {
        all = list
        shown.values.forEach { $0.removeFromParentNode() }
        shown = [:]
        last = nil
    }

    /// busy — кружки товаров и «Вы здесь»: середина и половина ширины в точках экрана.
    func look(_ l: CityLook, _ frame: CityFrame, busy: [(Meters, Float)], force: Bool) {
        for n in shown.values { n.simdScale = SIMD3(repeating: l.point) }
        if !force, let o = last, abs(log2(l.distance / o.distance)) < 0.22, abs(l.yaw - o.yaw) < 0.3, CityShape.length(l.target - o.target) < l.distance * 0.16 { return }
        last = l
        let p = l.point, tip = sin(l.pitch), right = Meters(cos(l.yaw), -sin(l.yaw)), down = Meters(sin(l.yaw), cos(l.yaw)), wide = frame.grown(1.35)
        let spot = { (m: Meters) in let v = m - l.target; return SIMD2((v.x * right.x + v.y * right.y) / p, (v.x * down.x + v.y * down.y) * tip / p) }
        var boxes: [(SIMD2<Float>, SIMD2<Float>)] = busy.map { (spot($0.0), SIMD2($0.1, 20)) }, want: [Int] = []
        for (i, a) in all.enumerated() where a.kind.seen.contains(l.distance) && wide.holds(a.at) {
            let icon = a.kind == .metro || a.kind == .sight, half = SIMD2(Float(a.text.count) * (icon ? 3.7 : 4.3) + 5, icon ? 20 : 11), at = spot(a.at)
            guard !boxes.contains(where: { abs($0.0.x - at.x) < $0.1.x + half.x && abs($0.0.y - at.y) < $0.1.y + half.y }) else { continue }
            boxes.append((at, half))
            want.append(i)
        }
        turn += 1
        let mine = turn, keys = want.map { key($0) }
        pictures.need(keys) { [weak self] in
            guard let self, self.turn == mine else { return }
            let keep = Set(want)
            for (i, n) in self.shown where !keep.contains(i) { n.removeFromParentNode(); self.shown[i] = nil }
            for (i, k) in zip(want, keys) where self.shown[i] == nil {
                guard let n = self.pictures.plane(k) else { continue }
                n.constraints = [SCNBillboardConstraint()]
                n.renderingOrder = self.all[i].kind == .metro ? 13 : 9
                n.simdPosition = SIMD3(self.all[i].at.x, 3, self.all[i].at.y)
                n.simdScale = SIMD3(repeating: self.last?.point ?? p)
                self.node.addChildNode(n)
                self.shown[i] = n
            }
        }
    }

    private func key(_ i: Int) -> CityPicture { CityPicture(text: all[i].text, look: .mark(all[i].kind, icon: all[i].icon)) }
}

import SceneKit

/// Подписи «Города»: названия улиц лежат вдоль дорог, номера — на крышах (вблизи), метро — значком. Тихие, серые: главное — товары.
@MainActor
final class CityWords {
    let node = SCNNode()
    private struct Street { let sign: CitySign; let node: SCNNode }
    private var streets: [CityCell: [CitySign]] = [:]
    private var shown: [Street] = []
    private var numbers: [CityCell: SCNNode] = [:]
    private var stations: [CityCell: [CitySpot]] = [:]
    /// Все станции города сразу — если он лежит в приложении: видны и там, где дома ещё не построены.
    var whole: [CitySpot] = [] { didSet { if whole != oldValue { arrange() } } }
    private var metro: [SCNNode] = []
    private var pictures: [String: UIImage] = [:]

    func add(_ b: CityBlock) {
        remove(b.cell)
        streets[b.cell] = b.signs
        stations[b.cell] = b.stations
        if let n = CityDigits.node(b.numbers) { numbers[b.cell] = n; node.addChildNode(n) }
        arrange()
    }

    func remove(_ c: CityCell) {
        guard streets[c] != nil else { return }
        streets[c] = nil
        stations[c] = nil
        numbers[c]?.removeFromParentNode()
        numbers[c] = nil
        arrange()
    }

    /// Улица приходит из нескольких квадратов — расставляем все названия заново, без повторов и наложений.
    private func arrange() {
        let all = streets.values.flatMap { $0 }.sorted { ($0.street, $1.text, $0.at.x) > ($1.street, $0.text, $1.at.x) }, keep = CitySign.visible(all)
        var old = shown
        shown = zip(all, keep).compactMap { s, on in
            guard on else { return nil }
            if let i = old.firstIndex(where: { $0.sign == s }) { return old.remove(at: i) }
            let n = Self.flat(picture(s.text))
            n.simdPosition = SIMD3(s.at.x, 1.2, s.at.y)
            node.addChildNode(n)
            return Street(sign: s, node: n)
        }
        old.forEach { $0.node.removeFromParentNode() }
        metro.forEach { $0.removeFromParentNode() }
        var done: [CitySpot] = []
        metro = (whole.isEmpty ? stations.values.flatMap { $0 } : whole).sorted { ($0.text, $0.at.x) < ($1.text, $1.at.x) }.compactMap { s in
            // Пересадочный узел записан точкой на каждой линии — значок один.
            guard !done.contains(where: { CityShape.length($0.at - s.at) < ($0.text == s.text ? 400 : 60) }) else { return nil }
            done.append(s)
            let n = Self.station(s.text)
            n.simdPosition = SIMD3(s.at.x, 6, s.at.y)
            node.addChildNode(n)
            return n
        }
    }

    /// Камера сдвинулась: держим размер букв, переворачиваем названия, чтобы их не читать вверх ногами, номера показываем вблизи.
    func look(_ l: CityLook) {
        let p = l.target, d = l.distance, yaw = l.yaw, right = Meters(cos(yaw), -sin(yaw)), k = min(1.5, max(0.3, d / 900))
        for s in shown {
            let along = s.sign.dir.x * right.x + s.sign.dir.y * right.y, v = along < 0 ? -s.sign.dir : s.sign.dir
            s.node.eulerAngles.y = atan2(-v.y, v.x)
            s.node.simdScale = SIMD3(repeating: k * CitySign.size)
            s.node.isHidden = CityShape.length(s.sign.at - p) > d * 0.95 || (s.sign.street < 12 && d > 1150) || d > 2000
        }
        for n in numbers.values { n.isHidden = d > 720 }
        for n in metro { n.simdScale = SIMD3(repeating: d * 0.0175); n.isHidden = d > CityOver.metro }
    }

    /// Надпись высотой 1, лежащая на земле.
    private static func flat(_ img: UIImage) -> SCNNode {
        let p = SCNPlane(width: img.size.width / img.size.height * 1.5, height: 1.5), m = CityInk.plain(img, depth: false)
        p.materials = [m]
        let lay = SCNNode(geometry: p), n = SCNNode()
        lay.eulerAngles.x = -.pi / 2
        lay.castsShadow = false
        lay.renderingOrder = 8
        n.addChildNode(lay)
        return n
    }

    private func picture(_ text: String) -> UIImage {
        if let i = pictures[text] { return i }
        let i = Self.draw(text, size: 20, ink: UIColor(hex: 0x9EA1AD))
        pictures[text] = i
        return i
    }

    /// Буквы с тёмной обводкой: читаются и на дороге, и поверх крыши.
    static func draw(_ text: String, size: CGFloat, ink: UIColor) -> UIImage {
        let font = UIFont(name: "Onest-SemiBold", size: size) ?? .systemFont(ofSize: size, weight: .semibold)
        let back = NSAttributedString(string: text, attributes: [.font: font, .strokeColor: UIColor(hex: 0x0F1013), .strokeWidth: 13, .foregroundColor: UIColor(hex: 0x0F1013)])
        let front = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: ink])
        let s = front.size()
        return CityInk.draw(CGSize(width: ceil(s.width) + 8, height: size * 1.5)) { r, _ in
            let at = CGPoint(x: 4, y: (r.height - s.height) / 2)
            back.draw(at: at)
            front.draw(at: at)
        }
    }

    /// «М» в круге и название станции.
    private static func station(_ name: String) -> SCNNode {
        let word = draw(name, size: 17, ink: UIColor(hex: 0xE4E5EA)), side: CGFloat = 26
        let img = CityInk.draw(CGSize(width: max(word.size.width, side), height: side + word.size.height)) { r, _ in
            UIColor(hex: 0xC8463C).setFill()
            UIBezierPath(ovalIn: CGRect(x: r.midX - side / 2, y: 0, width: side, height: side).insetBy(dx: 1, dy: 1)).fill()
            let m = NSAttributedString(string: "М", attributes: [.font: UIFont(name: "Onest-Bold", size: 15) ?? .boldSystemFont(ofSize: 15), .foregroundColor: UIColor.white]), s = m.size()
            m.draw(at: CGPoint(x: r.midX - s.width / 2, y: (side - s.height) / 2))
            word.draw(at: CGPoint(x: (r.width - word.size.width) / 2, y: side))
        }
        let p = SCNPlane(width: img.size.width / 34, height: img.size.height / 34)
        p.materials = [CityInk.plain(img, depth: false)]
        let n = SCNNode(geometry: p)
        n.constraints = [SCNBillboardConstraint()]
        n.renderingOrder = 13
        n.castsShadow = false
        return n
    }
}

/// Номера домов квадрата — одной деталью: сотни надписей за один приём. Разворот к зрителю и размер считает шейдер.
@MainActor
private enum CityDigits {
    private static let letters = Array("0123456789/АБВГДЕЖЗИКЛМНПРСТабвгдежзиклмнпрст-")
    private static let cell = CGSize(width: 24, height: 30), columns = 12
    private static let rows = (letters.count + columns - 1) / columns
    private static let font = UIFont(name: "Onest-SemiBold", size: 21) ?? .systemFont(ofSize: 21, weight: .semibold)
    private static let widths = letters.map { NSAttributedString(string: String($0), attributes: [.font: font]).size().width }
    private static let index = Dictionary(uniqueKeysWithValues: letters.enumerated().map { ($1, $0) })

    private static let ink: SCNMaterial = {
        let img = CityInk.draw(CGSize(width: cell.width * CGFloat(columns), height: cell.height * CGFloat(rows))) { _, _ in
            for (i, c) in letters.enumerated() {
                let s = NSAttributedString(string: String(c), attributes: [.font: font, .foregroundColor: UIColor(hex: 0x9093A0)]), size = s.size()
                s.draw(at: CGPoint(x: CGFloat(i % columns) * cell.width + (cell.width - size.width) / 2, y: CGFloat(i / columns) * cell.height + (cell.height - size.height) / 2))
            }
        }
        let m = CityInk.plain(img, depth: false)
        m.readsFromDepthBuffer = true   // номер дальнего дома не просвечивает через ближний
        m.isDoubleSided = true
        // Все точки буквы стоят в середине крыши, сдвиг буквы записан в нормаль: шейдер раскладывает их вправо и вперёд от зрителя.
        m.shaderModifiers = [.geometry: """
        #pragma body
        float3 side = normalize(float3(scn_frame.inverseViewTransform[0].x, 0.0, scn_frame.inverseViewTransform[0].z));
        float3 ahead = float3(side.z, 0.0, -side.x);
        float far = length(scn_frame.inverseViewTransform[3].xyz - _geometry.position.xyz);
        float size = clamp(far / 620.0, 0.45, 1.15);
        _geometry.position.xyz += (side * _geometry.normal.x + ahead * _geometry.normal.y) * size;
        """]
        return m
    }()

    static func node(_ list: [CitySpot]) -> SCNNode? {
        var m = CityMesh()
        let tall: Float = 9, k = tall / Float(cell.height), w = Float(cell.width) * k
        for s in list {
            let text = s.text.replacingOccurrences(of: " ", with: "").compactMap { index[$0] }.prefix(7)
            guard !text.isEmpty else { continue }
            let steps = text.map { Float(widths[$0]) * k }
            var x = -steps.reduce(0, +) / 2
            for (g, step) in zip(text, steps) {
                let mid = x + step / 2, at = UInt32(m.pos.count), u = Float(g % columns) / Float(columns), v = Float(g / columns) / Float(rows), du = 1 / Float(columns), dv = 1 / Float(rows)
                for (a, b, tu, tv) in [(-w / 2, -tall / 2, u, v + dv), (w / 2, -tall / 2, u + du, v + dv), (w / 2, tall / 2, u + du, v), (-w / 2, tall / 2, u, v)] as [(Float, Float, Float, Float)] {
                    m.pos.append(SIMD3(s.at.x, s.height + 0.8, s.at.y)); m.nor.append(SIMD3(mid + a, b, 0)); m.uv.append(SIMD2(tu, tv))
                }
                m.idx += [at, at + 1, at + 2, at, at + 2, at + 3]
                x += step
            }
        }
        let n = CityInk.node(m, ink)
        n?.renderingOrder = 7
        return n
    }
}

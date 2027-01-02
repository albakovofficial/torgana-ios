import SceneKit

/// Названия улиц лежат вдоль дорог, номера — на крышах (вблизи). Вблизи названия берём из квадратов, выше — из вида издалека.
@MainActor
final class CityWords {
    let node = SCNNode()
    private let pictures: CityPictures
    private struct Street { let sign: CitySign; let node: SCNNode }
    private var near: [CityCell: [CitySign]] = [:]
    private var far: [[CitySign]] = []
    private var numbers: [CityCell: SCNNode] = [:]
    private var shown: [Street] = []
    private var last: CityLook?, level = -2, turn = 0
    /// Ниже первой высоты — точные названия из квадратов; дальше — три набора для взгляда сверху.
    private static let steps: [Float] = [1700, 3000, 5200, 9000], base: [Float] = [900, 2300, 4000, 6900]

    /// Где лежат названия улиц — туда не ставим значки; половина ширины — в точках экрана. changed — набор только что сменился.
    private(set) var taken: [(Meters, Float)] = []
    private var fresh = false
    var changed: Bool { defer { fresh = false }; return fresh }

    init(_ p: CityPictures) { pictures = p }

    func set(far list: [[CitySign]]) { far = list; level = -2 }

    func add(_ c: CityCell, _ signs: [CitySign], _ digits: SCNGeometry?, _ ink: SCNMaterial) {
        remove(c)
        near[c] = signs
        if let n = CityInk.node(digits, ink, order: 7) { numbers[c] = n; node.addChildNode(n) }
        if level <= 0 { level = -2 }
    }

    func remove(_ c: CityCell) {
        guard near.removeValue(forKey: c) != nil else { return }
        numbers.removeValue(forKey: c)?.removeFromParentNode()
    }

    /// Камера сдвинулась: держим размер букв, переворачиваем названия, чтобы их не читать вверх ногами.
    func look(_ l: CityLook, _ frame: CityFrame) {
        let now = Self.steps.firstIndex { l.distance < $0 } ?? -1
        if now != level || last.map({ CityShape.length($0.target - l.target) > l.distance * 0.16 }) ?? true { last = l; level = now; choose(frame) }
        guard level >= 0 else { return }
        let right = Meters(cos(l.yaw), -sin(l.yaw)), base = Self.base[level]
        let k = (level == 0 ? 1 : CityFar.signScale[level - 1]) * min(1.4, max(level == 0 ? 0.28 : 0.7, l.distance / base)) * CitySign.size
        for s in shown {
            let v = s.sign.dir.x * right.x + s.sign.dir.y * right.y < 0 ? -s.sign.dir : s.sign.dir
            s.node.eulerAngles.y = atan2(-v.y, v.x)
            s.node.simdScale = SIMD3(repeating: k)
        }
        for n in numbers.values { n.isHidden = l.distance > 720 }
    }

    private func choose(_ frame: CityFrame) {
        let wide = frame.grown(1.4)
        var want: [CitySign] = []
        if level == 0 {
            // Улица приходит из нескольких квадратов: без повторов и наложений, главные — первыми.
            let all = near.values.flatMap { $0 }.filter { wide.holds($0.at) }.sorted { ($0.street, $1.text, $0.at.x) > ($1.street, $0.text, $1.at.x) }
            want = zip(all, CitySign.visible(all)).filter(\.1).map(\.0)
        } else if level > 0, far.indices.contains(level - 1) { want = far[level - 1].filter { wide.holds($0.at) } }
        turn += 1
        let mine = turn
        pictures.need(want.map { CityPicture(text: $0.text, look: .street) }) { [weak self] in
            guard let self, self.turn == mine else { return }
            self.show(want)
            if let l = self.last { self.look(l, frame) }
        }
    }

    private func show(_ want: [CitySign]) {
        var old = shown, new: [Street] = []
        for s in want {
            if let i = old.firstIndex(where: { $0.sign == s }) { new.append(old.remove(at: i)); continue }
            guard let p = pictures.plane(CityPicture(text: s.text, look: .street), height: 1.5) else { continue }
            let n = SCNNode()
            p.eulerAngles.x = -.pi / 2
            p.renderingOrder = 8
            n.addChildNode(p)
            n.simdPosition = SIMD3(s.at.x, 1.2, s.at.y)
            node.addChildNode(n)
            new.append(Street(sign: s, node: n))
        }
        old.forEach { $0.node.removeFromParentNode() }
        shown = new
        let k: Float = level > 0 ? CityFar.signScale[level - 1] : 1
        taken = new.flatMap { s in [-0.36, 0, 0.36].map { (s.sign.at + s.sign.dir * (s.sign.length * k * $0), Float(9)) } }
        fresh = true
    }
}

/// Номера домов квадрата — одной деталью: сотни надписей за один приём. Разворот к зрителю и размер считает шейдер.
enum CityDigits {
    private static let letters = Array("0123456789/АБВГДЕЖЗИКЛМНПРСТабвгдежзиклмнпрст-")
    private static let cell = CGSize(width: 24, height: 30), columns = 12
    private static let rows = (letters.count + columns - 1) / columns
    private static let font = UIFont(name: "Onest-SemiBold", size: 21) ?? .systemFont(ofSize: 21, weight: .semibold)
    private static let widths = letters.map { NSAttributedString(string: String($0), attributes: [.font: font]).size().width }
    private static let index = Dictionary(uniqueKeysWithValues: letters.enumerated().map { ($1, $0) })

    @MainActor static func ink(_ paint: CityPaint) -> SCNMaterial {
        let img = CityInk.draw(CGSize(width: cell.width * CGFloat(columns), height: cell.height * CGFloat(rows))) { _, _ in
            for (i, c) in letters.enumerated() {
                let s = NSAttributedString(string: String(c), attributes: [.font: font, .foregroundColor: UIColor(hex: paint.soft)]), size = s.size()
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
        float size = clamp(far / 620.0, 0.35, 1.15);
        _geometry.position.xyz += (side * _geometry.normal.x + ahead * _geometry.normal.y) * size;
        """]
        return m
    }

    static func mesh(_ list: [CitySpot]) -> CityMesh {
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
        return m
    }
}

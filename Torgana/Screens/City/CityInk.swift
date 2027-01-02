import SceneKit
import SwiftUI

/// Материалы и картинки «Города». Краски — CityPaint: светлые и тёмные, вместе с темой телефона.
@MainActor
final class CityInk {
    nonisolated static let lime = UIColor(hex: 0xB5EC3E)
    nonisolated static let onLime = UIColor(hex: 0x14160D)

    let paint: CityPaint
    let ground, flat, roof, tree, grand, main, plates, thing, ghost, way, wayBehind: SCNMaterial
    /// Издалека: вода, парки, рельсы, кромка и полотно по классам дорог.
    let farWater, farParks, farRails: SCNMaterial, farEdge, farRoad: [SCNMaterial]

    init(_ p: CityPaint) {
        paint = p
        let c = { (h: UInt32) in UIColor(hex: h) }
        ground = Self.lambert(c(p.ground))
        flat = Self.lambert(Self.tints(p))
        flat.diffuse.magnificationFilter = .nearest
        flat.diffuse.minificationFilter = .nearest
        flat.diffuse.mipFilter = .none
        tree = Self.lambert(c(p.tree))
        plates = Self.lambert(c(p.roof))
        roof = Self.house(p)
        grand = Self.marked(p.grand, p)
        main = Self.marked(p.main, p)
        thing = Self.lambert(c(p.thing))
        thing.emission.contents = c(p.thing)
        thing.emission.intensity = p.dark ? 0.28 : 0.12
        ghost = Self.plain(c(p.thing).withAlphaComponent(0.3), depth: false)
        way = Self.plain(Self.dot(c(p.thing)))
        way.shaderModifiers = [.surface: """
        #pragma body
        float run = fract(_surface.diffuseTexcoord.x / 190.0 - scn_frame.time * 0.3);
        _surface.diffuse.rgb = mix(_surface.diffuse.rgb, float3(0.93, 1.0, 0.8), smoothstep(0.7, 1.0, run) * 0.8);
        """]
        wayBehind = Self.plain(c(p.thing).withAlphaComponent(0.25))
        wayBehind.readsFromDepthBuffer = false
        farWater = Self.plain(c(p.tints[.water] ?? 0), depth: false)
        farParks = Self.plain(c(p.tints[.park] ?? 0), depth: false)
        farRails = Self.wide(p.tints[.rail] ?? 0, 1.3, 0.5)
        let size: [(Double, Double)] = [(11, 1.5), (8, 1.3), (7, 0.95), (5.5, 0.75), (3.5, 0.5)], colors = [p.grand, p.grand, p.main, p.main, p.tints[.small] ?? 0]
        farEdge = size.map { Self.wide(p.tints[.edge] ?? 0, $0.0 + 0.9, $0.1 + 0.45) }
        farRoad = zip(size, colors).map { Self.wide($1, $0.0, $0.1) }
    }

    private static func tints(_ p: CityPaint) -> UIImage {
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 16, height: 1), format: f).image { _ in
            for t in CityTint.allCases { UIColor(hex: p.tints[t] ?? p.ground).setFill(); UIRectFill(CGRect(x: t.rawValue, y: 0, width: 1, height: 1)) }
        }
    }

    /// Цвет для шейдера — в линейной шкале.
    private static func linear(_ h: UInt32) -> NSValue {
        let f = { (s: UInt32) -> Float in let v = Float((h >> s) & 255) / 255; return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return NSValue(scnVector3: SCNVector3(f(16), f(8), f(0)))
    }

    /// Дома: крыша светлее стен, стены темнеют к земле; вечером в тёмной теме горят редкие окна — вблизи, издалека они тают.
    private static func house(_ p: CityPaint) -> SCNMaterial {
        let m = lambert(dot(UIColor(hex: p.roof)))   // картинка в одну точку: без неё шейдер не получает координаты стен
        m.shaderModifiers = [.surface: """
        #pragma arguments
        float3 wallInk;
        float evening;
        #pragma declaration
        float cityHash(float2 p) { return fract(sin(dot(p, float2(41.3, 289.1))) * 43758.5453); }
        #pragma body
        float2 t = _surface.diffuseTexcoord;
        float3 gold = float3(0.56, 0.37, 0.10);
        if (t.y < -0.5) {
            _surface.diffuse.rgb = t.y < -1.5 ? gold : _surface.diffuse.rgb * (0.94 + 0.12 * cityHash(float2(round(t.x), 3.0)));
        } else {
            float y = (scn_frame.inverseViewTransform * float4(_surface.position, 1.0)).y;
            float home = floor(t.x / 1000.0);
            float u = t.x - home * 1000.0;
            float shine = step(99.5, home);
            float3 wall = mix(wallInk * mix(0.75, 1.0, smoothstep(0.0, 20.0, y)), _surface.diffuse.rgb, 0.55 * (1.0 - smoothstep(0.4, 0.8, t.y)));
            _surface.diffuse.rgb = mix(wall, gold, shine);
            float floorNo = floor(t.y / 3.3);
            float v = fract(t.y / 3.3);
            float aa = max(fwidth(t.y / 3.3), 0.0001);
            float wide = mix(4.5, 11.0, cityHash(float2(floorNo, home)));
            float cell = floor(u / wide);
            float slit = smoothstep(0.38 - aa, 0.38 + aa, v) * (1.0 - smoothstep(0.58 - aa, 0.58 + aa, v)) * (1.0 - smoothstep(0.16, 0.34, aa));
            float lit = (1.0 - shine) * step(1.0 - evening * 0.3, cityHash(float2(cell + home, floorNo))) * step(0.8, fract(u / wide) * wide) * step(3.0, y) * step(1.5, t.y);
            _surface.emission.rgb = float3(0.46, 0.29, 0.12) * slit * lit;
        }
        """]
        m.setValue(linear(p.wall), forKey: "wallInk")
        m.setValue(NSNumber(value: p.dark ? evening() : -1), forKey: "evening")
        return m
    }

    /// Вечером окон горит больше, ночью и утром — меньше.
    nonisolated static func evening(hour: Int = Calendar.current.component(.hour, from: .now)) -> Float {
        switch hour { case 17...22: 1.0; case 23, 0, 7, 8, 16: 0.6; case 1...6: 0.2; default: 0.35 }
    }

    /// Дорога с разметкой: сплошная посередине, пунктир между полосами. Издалека линии тают, а не рябят.
    private static func marked(_ hex: UInt32, _ p: CityPaint) -> SCNMaterial {
        let m = lambert(dot(UIColor(hex: hex)))
        m.shaderModifiers = [.surface: """
        #pragma arguments
        float3 lineInk;
        #pragma body
        float2 t = _surface.diffuseTexcoord;
        float code = floor((t.y + 5.0) / 10.0);
        float one = step(19.5, code), lanes = code - one * 20.0;
        float q = (t.y - code * 10.0) * (lanes * 3.3 + 1.0) / 6.6 + lanes * 0.5;
        float n = round(q), px = max(fwidth(q) * 3.3, 0.001);
        float line = (1.0 - smoothstep(0.1, 0.1 + px, abs(q - n) * 3.3)) * clamp(0.22 / px, 0.0, 1.0) * step(0.5, n) * step(n, lanes - 0.5);
        float middle = (1.0 - one) * step(abs(n - floor(lanes * 0.5 + 0.1)), 0.1);
        float r = abs(fract(t.x / 9.0) - 0.5) * 9.0, soft = max(fwidth(t.x), 0.05);
        float dash = mix(1.0 - smoothstep(1.7, 1.7 + soft, r), 0.4, clamp(soft / 4.0 - 0.3, 0.0, 1.0));
        _surface.diffuse.rgb = mix(_surface.diffuse.rgb, lineInk, line * mix(dash, 1.0, middle));
        """]
        m.setValue(linear(p.tints[.zebra] ?? 0), forKey: "lineInk")
        return m
    }

    /// Дорога издалека: толщину на экране держит шейдер — не тоньше волоска и не уже настоящей.
    private static func wide(_ hex: UInt32, _ real: Double, _ thin: Double) -> SCNMaterial {
        let m = plain(UIColor(hex: hex), depth: false)
        m.isDoubleSided = true
        m.shaderModifiers = [.geometry: """
        #pragma body
        float away = length(scn_frame.inverseViewTransform[3].xyz - _geometry.position.xyz);
        _geometry.position.xyz += _geometry.normal.xyz * max(\(real), away * \(thin) * 0.00063);
        """]
        return m
    }

    static func lambert(_ c: Any) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .lambert
        m.diffuse.contents = c
        return m
    }

    /// Ровный цвет или картинка без света; поверх домов — depth: false.
    static func plain(_ c: Any, depth: Bool = true) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = c
        m.writesToDepthBuffer = depth
        m.readsFromDepthBuffer = depth
        return m
    }

    // MARK: Детали

    nonisolated static func source<V>(_ a: [V], _ s: SCNGeometrySource.Semantic, _ n: Int) -> SCNGeometrySource {
        SCNGeometrySource(data: a.withUnsafeBytes { Data($0) }, semantic: s, vectorCount: a.count, usesFloatComponents: true,
                          componentsPerVector: n, bytesPerComponent: 4, dataOffset: 0, dataStride: MemoryLayout<V>.stride)
    }

    /// Деталь для видеочипа — готовится не на главном потоке; краску получает позже.
    nonisolated static func shape(_ m: CityMesh) -> SCNGeometry? {
        guard !m.isEmpty else { return nil }
        return SCNGeometry(sources: [source(m.pos, .vertex, 3), source(m.nor, .normal, 3), source(m.uv, .texcoord, 2)],
                           elements: [SCNGeometryElement(data: m.idx.withUnsafeBytes { Data($0) }, primitiveType: .triangles, primitiveCount: m.idx.count / 3, bytesPerIndex: 4)])
    }

    static func node(_ g: SCNGeometry?, _ ink: SCNMaterial, shadow: Bool = false, order: Int = 0) -> SCNNode? {
        guard let g else { return nil }
        g.materials = [ink]
        let n = SCNNode(geometry: g)
        n.castsShadow = shadow
        n.renderingOrder = order
        return n
    }

    // MARK: Надписи и круги — картинками

    nonisolated static func dot(_ c: UIColor) -> UIImage { draw(CGSize(width: 4, height: 4)) { r, _ in c.setFill(); UIRectFill(r) } }

    nonisolated static func draw(_ size: CGSize, _ body: (CGRect, CGContext) -> Void) -> UIImage {
        let f = UIGraphicsImageRendererFormat()
        f.scale = 3
        f.opaque = false
        return UIGraphicsImageRenderer(size: size, format: f).image { body(CGRect(origin: .zero, size: size), $0.cgContext) }
    }

    /// Плашка с ценой, числом или «Вы здесь»: высота плашки — 1, ширина — по тексту. Всегда лицом к экрану и поверх домов.
    func label(_ text: String, bright: Bool = false) -> SCNNode {
        let img = plate(text, bright: bright)
        let p = SCNPlane(width: img.size.width / img.size.height, height: 1)
        p.materials = [Self.plain(img, depth: false)]
        let n = SCNNode(geometry: p)
        n.pivot = SCNMatrix4MakeTranslation(0, -0.5, 0)
        n.constraints = [SCNBillboardConstraint()]
        n.renderingOrder = 30
        n.castsShadow = false
        return n
    }

    private func plate(_ text: String, bright: Bool) -> UIImage {
        let font = UIFont(name: "Onest-Bold", size: 17) ?? .boldSystemFont(ofSize: 17)
        let s = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: bright ? Self.onLime : UIColor(hex: paint.onPlate)])
        let w = ceil(s.size().width) + 24, h: CGFloat = 34
        return Self.draw(CGSize(width: w, height: h)) { r, _ in
            let edge = UIBezierPath(roundedRect: r.insetBy(dx: 0.75, dy: 0.75), cornerRadius: 11)
            (bright ? Self.lime : UIColor(hex: paint.plate)).setFill()
            edge.fill()
            if !bright { UIColor(hex: paint.plateEdge).setStroke(); edge.lineWidth = 1; edge.stroke() }
            s.draw(at: CGPoint(x: 12, y: (h - s.size().height) / 2))
        }
    }

    /// Кружок «здесь столько-то объявлений»; одно — просто точка. Размер — в точках экрана.
    private var bunches: [Int: SCNMaterial] = [:]
    func bunch(_ n: Int) -> SCNNode {
        let side: CGFloat = n == 1 ? 20 : n < 10 ? 36 : n < 100 ? 42 : 50
        let m = bunches[n] ?? Self.plain(Self.draw(CGSize(width: side, height: side)) { r, _ in
            UIColor(hex: paint.dark ? 0x0F1013 : 0xFFFFFF).setFill(); UIBezierPath(ovalIn: r).fill()
            UIColor(hex: paint.dark ? 0xB5EC3E : 0x9BDB25).setFill(); UIBezierPath(ovalIn: r.insetBy(dx: 2.5, dy: 2.5)).fill()
            guard n > 1 else { return }
            let s = NSAttributedString(string: String(n), attributes: [.font: UIFont(name: "Onest-Bold", size: 16) ?? .boldSystemFont(ofSize: 16), .foregroundColor: Self.onLime]), z = s.size()
            s.draw(at: CGPoint(x: (side - z.width) / 2, y: (side - z.height) / 2))
        }, depth: false)
        bunches[n] = m
        let p = SCNPlane(width: side, height: side), node = SCNNode(geometry: p)
        p.materials = [m]
        node.constraints = [SCNBillboardConstraint()]
        node.renderingOrder = 32
        node.castsShadow = false
        return node
    }

    /// Круг на земле: мягкая заливка и тонкая кромка.
    func circle(_ hex: UInt32, radius: Float, edge: CGFloat = 0.9, fill: CGFloat = 0.2, depth: Bool = true) -> SCNNode {
        let side: CGFloat = 320, c = UIColor(hex: hex)
        let img = Self.draw(CGSize(width: side, height: side)) { r, _ in
            let p = UIBezierPath(ovalIn: r.insetBy(dx: 4, dy: 4))
            c.withAlphaComponent(fill).setFill()
            p.fill()
            c.withAlphaComponent(edge).setStroke()
            p.lineWidth = max(1, 4 * min(1, 46 / CGFloat(radius)))   // широкий круг — с такой же тонкой кромкой
            p.stroke()
        }
        let p = SCNPlane(width: CGFloat(radius) * 2, height: CGFloat(radius) * 2), m = Self.plain(img, depth: false)
        m.readsFromDepthBuffer = depth
        p.materials = [m]
        let n = SCNNode(geometry: p)
        n.eulerAngles.x = -.pi / 2
        n.renderingOrder = 10
        n.castsShadow = false
        return n
    }

    /// Точка человека: тёмная в белой кромке на светлой карте, белая — на тёмной.
    func person() -> SCNNode {
        let img = Self.draw(CGSize(width: 64, height: 64)) { r, _ in
            UIColor(hex: paint.dark ? 0x17181C : 0xFFFFFF).setFill(); UIBezierPath(ovalIn: r).fill()
            UIColor(hex: paint.dark ? 0xFFFFFF : 0x15171C).setFill(); UIBezierPath(ovalIn: r.insetBy(dx: 9, dy: 9)).fill()
        }
        let p = SCNPlane(width: 17, height: 17), n = SCNNode(geometry: p)
        p.materials = [Self.plain(img, depth: false)]
        n.eulerAngles.x = -.pi / 2
        n.renderingOrder = 21
        n.castsShadow = false
        return n
    }
}

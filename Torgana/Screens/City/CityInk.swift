import SceneKit
import SwiftUI

/// Краски «Города»: тёмный графит, тёплые окна и один яркий цвет для товаров. Город всегда тёмный — в обеих темах.
@MainActor
enum CityInk {
    static let sky = UIColor(hex: 0x0F1013)
    static let lime = UIColor(hex: 0xB5EC3E)
    static let onLime = UIColor(hex: 0x14160D)
    static let ground = lambert(UIColor(hex: 0x24262C))
    /// Дороги светлее земли: полотно, тёмная кромка, дворовые проезды и «зебра».
    static let road = lambert(UIColor(hex: 0x3A3D46))
    static let roadEdge = lambert(UIColor(hex: 0x15161A))
    static let yard = lambert(UIColor(hex: 0x343841))
    static let zebra = lambert(UIColor(hex: 0x8E919C))

    /// Главная дорога с разметкой: сплошная посередине, пунктир между полосами. Издалека линии тают, а не рябят.
    static let main: SCNMaterial = {
        let m = lambert(UIColor(hex: 0x4A4D58))
        m.diffuse.contents = dot(UIColor(hex: 0x4A4D58))   // как у домов: картинка в точку даёт шейдеру координаты
        m.shaderModifiers = [.surface: """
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
        _surface.diffuse.rgb = mix(_surface.diffuse.rgb, float3(0.36, 0.37, 0.41), line * mix(dash, 1.0, middle));
        """]
        return m
    }()

    /// Дороги издалека: толщину на экране держит шейдер — не тоньше волоска и не шире настоящей.
    static let far: [SCNMaterial] = ([(0x74777F, 11.0, 1.5), (0x666974, 8.0, 1.25), (0x50535D, 7.0, 0.85), (0x41444C, 5.0, 0.6), (0x34373F, 3.5, 0.5)] as [(UInt32, Double, Double)]).map { hex, real, thin in
        let m = plain(UIColor(hex: hex))
        m.isDoubleSided = true
        m.shaderModifiers = [.geometry: """
        #pragma body
        float away = length(scn_frame.inverseViewTransform[3].xyz - _geometry.position.xyz);
        _geometry.position.xyz += _geometry.normal.xyz * max(\(real), away * \(thin) * 0.00063);
        """]
        return m
    }
    static let park = lambert(UIColor(hex: 0x13251B))
    static let tree = lambert(UIColor(hex: 0x1B4D2F))
    static let water = lambert(UIColor(hex: 0x142836))

    /// Дома: крыша светлее стен, низ стен темнее, по стенам — редкие тёплые полоски окон (без картинок, расчётом).
    static let house: SCNMaterial = {
        let m = lambert(UIColor(hex: 0x3A3B42))
        m.diffuse.contents = dot(UIColor(hex: 0x3A3B42))   // картинка в одну точку: без неё шейдер не получает координаты стен
        m.shaderModifiers = [.surface: """
        float cityHash(float2 p) { return fract(sin(dot(p, float2(41.3, 289.1))) * 43758.5453); }
        #pragma body
        float2 t = _surface.diffuseTexcoord;
        float y = (scn_frame.inverseViewTransform * float4(_surface.position, 1.0)).y;
        if (t.y < -0.5) {
            // У каждого дома свой оттенок крыши; купола из золота.
            _surface.diffuse.rgb = t.y < -1.5 ? float3(0.46, 0.30, 0.085) : float3(0.050, 0.052, 0.066) * (0.78 + 0.5 * cityHash(float2(round(t.x), 3.0)));
            if (t.y < -1.5) { _surface.emission.rgb = float3(0.07, 0.042, 0.01); }
        } else {
            float home = floor(t.x / 1000.0);
            float u = t.x - home * 1000.0;
            float evening = \(evening());
            float gold = step(99.5, home);
            float3 wall = float3(0.046, 0.047, 0.056) * mix(0.4, 1.0, smoothstep(0.0, 22.0, y));
            _surface.diffuse.rgb = mix(mix(wall, float3(0.10, 0.104, 0.125), 1.0 - smoothstep(0.5, 0.9, t.y)), float3(0.46, 0.30, 0.085), gold);
            float floorNo = floor(t.y / 3.3);
            float v = fract(t.y / 3.3);
            float aa = max(fwidth(t.y / 3.3), 0.0001);
            float wide = mix(4.5, 13.0, cityHash(float2(floorNo, home)));
            float cell = floor(u / wide);
            float slit = smoothstep(0.42 - aa, 0.42 + aa, v) * (1.0 - smoothstep(0.56 - aa, 0.56 + aa, v)) * clamp(0.28 / aa, 0.0, 1.0);
            float lit = (1.0 - gold) * step(0.5 - evening * 0.3, cityHash(float2(floor(u / 38.0), home))) * step(0.55 - evening * 0.2, cityHash(float2(cell + home, floorNo)))
                * step(0.7, fract(u / wide) * wide) * step(4.0, y) * step(1.5, t.y);
            _surface.emission.rgb = float3(0.34, 0.20, 0.075) * slit * lit * (0.45 + 0.55 * cityHash(float2(floorNo, cell)));
        }
        """]
        return m
    }()

    /// Вечером окон горит больше, ночью и утром — меньше.
    static func evening(hour: Int = Calendar.current.component(.hour, from: .now)) -> Float {
        switch hour { case 17...22: 1.0; case 23, 0, 7, 8, 16: 0.5; case 1...6: 0.1; default: 0.25 }
    }

    static let thing: SCNMaterial = {
        let m = lambert(lime)
        m.emission.contents = lime.withAlphaComponent(1)
        m.emission.intensity = 0.28
        return m
    }()

    /// Силуэт модели за домом.
    static let ghost = plain(lime.withAlphaComponent(0.3), depth: false)

    /// Линия пути: по ней бежит светлый отблеск.
    static let way: SCNMaterial = {
        let m = plain(dot(lime))
        m.shaderModifiers = [.surface: """
        #pragma body
        float run = fract(_surface.diffuseTexcoord.x / 190.0 - scn_frame.time * 0.3);
        _surface.diffuse.rgb = mix(_surface.diffuse.rgb, float3(0.93, 1.0, 0.8), smoothstep(0.7, 1.0, run) * 0.8);
        """]
        return m
    }()
    /// То же сквозь дома — еле видно, чтобы путь не обрывался за стеной.
    static let wayBehind: SCNMaterial = { let m = plain(lime.withAlphaComponent(0.2)); m.readsFromDepthBuffer = false; return m }()

    static func lambert(_ c: UIColor) -> SCNMaterial {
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

    static func source<V>(_ a: [V], _ s: SCNGeometrySource.Semantic, _ n: Int) -> SCNGeometrySource {
        SCNGeometrySource(data: a.withUnsafeBytes { Data($0) }, semantic: s, vectorCount: a.count, usesFloatComponents: true,
                          componentsPerVector: n, bytesPerComponent: 4, dataOffset: 0, dataStride: MemoryLayout<V>.stride)
    }

    static func node(_ m: CityMesh, _ ink: SCNMaterial, shadow: Bool = false) -> SCNNode? {
        guard !m.isEmpty else { return nil }
        let g = SCNGeometry(sources: [source(m.pos, .vertex, 3), source(m.nor, .normal, 3), source(m.uv, .texcoord, 2)],
                            elements: [SCNGeometryElement(data: m.idx.withUnsafeBytes { Data($0) }, primitiveType: .triangles, primitiveCount: m.idx.count / 3, bytesPerIndex: 4)])
        g.materials = [ink]
        let n = SCNNode(geometry: g)
        n.castsShadow = shadow
        return n
    }

    // MARK: Надписи и круги — картинками

    static func dot(_ c: UIColor) -> UIImage { draw(CGSize(width: 4, height: 4)) { r, _ in c.setFill(); UIRectFill(r) } }

    static func draw(_ size: CGSize, _ body: (CGRect, CGContext) -> Void) -> UIImage {
        let f = UIGraphicsImageRendererFormat()
        f.scale = 3
        f.opaque = false
        return UIGraphicsImageRenderer(size: size, format: f).image { body(CGRect(origin: .zero, size: size), $0.cgContext) }
    }

    /// Плашка с ценой, числом или «Вы здесь»: высота плашки — 1, ширина — по тексту. Всегда лицом к экрану и поверх домов.
    static func label(_ text: String, fill: UIColor, ink: UIColor) -> SCNNode {
        let img = plate(text, fill: fill, ink: ink)
        let p = SCNPlane(width: img.size.width / img.size.height, height: 1)
        p.materials = [plain(img, depth: false)]
        let n = SCNNode(geometry: p)
        n.pivot = SCNMatrix4MakeTranslation(0, -0.5, 0)
        n.constraints = [SCNBillboardConstraint()]
        n.renderingOrder = 30
        n.castsShadow = false
        return n
    }

    static func plate(_ text: String, fill: UIColor, ink: UIColor) -> UIImage {
        let font = UIFont(name: "Onest-Bold", size: 17) ?? .boldSystemFont(ofSize: 17)
        let s = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: ink])
        let w = ceil(s.size().width) + 24, h: CGFloat = 34
        return draw(CGSize(width: w, height: h)) { r, _ in
            fill.setFill()
            UIBezierPath(roundedRect: r, cornerRadius: 11).fill()
            s.draw(at: CGPoint(x: 12, y: (h - s.size().height) / 2))
        }
    }

    /// Кружок «здесь столько-то объявлений»; одно — просто точка. Размер — в точках экрана.
    static func bunch(_ n: Int) -> SCNNode {
        let side: CGFloat = n == 1 ? 18 : n < 10 ? 34 : n < 100 ? 40 : 48
        let img = draw(CGSize(width: side, height: side)) { r, _ in
            sky.setFill(); UIBezierPath(ovalIn: r).fill()
            lime.setFill(); UIBezierPath(ovalIn: r.insetBy(dx: 2, dy: 2)).fill()
            guard n > 1 else { return }
            let s = NSAttributedString(string: String(n), attributes: [.font: UIFont(name: "Onest-Bold", size: 15) ?? .boldSystemFont(ofSize: 15), .foregroundColor: onLime]), z = s.size()
            s.draw(at: CGPoint(x: (side - z.width) / 2, y: (side - z.height) / 2))
        }
        let p = SCNPlane(width: side, height: side), node = SCNNode(geometry: p)
        p.materials = [plain(img, depth: false)]
        node.constraints = [SCNBillboardConstraint()]
        node.renderingOrder = 32
        node.castsShadow = false
        return node
    }

    /// Круг на земле: мягкая заливка и тонкая кромка.
    static func circle(_ c: UIColor, radius: Float, edge: CGFloat = 0.9, fill: CGFloat = 0.2, depth: Bool = true) -> SCNNode {
        let side: CGFloat = 320
        let img = draw(CGSize(width: side, height: side)) { r, ctx in
            let mid = CGPoint(x: side / 2, y: side / 2), space = CGColorSpaceCreateDeviceRGB()
            if let g = CGGradient(colorsSpace: space, colors: [c.withAlphaComponent(fill).cgColor, c.withAlphaComponent(fill * 0.3).cgColor, c.withAlphaComponent(fill * 0.12).cgColor] as CFArray, locations: [0, 0.6, 1]) {
                ctx.addEllipse(in: r.insetBy(dx: 3, dy: 3)); ctx.clip()
                ctx.drawRadialGradient(g, startCenter: mid, startRadius: 0, endCenter: mid, endRadius: side / 2, options: [])
                ctx.resetClip()
            }
            c.withAlphaComponent(edge).setStroke()
            let p = UIBezierPath(ovalIn: r.insetBy(dx: 4, dy: 4))
            p.lineWidth = max(1, 4 * min(1, 46 / CGFloat(radius)))   // широкий круг — с такой же тонкой кромкой
            p.stroke()
        }
        let p = SCNPlane(width: CGFloat(radius) * 2, height: CGFloat(radius) * 2), m = plain(img, depth: false)
        m.readsFromDepthBuffer = depth
        p.materials = [m]
        let n = SCNNode(geometry: p)
        n.eulerAngles.x = -.pi / 2
        n.renderingOrder = 10
        n.castsShadow = false
        return n
    }
}

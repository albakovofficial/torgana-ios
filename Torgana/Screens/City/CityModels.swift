import SceneKit

/// Объёмные модели разделов одним цветом — те же предметы, что на картинках разделов (city-models.bin делает ci/city-models/export.mjs).
@MainActor
enum CityModels {
    /// Точки, нормали, оттенок и треугольники; размер модели — около единицы.
    private struct Raw { let height: Float, points: Int, faces: Int, at: Int }
    private static let bytes: Data = {
        guard let url = Bundle.main.url(forResource: "city-models", withExtension: "bin"), let z = try? Data(contentsOf: url),
              let d = try? (z as NSData).decompressed(using: .zlib) else { return Data() }
        return d as Data
    }()
    private static let index: [String: Raw] = {
        var out: [String: Raw] = [:]
        let d = bytes
        guard d.count > 6 else { return out }
        let count = Int(d[4]) | Int(d[5]) << 8
        var i = 6
        for _ in 0..<count {
            let n = Int(d[i]), name = String(decoding: d[(i + 1)..<(i + 1 + n)], as: UTF8.self)
            i += 1 + n
            let (h, p, f) = d.withUnsafeBytes { b in
                (b.loadUnaligned(fromByteOffset: i, as: Float.self), Int(b.loadUnaligned(fromByteOffset: i + 4, as: UInt32.self)), Int(b.loadUnaligned(fromByteOffset: i + 8, as: UInt32.self)))
            }
            i += 12
            out[name] = Raw(height: h, points: p, faces: f, at: i)
            i += p * 10 + f * 2
        }
        return out
    }()
    private static var made: [String: SCNGeometry] = [:]

    /// Модель подраздела; незнакомый подраздел — общая.
    static func geometry(_ id: String) -> (SCNGeometry, height: Float)? {
        let key = index[id] == nil ? "all" : id
        guard let r = index[key] else { return nil }
        if let g = made[key] { return (g, r.height) }
        var pos: [SIMD3<Float>] = [], nor: [SIMD3<Float>] = [], col: [SIMD4<Float>] = []
        pos.reserveCapacity(r.points); nor.reserveCapacity(r.points); col.reserveCapacity(r.points)
        let idx: Data = bytes.withUnsafeBytes { b in
            let n = r.at + r.points * 6, s = n + r.points * 3
            for k in 0..<r.points {
                let p = { (c: Int) in Float(b.loadUnaligned(fromByteOffset: r.at + k * 6 + c * 2, as: Int16.self)) / 20_000 }
                let v = { (c: Int) in Float(b.loadUnaligned(fromByteOffset: n + k * 3 + c, as: Int8.self)) / 120 }
                pos.append(SIMD3(p(0), p(1), p(2))); nor.append(SIMD3(v(0), v(1), v(2)))
                let q = Float(b[s + k]) / 255 * 1.2
                col.append(SIMD4(q, q, q, 1))
            }
            return Data(b[(s + r.points)..<(s + r.points + r.faces * 2)])
        }
        let g = SCNGeometry(sources: [CityInk.source(pos, .vertex, 3), CityInk.source(nor, .normal, 3), CityInk.source(col, .color, 4)],
                            elements: [SCNGeometryElement(data: idx, primitiveType: .triangles, primitiveCount: r.faces / 3, bytesPerIndex: 2)])
        g.materials = [CityInk.thing]
        made[key] = g
        return (g, r.height)
    }
}

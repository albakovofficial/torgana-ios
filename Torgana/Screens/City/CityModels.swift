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

    /// Та же модель файлом glTF (GLB) — в таком виде её принимает карта Яндекса. Размер — метры, цвет — как у нас.
    static func glb(_ id: String, size: Float) -> Data? {
        guard let r = index[id] ?? index["all"] else { return nil }
        var pos = Data(), nor = Data(), col = Data(), lo = SIMD3<Float>(repeating: .infinity), hi = -lo
        let idx: Data = bytes.withUnsafeBytes { b in
            let n = r.at + r.points * 6, s = n + r.points * 3
            for k in 0..<r.points {
                let p = { (c: Int) in Float(b.loadUnaligned(fromByteOffset: r.at + k * 6 + c * 2, as: Int16.self)) / 20_000 * size }
                let v = { (c: Int) in Float(b.loadUnaligned(fromByteOffset: n + k * 3 + c, as: Int8.self)) / 120 }
                let q = SIMD3(p(0), p(1), p(2)), m = SIMD3(v(0), v(1), v(2)), l = max(0.001, (m * m).sum().squareRoot())
                lo = pointwiseMin(lo, q); hi = pointwiseMax(hi, q)
                for x in [q.x, q.y, q.z] { withUnsafeBytes(of: x) { pos.append(contentsOf: $0) } }
                for x in [m.x / l, m.y / l, m.z / l] { withUnsafeBytes(of: x) { nor.append(contentsOf: $0) } }
                let g = UInt8(min(255, Float(b[s + k]) * 1.2))
                col.append(contentsOf: [g, g, g, 255])
            }
            return Data(b[(s + r.points)..<(s + r.points + r.faces * 2)])
        }
        let bin = pos + nor + col + idx + Data(count: (4 - idx.count % 4) % 4)
        let vec = { (v: SIMD3<Float>) in [v.x, v.y, v.z].map(Double.init) }
        let view = { (at: Int, n: Int, target: Int) -> [String: Any] in ["buffer": 0, "byteOffset": at, "byteLength": n, "target": target] }
        let json: [String: Any] = [
            "asset": ["version": "2.0"], "scene": 0, "scenes": [["nodes": [0]]], "nodes": [["mesh": 0]],
            "meshes": [["primitives": [["attributes": ["POSITION": 0, "NORMAL": 1, "COLOR_0": 2], "indices": 3, "material": 0]]]],
            "materials": [["pbrMetallicRoughness": ["baseColorFactor": [0.462, 0.839, 0.048, 1], "metallicFactor": 0, "roughnessFactor": 1]]],
            "buffers": [["byteLength": bin.count]],
            "bufferViews": [view(0, pos.count, 34_962), view(pos.count, nor.count, 34_962), view(pos.count + nor.count, col.count, 34_962), view(pos.count + nor.count + col.count, idx.count, 34_963)],
            "accessors": [
                ["bufferView": 0, "componentType": 5126, "count": r.points, "type": "VEC3", "min": vec(lo), "max": vec(hi)],
                ["bufferView": 1, "componentType": 5126, "count": r.points, "type": "VEC3"],
                ["bufferView": 2, "componentType": 5121, "normalized": true, "count": r.points, "type": "VEC4"],
                ["bufferView": 3, "componentType": 5123, "count": r.faces, "type": "SCALAR"],
            ],
        ]
        guard var head = try? JSONSerialization.data(withJSONObject: json) else { return nil }
        head.append(Data(repeating: 0x20, count: (4 - head.count % 4) % 4))
        var out = Data()
        let word = { (x: Int) in withUnsafeBytes(of: UInt32(x).littleEndian) { out.append(contentsOf: $0) } }
        for x in [0x4654_6C67, 2, 12 + 8 + head.count + 8 + bin.count, head.count, 0x4E4F_534A] { word(x) }
        out.append(head)
        for x in [bin.count, 0x004E_4942] { word(x) }
        out.append(bin)
        return out
    }
}

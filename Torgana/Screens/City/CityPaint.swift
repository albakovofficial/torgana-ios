import UIKit

/// Краски карты — своя пара на каждую тему. Порядок яркости один и тот же: земля → дома → дороги; главные дороги — чуть тёплые.
struct CityPaint: Sendable {
    let dark: Bool
    let ground, roof, wall, grand, main, tree, label, soft, halo: UInt32
    /// Плоские цвета одной картинкой 16 × 1: так весь низ квадрата рисуется за один приём.
    let tints: [CityTint: UInt32]
    /// Плашки, точка человека, модель и круг товара.
    let plate, onPlate, plateEdge, thing, ring: UInt32
    /// Солнце и общий свет; вместе на ровной земле дают ровно свой цвет.
    let sun, sky, shade: CGFloat

    static let night = CityPaint(dark: true, ground: 0x1F2229, roof: 0x363B47, wall: 0x14161B, grand: 0x6A6356, main: 0x535967, tree: 0x2F6A45, label: 0xD3D6DF, soft: 0xA3A8B6, halo: 0x14161A,
        tints: [.park: 0x1D3828, .grass: 0x213028, .plaza: 0x2C3039, .pitch: 0x25473B, .parking: 0x272B33, .water: 0x1E4260, .rail: 0x4A4F5C, .yard: 0x2D323B, .edge: 0x121317, .small: 0x434957, .zebra: 0xA2A6B2],
        plate: 0x17181C, onPlate: 0xFFFFFF, plateEdge: 0x34363D, thing: 0xB5EC3E, ring: 0xB5EC3E, sun: 620, sky: 455, shade: 0.7)
    static let day = CityPaint(dark: false, ground: 0xE9ECF1, roof: 0xD3D8E1, wall: 0xA3ABBA, grand: 0xFFE3A3, main: 0xFFFFFF, tree: 0x8CC486, label: 0x333843, soft: 0x5E6573, halo: 0xFFFFFF,
        tints: [.park: 0xC3E3BB, .grass: 0xD5E8CD, .plaza: 0xF6F7F9, .pitch: 0xB3D9B4, .parking: 0xDDE1E8, .water: 0xA5CDEF, .rail: 0xA9B0BD, .yard: 0xF7F8FA, .edge: 0xC3C9D4, .small: 0xFFFFFF, .zebra: 0xB4BAC7],
        plate: 0xFFFFFF, onPlate: 0x15171C, plateEdge: 0xC6CBD6, thing: 0x86C714, ring: 0x6BA30C, sun: 500, sky: 560, shade: 0.28)
}

/// Плоский цвет карты — номер точки на картинке красок.
enum CityTint: Int, CaseIterable, Sendable {
    case park, grass, plaza, pitch, parking, water, rail, yard, edge, small, zebra
    var uv: SIMD2<Float> { SIMD2((Float(rawValue) + 0.5) / 16, 0.5) }
}

extension CityMesh {
    /// Всё, что добавит draw, — одним плоским цветом.
    mutating func tint(_ t: CityTint, _ draw: (inout CityMesh) -> Void) {
        let from = uv.count
        draw(&self)
        for i in from..<uv.count { uv[i] = t.uv }
    }
}

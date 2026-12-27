import CoreGraphics
import Foundation

// Перо для живых рисунков (рамки, обложки, эффекты сделки): короткие команды поверх CGContext.
// Рамка рисуется в единицах «радиус аватарки = 100», обложка — 390×270, эффект — ширина 390. Цвет — 0xRRGGBB.

let TAU = Double.pi * 2

struct GradStop { let at: Double; let hex: UInt32; let a: Double
    init(_ at: Double, _ hex: UInt32, _ a: Double = 1) { self.at = at; self.hex = hex; self.a = a }
}

enum Paint: ExpressibleByIntegerLiteral {
    case flat(UInt32, Double)
    case linear(Double, Double, Double, Double, [GradStop])
    case radial(Double, Double, Double, Double, Double, Double, [GradStop])
    case cone(Double, [GradStop])
    init(integerLiteral v: UInt32) { self = .flat(v, 1) }
    /// Цвет с прозрачностью.
    static func a(_ hex: UInt32, _ alpha: Double) -> Paint { .flat(hex, alpha) }
}

/// Псевдослучайное число 0…1 по номеру — у каждой снежинки свой, но постоянный путь.
func rnd(_ i: Double) -> Double { let x = sin(i * 127.1 + 311.7) * 43758.5453; return x - floor(x) }
func rnd(_ i: Int) -> Double { rnd(Double(i)) }
/// Точка на круге: радиус и угол.
func polar(_ r: Double, _ a: Double) -> (Double, Double) { (r * cos(a), r * sin(a)) }

final class Pen {
    private let g: CGContext
    init(_ g: CGContext) { self.g = g }
    /// Слой молчит: рамка рисуется двумя слоями — позади аватарки и впереди неё.
    var muted = false

    var alpha: Double = 1 { didSet { g.setAlpha(alpha) } }
    func save() { g.saveGState() }
    func restore() { g.restoreGState(); g.setAlpha(alpha) }
    func translate(_ x: Double, _ y: Double) { g.translateBy(x: x, y: y) }
    func rotate(_ a: Double) { g.rotate(by: a) }
    func scale(_ x: Double, _ y: Double) { g.scaleBy(x: x, y: y) }
    /// Рисовать в сдвинутых, повёрнутых и увеличенных координатах.
    func at(_ x: Double, _ y: Double, _ r: Double, _ s: Double = 1, _ body: () -> Void) {
        g.saveGState(); g.translateBy(x: x, y: y); g.rotate(by: r); g.scaleBy(x: s, y: s); body(); g.restoreGState(); g.setAlpha(alpha)
    }

    // Контур
    func begin() { g.beginPath() }
    func move(_ x: Double, _ y: Double) { g.move(to: CGPoint(x: x, y: y)) }
    func line(_ x: Double, _ y: Double) { g.addLine(to: CGPoint(x: x, y: y)) }
    func quad(_ a: Double, _ b: Double, _ x: Double, _ y: Double) { g.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: a, y: b)) }
    func curve(_ a: Double, _ b: Double, _ c: Double, _ d: Double, _ x: Double, _ y: Double) { g.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: a, y: b), control2: CGPoint(x: c, y: d)) }
    func arc(_ x: Double, _ y: Double, _ r: Double, _ from: Double, _ to: Double, back: Bool = false) { g.addArc(center: CGPoint(x: x, y: y), radius: r, startAngle: from, endAngle: to, clockwise: back) }
    func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ rot: Double = 0, _ from: Double = 0, _ to: Double = TAU) {
        let p = CGMutablePath()
        p.addArc(center: .zero, radius: 1, startAngle: from, endAngle: to, clockwise: false, transform: CGAffineTransform(translationX: x, y: y).rotated(by: rot).scaledBy(x: rx, y: ry))
        g.addPath(p)
    }
    func round(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double) { g.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)) }
    func close() { g.closePath() }
    func clip() { g.clip() }

    // Заливка и линия. keep — контур ещё понадобится.
    func fill(_ p: Paint, keep: Bool = false) {
        if muted { if !keep { g.beginPath() }; return }
        let path = keep ? g.path : nil
        if case .flat(let h, let a) = p { color(h, a, stroke: false); g.fillPath() } else { g.saveGState(); g.clip(); gradient(p); g.restoreGState(); g.setAlpha(alpha) }
        if let path { g.addPath(path) }
    }
    func stroke(_ p: Paint, _ w: Double, round: Bool = false, keep: Bool = false) {
        if muted { if !keep { g.beginPath() }; return }
        let path = keep ? g.path : nil
        g.setLineWidth(w); g.setLineCap(round ? .round : .butt); g.setLineJoin(round ? .round : .miter)
        if case .flat(let h, let a) = p { color(h, a, stroke: true); g.strokePath() } else { g.saveGState(); g.replacePathWithStrokedPath(); g.clip(); gradient(p); g.restoreGState(); g.setAlpha(alpha) }
        if let path { g.addPath(path) }
    }
    func dash(_ on: Double, _ off: Double) { g.setLineDash(phase: 0, lengths: [on, off]) }
    func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ p: Paint) { g.beginPath(); g.addRect(CGRect(x: x, y: y, width: w, height: h)); fill(p) }

    /// Много полупрозрачных линий одним переходом цвета: линии рисуются белым в слой, цвет ложится на них один раз.
    func tinted(_ p: Paint, _ body: () -> Void) {
        guard !muted else { return }
        g.saveGState(); g.beginTransparencyLayer(auxiliaryInfo: nil); body()
        g.setBlendMode(.sourceIn); g.setAlpha(1); gradient(p)
        g.endTransparencyLayer(); g.restoreGState(); g.setAlpha(alpha)
    }

    private func color(_ h: UInt32, _ a: Double, stroke: Bool) {
        let r = Double(h >> 16 & 255) / 255, gr = Double(h >> 8 & 255) / 255, b = Double(h & 255) / 255
        if stroke { g.setStrokeColor(red: r, green: gr, blue: b, alpha: a) } else { g.setFillColor(red: r, green: gr, blue: b, alpha: a) }
    }
    private func gradient(_ p: Paint) {
        let all: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        switch p {
        case .flat: break
        case .linear(let x0, let y0, let x1, let y1, let s):
            if let q = Self.make(s) { g.drawLinearGradient(q, start: CGPoint(x: x0, y: y0), end: CGPoint(x: x1, y: y1), options: all) }
        case .radial(let x0, let y0, let r0, let x1, let y1, let r1, let s):
            if let q = Self.make(s) { g.drawRadialGradient(q, startCenter: CGPoint(x: x0, y: y0), startRadius: r0, endCenter: CGPoint(x: x1, y: y1), endRadius: r1, options: all) }
        case .cone(let a, let s):
            if let img = Self.conic(s) { g.rotate(by: a); g.draw(img, in: CGRect(x: -180, y: -180, width: 360, height: 360)) }
        }
    }
    /// Круговой переход цвета: картинка рисуется один раз на набор цветов, дальше только поворачивается.
    private nonisolated(unsafe) static let cones = NSCache<NSNumber, CGImage>()
    private static func conic(_ s: [GradStop]) -> CGImage? {
        var key = 17
        for x in s { key = key &* 31 &+ Int(x.hex) &+ Int(x.at * 1000) }
        if let c = cones.object(forKey: key as NSNumber) { return c }
        let n = 360
        var px = [UInt8](repeating: 255, count: n * n * 4)
        for r in 0..<n {
            let y = Double(n) / 2 - Double(r) - 0.5   // верхняя строка картинки — внизу экранных координат
            for c in 0..<n {
                let a = atan2(y, Double(c) + 0.5 - Double(n) / 2) / TAU, t = a < 0 ? a + 1 : a
                let i = max(1, s.firstIndex { $0.at >= t } ?? s.count - 1), p = s[i - 1], q = s[i], k = min(1, max(0, (t - p.at) / max(0.0001, q.at - p.at))), o = (r * n + c) * 4
                for (j, shift) in [UInt32(16), 8, 0].enumerated() { let u = Double(p.hex >> shift & 255), v = Double(q.hex >> shift & 255); px[o + j] = UInt8(u + (v - u) * k) }
            }
        }
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let img = CGDataProvider(data: Data(px) as CFData).flatMap { CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4, space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: $0, decode: nil, shouldInterpolate: true, intent: .defaultIntent) }
        if let img { cones.setObject(img, forKey: key as NSNumber) }
        return img
    }
    private static func make(_ s: [GradStop]) -> CGGradient? {
        var c: [CGFloat] = [], at: [CGFloat] = []
        for x in s { c += [CGFloat(x.hex >> 16 & 255) / 255, CGFloat(x.hex >> 8 & 255) / 255, CGFloat(x.hex & 255) / 255, x.a]; at.append(x.at) }
        return CGGradient(colorSpace: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(), colorComponents: c, locations: at, count: at.count)
    }
}

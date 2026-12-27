import Foundation

// Готовые фигуры для живых рисунков.
extension Pen {
    func dot(_ x: Double, _ y: Double, _ r: Double, _ p: Paint) { guard r > 0 else { return }; begin(); arc(x, y, r, 0, TAU); fill(p) }
    func ring(_ r: Double, _ w: Double, _ p: Paint) { begin(); arc(0, 0, r, 0, TAU); stroke(p, w) }
    func poly(_ pts: [(Double, Double)], _ p: Paint) {
        begin(); for (i, q) in pts.enumerated() { if i == 0 { move(q.0, q.1) } else { line(q.0, q.1) } }; close(); fill(p)
    }
    /// Замкнутая кривая вокруг центра: радиус задан по углу.
    func loop(_ n: Int = 120, _ r: (Double) -> Double) {
        begin(); for i in 0...n { let a = Double(i) / Double(n) * TAU, q = polar(r(a), a); if i == 0 { move(q.0, q.1) } else { line(q.0, q.1) } }; close()
    }
    func glint(_ x: Double, _ y: Double, _ r: Double, _ p: Paint = 0xFFFFFF) {
        guard r >= 0.4 else { return }
        begin(); for i in 0..<8 { let q = polar(i % 2 == 1 ? r * 0.2 : r, Double(i) * TAU / 8); if i == 0 { move(x + q.0, y + q.1) } else { line(x + q.0, y + q.1) } }; close(); fill(p)
    }
    func star(_ x: Double, _ y: Double, _ r: Double, _ p: Paint, _ rot: Double = 0) {
        begin(); for i in 0..<10 { let q = polar(i % 2 == 1 ? r * 0.47 : r, Double(i) * TAU / 10 - .pi / 2 + rot); if i == 0 { move(x + q.0, y + q.1) } else { line(x + q.0, y + q.1) } }; close(); fill(p)
    }
    func leaf(_ l: Double, _ w: Double, _ p: Paint, _ vein: Paint? = nil) {
        begin(); move(0, 0); quad(l * 0.45, -w, l, 0); quad(l * 0.45, w, 0, 0); fill(p)
        if let vein { begin(); move(l * 0.1, 0); line(l * 0.82, 0); stroke(vein, 1.2) }
    }
    func heart(_ s: Double, _ p: Paint) {
        begin(); move(0, s * 0.9); curve(-s * 1.5, -s * 0.1, -s * 0.75, -s * 1.15, 0, -s * 0.4); curve(s * 0.75, -s * 1.15, s * 1.5, -s * 0.1, 0, s * 0.9); fill(p)
    }
}

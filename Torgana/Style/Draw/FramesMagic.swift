import Foundation

// Супер-рамки, часть 1: гирлянда, дракон, пламя, сияние, золото. av() рисует аватарку: что до неё — позади, что после — впереди.
enum FrameArt {
    static func garland(_ c: Pen, _ t: Double, _ av: () -> Void) {
        let rows: [(Int, Double, Double, Paint)] = [(46, 104, 30, 0x1E6B48), (40, 108, 24, 0x2F8F5F), (34, 103, 21, 0x58B57C)]
        for (n, r, l, f) in rows {
            for i in 0..<n {
                let a = (Double(i) + rnd(i + n) * 0.5) / Double(n) * TAU, d: Double = i % 2 == 1 ? 1 : -1, p = polar(r, a), turn = 0.75 + rnd(i) * 0.3
                c.at(p.0, p.1, a + d * turn) { c.leaf(l + rnd(i * 3) * 9, 4.2, f) }
            }
        }
        av(); c.ring(102, 7, 0x1E6B48)
        let w = { (a: Double) -> Double in 113 + sin(a * 7 + 0.4) * 7 }
        c.loop(120, w); c.stroke(0x0F3D29, 2)
        let bulbs: [(Paint, Paint)] = [(0xFF5A4E, 0xFFB4A8), (0xFFC22E, 0xFFEDB0), (0x4F8DFF, 0xC3DAFF), (0xFF7FC2, 0xFFD3EA)]
        for i in 0..<14 {
            let a = Double(i) / 14 * TAU + 0.13
            if abs(a - .pi / 2) < 0.3 { continue }
            let on = (i + Int(t * 2.4)) % 3 == 0, f = bulbs[i % 4], p = polar(w(a), a), sway = sin(t * 1.6 + Double(i)) * 0.12
            c.at(p.0, p.1, a - .pi / 2 + sway) {
                c.rect(-3.5, -3, 7, 6, 0x0F3D29)
                c.begin(); c.move(0, 22); c.curve(-10, 14, -8, 3, 0, 2); c.curve(8, 3, 10, 14, 0, 22); c.fill(on ? f.1 : f.0, keep: on)
                if on { c.stroke(f.0, 2) }
                c.dot(-2.5, 9, 1.7, .a(0xFFFFFF, 0.85))
            }
        }
        c.at(0, 116, sin(t * 1.3) * 0.03) {
            for d in [-1.0, 1.0] {
                c.save(); c.scale(d, 1)
                c.poly([(2, 4), (24, 34), (13, 33), (7, 40)], 0xB7291F)
                c.begin(); c.move(0, 0); c.curve(14, -24, 44, -20, 42, 0); c.curve(44, 18, 14, 18, 0, 0); c.fill(0xE5392E)
                c.begin(); c.move(6, 0); c.curve(16, -10, 32, -10, 32, 0); c.curve(32, 8, 16, 8, 6, 0); c.fill(0xA9221A)
                c.restore()
            }
            c.dot(0, 0, 10, 0xFF6457)
            c.at(0, 18, sin(t * 4) * 0.18) { c.dot(0, 5, 9.5, 0xE9A91F); c.dot(-3, 2, 3, 0xFFF0B0); c.rect(-5, 7, 10, 1.8, 0x8A5E08); c.dot(0, 10.5, 2, 0x8A5E08) }
        }
    }

    // Нефритовый дракон летит вокруг аватарки: тело — волна, гребень и усы отстают, иногда выдыхает пламя.
    private struct Joint { var x = 0.0, y = 0.0, w = 0.0, d = 0.0, nx = 0.0, ny = 0.0 }
    static func dragon(_ c: Pen, _ t: Double, _ av: () -> Void) {
        av(); c.ring(101, 3, 0xC79A34)
        let N = 84
        var j: [Joint] = (0...N).map { i in
            let s = Double(i) / Double(N), a = t * 0.85 - s * 5.05, r = 125 + 8.5 * sin(s * 15 - t * 3.4), p = polar(r, a)
            let thin = pow(max(0, (s - 0.1) / 0.9), 1.7) * 0.93
            return Joint(x: p.0, y: p.1, w: 12.5 * (s < 0.1 ? 0.72 + s * 2.8 : 1 - thin))
        }
        let raw = j
        for i in 0...N {
            let q = raw[min(N, i + 1)], o = raw[max(0, i - 1)], d = atan2(o.y - q.y, o.x - q.x)
            j[i].d = d; j[i].nx = cos(d - .pi / 2); j[i].ny = sin(d - .pi / 2)
            if j[i].nx * j[i].x + j[i].ny * j[i].y < 0 { j[i].nx *= -1; j[i].ny *= -1 }
        }
        func side(_ k: Double) -> [(Double, Double)] { j.map { ($0.x + $0.nx * $0.w * k, $0.y + $0.ny * $0.w * k) } }
        func band(_ a: Double, _ b: Double, _ f: Paint) { c.poly(side(a) + side(b).reversed(), f) }
        let gold: [Paint] = [0xDE9C22, 0xF0B93A]
        for i in stride(from: N - 3, to: 7, by: -3) {
            let p = j[i], q = j[i + 3], h = p.w * (1.15 + 0.18 * sin(t * 5 - Double(i) * 0.5))
            let bx = q.x + q.nx * q.w * 0.8, by = q.y + q.ny * q.w * 0.8
            c.poly([(p.x + p.nx * p.w * 0.8, p.y + p.ny * p.w * 0.8), (bx + q.nx * h, by + q.ny * h), (bx, by)], gold[i % 2])
        }
        for i in [20, 46] {
            let p = j[i], sw = sin(t * 3.4 + Double(i)) * 0.25
            c.at(p.x + p.nx * p.w * 0.7, p.y + p.ny * p.w * 0.7, p.d - 1.9 + sw) {
                c.begin(); c.move(0, 0); c.quad(9, 3.5, 15, 0); c.stroke(0x13806A, 7, round: true)
                for k in [-0.6, 0, 0.6] { c.at(16, 0, k) { c.poly([(0, -2), (8, 0), (0, 2)], 0xF6D77C) } }
            }
        }
        c.at(j[N].x, j[N].y, j[N].d + .pi) {
            for (i, k) in [-0.5, -0.18, 0.18, 0.5].enumerated() { c.at(0, 0, k + sin(t * 4 + Double(i)) * 0.12) { c.leaf(21 - abs(k) * 12, 3.6, gold[i % 2]) } }
        }
        band(-1, 1, 0x0E6B58); band(-0.62, 0.86, 0x17907A); band(0.1, 0.7, 0x2FB295); band(-1, -0.38, 0xF2D88C)
        for i in stride(from: 6, to: N - 8, by: 3) {
            let p = j[i], q = j[i + 2]
            c.begin(); c.move(p.x - p.nx * p.w * 0.34, p.y - p.ny * p.w * 0.34)
            c.quad(q.x + q.nx * q.w * 0.25, q.y + q.ny * q.w * 0.25, p.x + p.nx * p.w * 0.84, p.y + p.ny * p.w * 0.84); c.stroke(.a(0x08483C, 0.55), 1.5)
        }
        for i in stride(from: 5, to: N - 6, by: 2) {
            let p = j[i]; c.begin(); c.move(p.x - p.nx * p.w * 0.42, p.y - p.ny * p.w * 0.42); c.line(p.x - p.nx * p.w * 0.96, p.y - p.ny * p.w * 0.96); c.stroke(.a(0xB0801E, 0.7), 1.5)
        }
        dragonHead(c, t, j[1], gold)
    }
    private static func dragonHead(_ c: Pen, _ t: Double, _ h: Joint, _ gold: [Paint]) {
        let flip: Double = cos(h.d) * h.ny - sin(h.d) * h.nx > 0 ? -1 : 1, puff = fmod(t, 6) / 1.3
        c.save(); c.translate(h.x, h.y); c.rotate(h.d); c.scale(1.18, 1.18 * flip)
        if puff < 1 {
            let f: [Paint] = [0xFFE08A, 0xFFB23E, 0xF2652A]
            for i in 0..<12 { let k = puff * 1.5 - Double(i) * 0.045; if k > 0, k < 1 { c.dot(34 + k * 34, 2 + (rnd(i) - 0.5) * 20 * k, 6.5 * sin(k * .pi), f[i % 3]) } }
        }
        let mane: [(Double, Double)] = [(-2.6, 25), (-2.9, 28), (3.05, 27), (2.7, 23), (2.35, 18)]
        for (i, m) in mane.enumerated() { c.at(-5, 0, m.0 + sin(t * 4.2 + Double(i)) * 0.13) { c.leaf(m.1, 5.2, gold[i % 2]) } }
        c.begin(); c.move(-3, -9); c.quad(-10, -20, -23, -21); c.move(-12, -18); c.line(-15, -27); c.stroke(0xF6D77C, 3.6, round: true)
        c.begin(); c.move(-9, 6); c.quad(6, 14, 24, 10); c.quad(28, 8, 24, 5); c.line(4, 3); c.close(); c.fill(0x0E6B58)
        c.poly([(12, 4), (30, 3), (24, 7)], 0xB3362B)
        c.begin(); c.move(-12, 7); c.quad(-15, -11, 2, -12); c.quad(10, -13, 15, -7); c.line(26, -8); c.quad(35, -8, 34, -1); c.quad(33, 4, 25, 4); c.line(6, 4); c.quad(-2, 9, -12, 7); c.fill(0x17907A)
        c.begin(); c.move(-6, -6); c.quad(4, -13, 15, -7); c.line(26, -8); c.quad(16, -3, 4, -4); c.close(); c.fill(0x2FB295)
        for x in [18.0, 23, 28] { c.poly([(x, 3.4), (x + 3, 3.4), (x + 1.5, 8)], 0xFFFFFF) }
        c.dot(30, -4, 1.5, 0x0A4F42); c.dot(6, -5, 4.1, 0xFFE9A8); c.begin(); c.oval(7, -5, 1.4, 3.4, 0.1); c.fill(0x14211D)
        c.begin(); c.move(-1, -10); c.quad(6, -13, 13, -7); c.stroke(0xF0B93A, 2.8, round: true)
        for k in [-1.0, 1.0] { c.begin(); c.move(30, k > 0 ? 1 : -6); c.curve(38, k * 10, 24, k * 17 + sin(t * 4) * 3, 6 + sin(t * 3 + k) * 4, k * 21); c.stroke(0xF6D77C, 1.9, round: true) }
        c.restore()
    }

    // Живое пламя: пять языкастых слоёв, у каждого своя скорость; наверху отрываются огоньки.
    static func fire(_ c: Pen, _ t: Double, _ av: () -> Void) {
        func drop(_ x: Double, _ y: Double, _ h: Double, _ w: Double, _ f: Paint, _ b: Double) {
            c.begin(); c.move(x + b, y - h); c.curve(x + b * 0.2 + w * 0.35, y - h * 0.45, x + w, y - h * 0.2, x + w * 0.8, y + w * 0.3)
            c.curve(x + w * 0.5, y + w, x - w * 0.5, y + w, x - w * 0.8, y + w * 0.3); c.curve(x - w, y - h * 0.2, x + b * 0.2 - w * 0.35, y - h * 0.45, x + b, y - h); c.fill(f)
        }
        for i in 0..<7 {
            let p = fmod(t * (0.42 + rnd(i) * 0.2) + rnd(i + 30), 1), a = -.pi / 2 + (rnd(i + 5) - 0.5) * 1.9, o = polar(118, a), q = (1 - p) * 9, b = sin(t * 5 + Double(i)) * 4
            let x = o.0 + sin(t * 2.4 + Double(i)) * 6, y = o.1 - p * 46
            drop(x, y, q * 2.6, q, 0xE8431C, b); drop(x, y + q * 0.2, q * 1.6, q * 0.6, 0xFFBE3D, b * 0.6)
        }
        let layers: [(Paint, Double, Double, Double, Double)] = [(0xB71F18, 7, 55, 0, 0.55), (0xE8431C, 8, 46, 1.3, -0.7), (0xFB7F22, 9, 35, 2.9, 0.85), (0xFFBE3D, 10, 23, 4.4, -1), (0xFFF0A8, 11, 11, 5.2, 1.2)]
        for (f, k, H, ph, v) in layers {
            c.begin()
            for i in 0...240 {
                let a = Double(i) / 240 * TAU, u = sin(a), wave = sin(3 * a + t * 2.3 * v + ph), wave2 = sin(5 * a - t * 3.7 + ph * 2), amp = 0.58 + 0.24 * wave + 0.2 * wave2
                let twist = 0.35 * sin(t * 2.1 + 2 * a), cusp = pow(1 - abs(sin(k * a + ph + t * v + twist)), 1.35)
                let h = H * (0.16 + 0.95 * cusp * amp) * (0.76 - u * 0.3), z = h / H, b = a + z * z * 0.24 * sin(t * 2.7 + 2 * a + ph)
                let q = polar(97 + h, b), y = q.1 - h * 0.42 * (1 - max(0, u))
                if i == 0 { c.move(q.0, y) } else { c.line(q.0, y) }
            }
            c.close(); c.fill(f)
        }
        for i in 0..<14 {
            let p = fmod(t * (0.3 + rnd(i) * 0.3) + rnd(i + 40), 1), a = .pi + rnd(i + 7) * .pi, q = polar(120, a)
            c.dot(q.0 + sin(t * 2 + Double(i)) * 10, q.1 - p * 52, 2.5 * (1 - p), i % 2 == 1 ? 0xFFC23F : 0xF2652A)
        }
        c.ring(101, 4, 0xFFE9A0); av()
    }

    // Северное сияние: две шёлковые ленты из тонких линий переливаются и перекручиваются.
    static func aurora(_ c: Pen, _ t: Double, _ av: () -> Void) {
        let G = [GradStop(0, 0x17C3A2), GradStop(0.2, 0x6FDB7E), GradStop(0.38, 0x3E8BF5), GradStop(0.58, 0x7D5BF0), GradStop(0.78, 0xE35AAE), GradStop(1, 0x17C3A2)]
        func ribbon(_ n: Int, _ base: Double, _ amp: Double, _ k: Double, _ sp: Double, _ g: Paint, _ tw: Double) {
            c.tinted(g) { for i in 0..<n {
                let u = Double(i) / Double(n - 1); c.alpha = 0.34 + 0.6 * sin(u * .pi)
                c.loop(110) { a in base + amp * sin(k * a + t * sp + u * tw) + 7 * sin((k + 2) * a - t * sp * 0.7 + u * 1.4) }
                c.stroke(0xFFFFFF, 2.1)
            }; c.alpha = 1 }
        }
        ribbon(16, 127, 17, 3, 0.9, .cone(t * 0.35, G), 2.3); ribbon(12, 119, 11, 4, -1.2, .cone(-t * 0.5 + 2, G), 1.9)
        c.ring(103, 5, .cone(t * 0.6, G)); av()
        let f: [Paint] = [0x3E8BF5, 0xE35AAE, 0x17B596]
        for i in 0..<9 { let a = Double(i) / 9 * TAU + rnd(i) + t * 0.06, q = polar(142 + rnd(i + 3) * 18, a); c.glint(q.0, q.1, 7 * max(0, sin(t * 1.8 + Double(i) * 1.9)), f[i % 3]) }
    }

    // Жидкое золото: металл течёт, по нему бежит блик, капли отрываются и возвращаются.
    static func gold(_ c: Pen, _ t: Double, _ av: () -> Void) {
        let G = [GradStop(0, 0x7E4F0A), GradStop(0.09, 0xE3AC35), GradStop(0.17, 0xFFF4C9), GradStop(0.24, 0xF3C750), GradStop(0.38, 0x94590D), GradStop(0.5, 0xE0A930), GradStop(0.6, 0xFFFBE6), GradStop(0.68, 0xEDBB40), GradStop(0.86, 0x85530B), GradStop(1, 0x7E4F0A)]
        func flow(_ b: Double, _ k: Double, _ s: Double) -> (Double) -> Double {
            { a in let x = 0.5 * sin(3 * a + t * 1.1 * s), y = 0.34 * sin(5 * a - t * 1.7 * s), z = 0.2 * sin(8 * a + t * 0.9 * s); return b + k * (x + y + z) }
        }
        let r1 = flow(127, 11, 1)
        for i in 0..<7 {
            let a = Double(i) / 7 * TAU + t * 0.22 + rnd(i), p = 0.5 + 0.5 * sin(t * 0.95 + Double(i) * 2.1), o = polar(r1(a) + p * 21 - 4, a), q = 4 + rnd(i + 5) * 5
            c.dot(o.0, o.1, q, .radial(o.0 - q * 0.4, o.1 - q * 0.4, 0, o.0, o.1, q, [GradStop(0, 0xFFFBE6), GradStop(0.4, 0xEDBB40), GradStop(1, 0x8A560C)]))
        }
        c.loop(120, r1); c.fill(0x7E4F0A); c.save(); c.scale(0.982, 0.982); c.loop(120, r1); c.fill(.cone(t * 0.9, G)); c.restore()
        c.loop(120, flow(114, 5, -1)); c.fill(.cone(-t * 0.7 + 1.6, G)); c.ring(104, 5, 0x8A560C); c.ring(104.5, 2, 0xFFE9A6)
        let shine: [(Double, Double, Double)] = [(0, 0.5, 5), (2.4, 0.24, 3.5), (4.1, 0.36, 4)]
        for (a, l, w) in shine { c.begin(); c.arc(0, 0, 122, a + t * 0.9, a + t * 0.9 + l); c.stroke(.a(0xFFFFFF, 0.78), w, round: true) }
        av()
        for i in 0..<6 { let q = polar(120 + rnd(i) * 14, Double(i) / 6 * TAU + 0.5); c.glint(q.0, q.1, 13 * pow(max(0, sin(t * 1.7 + Double(i) * 2.3)), 3)) }
    }
}

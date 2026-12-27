import Foundation

// Супер-рамки, часть 2: сакура, галактика, океан, моя планета.
extension FrameArt {
    // Ветки обнимают аватарку, цветы дышат, лепестки кружат и падают.
    static func sakura(_ c: Pen, _ t: Double, _ av: () -> Void) {
        func petal(_ l: Double, _ f: Paint, _ e: Paint? = nil) {
            c.begin(); c.move(0, 0); c.curve(l * 0.3, -l * 0.62, l * 0.92, -l * 0.5, l, -l * 0.13); c.line(l * 0.87, 0); c.line(l, l * 0.13); c.curve(l * 0.92, l * 0.5, l * 0.3, l * 0.62, 0, 0)
            c.fill(f, keep: e != nil); if let e { c.stroke(e, 1) }
        }
        func flower(_ x: Double, _ y: Double, _ s: Double, _ r: Double, _ k: Int) {
            let q = Double(k), odd = k % 2 == 1
            let g: Paint = .radial(0, 0, 1, 0, 0, 16, [GradStop(0, 0xE8648F), GradStop(0.42, odd ? 0xFBC3D5 : 0xFFDCE7), GradStop(1, odd ? 0xF598B7 : 0xFBB9CE)])
            c.at(x, y, r + sin(t * 1.1 + q) * 0.16, s / 15 * (1 + sin(t * 1.6 + q * 2) * 0.05)) {
                for i in 0..<5 { c.at(0, 0, Double(i) * TAU / 5) { petal(15.5, g, .a(0xD65480, 0.45)) } }
                for i in 0..<5 { let p = polar(5, Double(i) * TAU / 5 + 0.6); c.begin(); c.move(0, 0); c.line(p.0, p.1); c.stroke(0xC23A68, 0.9); c.dot(p.0, p.1, 1.5, 0xF2B632) }
            }
        }
        func falling(_ r: Range<Int>) {
            for i in r {
                let d = Double(i), p = fmod(t * (0.09 + rnd(i) * 0.06) + rnd(i + 20), 1), x = -140 + rnd(i + 4) * 250 + sin(t * 1.3 + d) * 16 + p * 30, y = -160 + p * 320
                guard hypot(x, y) < 166 else { continue }
                c.alpha = min(1, p * 8, (1 - p) * 8)
                c.at(x, y, t * (1 + rnd(i)) + d, 0.62) { c.scale(1, 0.55 + 0.45 * sin(t * 2 + d)); petal(15, i % 2 == 1 ? 0xFBC3D5 : 0xF598B7) }
                c.alpha = 1
            }
        }
        falling(0..<7); av(); c.ring(102, 4, 0xF6A9C3)
        let branches: [(Double, Double)] = [(2.5, 5.2), (1.9, -0.75)]
        for (a0, a1) in branches {
            func f(_ k: Double) -> (Double, Double) { polar(110 + 5 * sin(k * 9 + a0), a0 + (a1 - a0) * k) }
            for i in 0..<26 { let u = Double(i) / 26, p = f(u), q = f(Double(i + 1) / 26); c.begin(); c.move(p.0, p.1); c.line(q.0, q.1); c.stroke(0x7A4A3A, 9 * (1 - u * 0.8), round: true) }
        }
        let twigs: [(Double, Double)] = [(3.5, -0.5), (4.35, 0.5), (0.9, 0.5), (0.05, -0.4)]
        for (a, k) in twigs { let p = polar(112, a), q = polar(137, a + k * 0.4); c.begin(); c.move(p.0, p.1); c.line(q.0, q.1); c.stroke(0x7A4A3A, 3, round: true) }
        let bloom: [(Double, Double, Double)] = [(2.2, 120, 23), (2.75, 117, 17), (3.2, 126, 14), (3.6, 135, 18), (4.05, 114, 15), (4.5, 134, 20), (5.05, 118, 13), (1.5, 118, 16), (1.05, 135, 19), (0.55, 116, 14), (0.12, 135, 16), (-0.45, 117, 18), (-0.85, 119, 11)]
        for (k, b) in bloom.enumerated() { let p = polar(b.1, b.0); flower(p.0, p.1, b.2, b.0, k) }
        falling(7..<13)
    }

    // Планеты облетают аватарку — проходят и позади, и перед ней.
    static func galaxy(_ c: Pen, _ t: Double, _ av: () -> Void) {
        let O: [(Double, Double, Double, Double, Double)] = [(-0.36, 150, 92, 0.62, 0.4), (0.5, 146, 104, -0.48, 2.1), (1.75, 138, 112, 0.8, 4)]
        let tint: [Paint] = [0x8D7BE8, 0x4FB7B0, 0xE98A5B]
        func ball(_ a: UInt32, _ b: UInt32, _ r: Double) -> Paint { .radial(-r * 0.4, -r * 0.4, r * 0.1, 0, 0, r, [GradStop(0, a), GradStop(1, b)]) }
        func half(_ k: Int, _ back: Bool) {
            let (r, a, b, sp, ph) = O[k]
            c.at(0, 0, r) { c.alpha = back ? 0.45 : 0.9; c.begin(); c.oval(0, 0, a, b, 0, back ? .pi : 0, back ? TAU : .pi); c.stroke(tint[k], 2.2); c.alpha = 1 }
            let q = t * sp + ph, z = sin(q)
            guard (z < 0) == back else { return }
            let x0 = a * cos(q), y0 = b * z, x = x0 * cos(r) - y0 * sin(r), y = x0 * sin(r) + y0 * cos(r)
            c.at(x, y, 0, 1.12 + z * 0.24) {
                if k == 0 {
                    c.rotate(-0.35); c.begin(); c.oval(0, 0, 27, 8, 0, .pi, TAU); c.stroke(0xD9A94A, 4.5); c.dot(0, 0, 16, ball(0xFFCF93, 0xD8632F, 16))
                    c.save(); c.begin(); c.arc(0, 0, 16, 0, TAU); c.clip(); for v in [-6.0, 3] { c.begin(); c.move(-18, v); c.quad(0, v + 5, 18, v); c.stroke(.a(0x963816, 0.45), 3) }; c.restore()
                    c.begin(); c.oval(0, 0, 27, 8, 0, 0, .pi); c.stroke(0xF6D07A, 4.5)
                } else if k == 1 { c.dot(0, 0, 12, ball(0xA9F0E4, 0x1D8C86, 12)); let m = polar(19, t * 2.4); c.dot(m.0, m.1 * 0.5, 3.6, 0xC9CEDC) }
                else { c.dot(0, 0, 9, ball(0xD9CEFF, 0x6748D8, 9)); c.dot(2, 2.5, 2.2, .a(0x3A228C, 0.45)); c.dot(-3, 1, 1.4, .a(0x3A228C, 0.45)) }
            }
        }
        let dust: [Paint] = [0x8D7BE8, 0xE9A23B, 0x4FB7B0, 0x5D6BB8]
        for i in 0..<54 {
            let a = rnd(i) * TAU + t * (0.05 + rnd(i + 9) * 0.05), r = 108 + pow(rnd(i + 30), 1.6) * 56, p = polar(r, a), k = 0.6 + 0.4 * sin(t * 2 + Double(i))
            c.dot(p.0, p.1, 0.8 + rnd(i + 60) * 1.9 * k, dust[i % 4])
        }
        for k in 0..<3 { half(k, true) }
        av(); c.ring(102, 4, .cone(t * 0.5, [GradStop(0, 0x6748D8), GradStop(0.4, 0xC9BBFF), GradStop(0.6, 0x3E8BF5), GradStop(1, 0x6748D8)]))
        for k in 0..<3 { half(k, false) }
    }

    // Три слоя волн, кораблик идёт по кругу, рыбки выпрыгивают.
    static func ocean(_ c: Pen, _ t: Double, _ av: () -> Void) {
        let w1 = { (a: Double) -> Double in 129 + 5 * sin(6 * a + 1.5 * t) + 3 * sin(9 * a - 2.1 * t) }
        let w2 = { (a: Double) -> Double in 121 + 5 * sin(7 * a - 1.8 * t + 1) }
        let w3 = { (a: Double) -> Double in 112 + 4 * sin(8 * a + 2.2 * t) }
        for k in [0.0, 1.0] {
            let q = fmod(t * 0.3 + k * 0.5, 1); guard q < 0.55 else { continue }
            let p = q / 0.55, a = k * 2.6 + 0.5 + floor(t * 0.3 + k * 0.5) * 1.9, b = a + (p - 0.5) * 0.5, o = polar(122 + sin(p * .pi) * 26, b)
            c.at(o.0, o.1, b + .pi / 2 + (p - 0.5) * 1.9) {
                c.poly([(-9, 0), (-18, -7), (-16, 0), (-18, 7)], 0xE8593F); c.begin(); c.oval(0, 0, 12, 6.5); c.fill(0xFF7F5E); c.begin(); c.oval(0, 2.5, 9, 3.2); c.fill(0xFFD2BF); c.dot(7, -1.5, 1.6, 0x3A1710)
            }
        }
        let a = -.pi / 2 + t * 0.2, b = polar(w1(a) + 1, a)
        c.at(b.0, b.1, a + .pi / 2 + sin(t * 2.1) * 0.13, 0.98) {
            c.begin(); c.move(0, -4); c.line(0, -34); c.stroke(0x6B4327, 2.2)
            c.poly([(2, -33), (2, -8), (19, -8)], 0xFFF6E8); c.poly([(-2, -29), (-2, -8), (-13, -8)], 0xF6D9B8); c.poly([(0, -34), (0, -39), (-9, -36.5)], 0xE8593F)
            c.begin(); c.move(-19, -5); c.line(20, -5); c.quad(15, 6, 8, 7); c.line(-9, 7); c.quad(-16, 5, -19, -5); c.fill(0xB5432C); c.rect(-17, -3.5, 34, 2.2, 0xFFF6E8)
        }
        c.loop(140, w1); c.fill(0x1B5F9E); c.loop(140, w2); c.fill(0x2E93CC); c.loop(140, w3); c.fill(0x86D8EE)
        for i in 0..<22 {
            let b = Double(i) / 22 * TAU + t * 0.12, p = polar(w1(b) - 3.5, b), q = polar(w2(b + 0.1) - 3, b + 0.1)
            if sin(6 * b + 1.5 * t) > 0.3 { c.dot(p.0, p.1, 2.5, 0xFFFFFF) }
            if sin(7 * b - 1.8 * t + 1.7) > 0.35 { c.dot(q.0, q.1, 2, 0xE4F8FF) }
        }
        c.ring(102, 4, 0xFFFFFF); av()
    }

    // По аватарке едут машины, стоят дома, крутится колесо обозрения, над ней ходят солнце и облака.
    static func city(_ c: Pen, _ t: Double, _ av: () -> Void) {
        let sp = t * 0.07, sun = t * 0.3 - 1.2, s = polar(148, sun), m = polar(148, sun + .pi)
        for i in 0..<8 { c.at(s.0, s.1, Double(i) * TAU / 8 + t * 0.5) { c.poly([(14, -3), (20, 0), (14, 3)], 0xF6B93B) } }
        c.dot(s.0, s.1, 11.5, 0xFFD45E); c.dot(m.0, m.1, 9.5, 0xB9C2E6); c.dot(m.0 - 3, m.1 - 2, 2.2, 0x98A3D2); c.dot(m.0 + 3, m.1 + 3, 1.6, 0x98A3D2)
        func put(_ a: Double, _ k: Double, _ body: () -> Void) { let p = polar(111, a + sp); c.at(p.0, p.1, a + sp + .pi / 2, k, body) }
        func box(_ x: Double, _ w: Double, _ h: Double, _ f: Paint) { c.rect(x, -h, w, h + 4, f) }
        func tower(_ h: Double, _ f: Paint, _ d: Paint, _ k: Double) {
            box(-9, 18, h, f); box(3, 6, h, d)
            for y in stride(from: 6.0, to: h - 3, by: 7) { for x in [-6.0, -0.5] { let lit = rnd(k + y + x) + 0.35 * sin(t * 0.9 + y + k) > 0.45; c.rect(x, -y - 4, 3.6, 4.2, lit ? 0xFFE08A : 0xDCE6FF) } }
        }
        func house(_ f: Paint) { box(-11, 22, 13, 0xFFF3E0); c.poly([(-14, -12), (0, -25), (14, -12)], f); c.rect(-3, -8, 6, 9, 0x7A4A3A); c.rect(5, -9, 4, 4, 0x8EC5F2) }
        func tree(_ f: Paint) { c.rect(-1.6, -9, 3.2, 12, 0x7A4A3A); c.at(0, -9, sin(t * 1.5 + 7) * 0.05) { c.dot(0, -9, 9.5, f); c.dot(-5, -4, 6, f); c.dot(5, -4, 6, f) } }
        func pine() { c.rect(-1.5, -4, 3, 7, 0x7A4A3A); let L: [(Double, Double)] = [(11, 0), (9, 8), (6.5, 16)]; for (w, y) in L { c.poly([(-w, -y - 2), (0, -y - 14), (w, -y - 2)], 0x2F8A5B) } }
        func wheel() {
            c.begin(); c.move(-10, 2); c.line(0, -24); c.line(10, 2); c.stroke(0x8E96AE, 2.6, round: true)
            let f: [Paint] = [0x2F6BFF, 0xFFC23F, 0x2FB295, 0xFFF3E0]
            c.at(0, -24, t * 0.7) { c.ring(18, 2.4, 0xE8593F); for i in 0..<8 { let p = polar(18, Double(i) * TAU / 8); c.begin(); c.move(0, 0); c.line(p.0, p.1); c.stroke(0xE8593F, 1); c.dot(p.0, p.1, 3.6, f[i % 4]) }; c.dot(0, 0, 3, 0xB5432C) }
        }
        put(0, 1, wheel); put(0.42, 1) { tree(0x5DB57A) }; put(0.74, 1) { tower(34, 0x4B78E8, 0x3459C4, 3) }; put(1.06, 1) { tower(25, 0xF0835F, 0xD3633F, 5) }; put(1.42, 1) { tree(0x7CC587) }
        put(1.8, 1.05) { house(0xE8593F) }; put(2.18, 1, pine); put(2.42, 0.8, pine); put(2.76, 1) { tower(38, 0x6A55DE, 0x5140B8, 8) }; put(3.1, 1) { tower(28, 0x2E9CB0, 0x1F7E90, 9) }
        put(3.5, 1.05) { house(0x3E8BF5) }; put(3.86, 1) { tree(0x5DB57A) }; put(4.18, 1, pine); put(4.5, 1.05) { house(0xE9A23B) }; put(4.9, 1) { tower(31, 0xE9A23B, 0xC9821F, 4) }
        put(5.24, 1) { tree(0x7CC587) }; put(5.55, 0.85) { tree(0x5DB57A) }; put(5.9, 1, pine)
        c.dot(0, 0, 114, 0x5DB57A); c.dot(0, 0, 110, 0x525B78); c.save(); c.dash(7, 8); c.rotate(sp); c.ring(106, 1.5, 0xFFFFFF); c.restore()
        let cars: [(Double, Paint, Double)] = [(t * 0.55, 0xE8593F, 1), (-t * 0.4 + 2, 0x2F6BFF, -1), (t * 0.55 + 3.6, 0xFFC23F, 1)]
        for (a, f, d) in cars {
            let p = polar(107, a)
            c.at(p.0, p.1, a + .pi / 2) {
                c.scale(d, 1); c.begin(); c.round(-10, -9, 20, 7.5, 2.5); c.round(-6, -14, 11, 6.5, 2.5); c.fill(f)
                c.rect(-3.8, -12.5, 3.2, 3.8, 0xDDF0FF); c.rect(0.4, -12.5, 3, 3.8, 0xDDF0FF); c.dot(-5.5, -2, 2.6, 0x20242F); c.dot(5.5, -2, 2.6, 0x20242F)
            }
        }
        c.ring(100.5, 3, 0xFFFFFF); av()
        let puff: [(Double, Double, Double)] = [(-9, 1, 7), (0, -3, 9), (9, 1, 7)], clouds: [(Double, Double, Double)] = [(t * 0.11 + 4, 150, 1), (t * 0.09 + 1.2, 153, 0.8)]
        for (a, r, k) in clouds { let p = polar(r, a); c.at(p.0, p.1, 0, k) { for (u, v, q) in puff { c.dot(u, v, q + 1.2, 0xC9D6EE) }; for (u, v, q) in puff { c.dot(u, v, q, 0xFFFFFF) } } }
    }
}

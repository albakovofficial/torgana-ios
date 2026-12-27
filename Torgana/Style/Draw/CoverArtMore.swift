import Foundation

// MARK: Орбита, костёр, воздушные шары, новогодняя площадь
extension CoverArt {
    // Планета с кольцом вращается, вокруг летит ракета, падают кометы
    func orbitBase(_ c: Pen) {
        c.sky(0, 270, [0x120F33, 0x2A1F62, 0x4A2C7A])
        let fog: [(Double, Double, Double, UInt32, Double)] = [(80, 70, 130, 0xD65CA0, 0.32), (330, 210, 150, 0x4A84DC, 0.3), (220, 40, 90, 0x785ADC, 0.3)]
        for (x, y, r, h, a) in fog { c.rect(0, 0, 390, 270, .radial(x, y, 0, x, y, r, [GradStop(0, h, a), GradStop(1, h, 0)])) }
        c.starry(120, 270, 3)
    }
    func orbitLive(_ c: Pen, _ t: Double) {
        c.twinkle(t, 16, 220)
        let X = 268.0, Y = 118.0, R = 52.0, a = t * 0.55
        func rocket() {
            c.at(X, Y, -0.32) { c.at(cos(a) * 112, sin(a) * 27, atan2(cos(a) * 27, -sin(a) * 112), 0.8 + sin(a) * 0.28) {
                let f: [Paint] = [0xFFE08A, 0xFFC04D, 0xFF8A3D, 0xFF6B4A, 0xD9508A, 0x8A5BD0], n = Int(t * 14)
                for i in 0..<6 { let d = Double(i); c.dot(-17 - d * 6 - rnd(i + n) * 3, (rnd(i * 3 + n) - 0.5) * 4, 4.2 - d * 0.6, f[i]) }
                c.poly([(-9, -4), (-16, -11), (-3, -6)], 0xFF5A4E); c.poly([(-9, 4), (-16, 11), (-3, 6)], 0xD9432F)
                c.begin(); c.move(18, 0); c.quad(8, -9, -12, -6); c.line(-12, 6); c.quad(8, 9, 18, 0); c.fill(0xF6F7FC)
                c.begin(); c.move(18, 0); c.quad(13, -4.5, 8, -5.9); c.line(8, 5.9); c.quad(13, 4.5, 18, 0); c.fill(0xFF5A4E); c.dot(1, 0, 3.4, 0x3F66D8); c.dot(1, 0, 2, 0xBFE0FF)
            } }
        }
        func half(_ front: Bool) {
            let q: [(Paint, Double, Double, Double)] = [(0xF2C78A, 90, 23, 9), (0xC98BB8, 76, 19, 4), (0xFFE6BC, 101, 26, 3)]
            c.at(X, Y, -0.32) { for (f, u, v, w) in q { c.begin(); c.oval(0, 0, u, v, 0, front ? 0 : .pi, front ? .pi : TAU); c.stroke(f, w) } }
        }
        if sin(a) < 0 { rocket() }; half(false)
        c.save(); c.begin(); c.arc(X, Y, R, 0, TAU); c.clip(); c.translate(X, Y); c.rotate(-0.32); c.rect(-60, -60, 120, 120, 0xE9845A)
        let bands: [Paint] = [0xF6B07E, 0xD9694A, 0xFFD0A0, 0xC9583F, 0xF2A070, 0xB84E3C]
        for i in 0..<6 {
            let d = Double(i), y = -46 + d * 17, thick = 8 + Double(i % 2) * 3
            c.begin(); c.move(-60, y); for x in stride(from: -60.0, through: 60, by: 6) { c.line(x, y + sin(x * 0.09 + t * 0.8 + d * 1.4) * 3) }
            for x in stride(from: 60.0, through: -60, by: -6) { c.line(x, y + thick + sin(x * 0.07 + t * 0.8 + d) * 2.5) }; c.close(); c.fill(bands[i])
        }
        let sp = fmod(t * 15, 180) - 90; c.begin(); c.oval(sp, 13, 13, 6.5); c.fill(0xB5432F); c.begin(); c.oval(sp, 13, 8, 3.5); c.fill(0xE9845A); c.restore()
        c.dot(X, Y, R + 0.5, .radial(X - 20, Y - 22, 8, X, Y, R + 1, [GradStop(0, 0xFFFFFF, 0.34), GradStop(0.5, 0xC0A0B0, 0), GradStop(1, 0x1E0832, 0.62)]))
        half(true); if sin(a) >= 0 { rocket() }
        let mx = 66 + cos(t * 0.2) * 5; c.dot(mx, 84, 13, 0x5FB9B0); c.dot(mx + 4, 88, 9, .a(0x120F33, 0.3))
        let k = fmod(t * 0.16, 1)
        if k < 0.3 { let u = k / 0.3, x = 30 + u * 300, y = 16 + u * 120; c.begin(); c.move(x, y); c.line(x - 80, y - 32); c.stroke(.linear(x, y, x - 80, y - 32, [GradStop(0, 0xFFFFFF, sin(u * .pi)), GradStop(1, 0xFFFFFF, 0)]), 2.5, round: true) }
    }

    // Костёр у палатки: живое пламя, искры и светлячки
    func campBase(_ c: Pen) {
        c.sky(0, 230, [0x0E1B3D, 0x1F3B66, 0x3A6B80, 0x6FA08E]); c.starry(80, 130, 21)
        c.begin(); c.arc(74, 54, 17, 0.35, 5.05); c.curve(66, 44, 72, 66, 90, 60); c.close(); c.fill(0xFFF4D6)
        c.peaks(0x2A5066, [(-10, 176), (50, 132), (104, 170), (170, 118), (236, 172), (300, 130), (400, 178)])
        for i in 0..<30 { c.fir(Double(i) * 14 - 8, 206 + rnd(i) * 6, 46 + rnd(i + 8) * 46, i % 2 == 1 ? 0x173A48 : 0x1C4552) }
        c.land(0x1B4038, [(-10, 206), (120, 198), (260, 206), (400, 196)])
        let near: [(Double, Double, Double)] = [(16, 232, 110), (376, 234, 124), (46, 226, 70)]; for (x, y, h) in near { c.fir(x, y, h, 0x0F2A2F) }
        c.land(0x234C3C, [(-10, 226), (140, 214), (280, 222), (400, 212)])
    }
    func campLive(_ c: Pen, _ t: Double) {
        let fl = 0.85 + 0.15 * sin(t * 9) * sin(t * 5.3)
        c.rect(130, 90, 260, 180, .radial(262, 214, 6, 262, 214, 120, [GradStop(0, 0xFFB054, 0.5 * fl), GradStop(1, 0xFF963C, 0)]))
        c.poly([(150, 218), (184, 152), (226, 214)], 0xE2703A); c.poly([(184, 152), (226, 214), (206, 216)], 0xF59A55); c.poly([(184, 152), (198, 216), (172, 217)], 0x5A2A1E); c.poly([(184, 152), (172, 217), (178, 217), (185, 176)], 0xFFC07A); c.rect(183, 144, 2, 10, 0x7A3B22)
        c.at(266, 219, 0) {
            c.at(0, 0, 0.28) { c.begin(); c.round(-19, -3.5, 38, 7, 3.5); c.fill(0x5B3423) }; c.at(0, 0, -0.28) { c.begin(); c.round(-19, -3.5, 38, 7, 3.5); c.fill(0x7A4A30) }
            let q: [(Double, Paint, Double)] = [(1, 0xF0532D, 0), (0.72, 0xFF9436, 1.3), (0.44, 0xFFE07A, 2.4)]
            for (s, f, p) in q {
                let w = sin(t * 6 + p) * 4, h = 46 * s * (1 + sin(t * 8.3 + p) * 0.1), b = 17 * s
                c.begin(); c.move(-b, -4); c.curve(-b * 1.35, -h * 0.5, -b * 0.3 + w * 0.4, -h * 0.55, w, -h); c.curve(b * 0.5 + w * 0.4, -h * 0.66, b * 1.4, -h * 0.4, b, -4); c.quad(0, 5, -b, -4); c.fill(f)
            }
        }
        for i in 0..<12 { let u = fmod(t * (0.28 + rnd(i) * 0.2) + rnd(i * 3), 1), x = 266 + sin(u * 7 + Double(i)) * 9 + (rnd(i * 5) - 0.5) * 26 * u; c.dot(x, 186 - u * 92, 1.7 * (1 - u * 0.5), .a(i % 2 == 1 ? 0xFFD27A : 0xFF9A4A, 1 - u)) }
        for i in 0..<13 {
            let d = Double(i), x = rnd(i * 6) * 390 + sin(t * 0.5 + d * 2) * 20, y = 168 + rnd(i * 9) * 74 + cos(t * 0.7 + d) * 9, k = max(0, sin(t * 1.6 + d * 1.9))
            c.dot(x, y, 5, .a(0xDFF58A, k * 0.28)); c.dot(x, y, 1.7, .a(0xF4FFB8, k))
        }
        c.twinkle(t, 9, 100, 31)
    }

    // Шары плывут над туманными горами
    func balloonsBase(_ c: Pen) {
        c.sky(0, 220, [0x6FB3E0, 0xB7DCEB, 0xFFE3C0, 0xFFC9A3]); c.dot(78, 128, 24, 0xFFF6DA)
        c.peaks(0xA6BFD3, [(-10, 176), (46, 126), (90, 158), (150, 98), (214, 160), (262, 122), (318, 166), (400, 118)])
        c.poly([(133, 114), (150, 98), (172, 119), (162, 116), (153, 126), (143, 115)], 0xFFFFFF); c.poly([(34, 134), (46, 126), (60, 136), (50, 135), (44, 140)], 0xFFFFFF)
    }
    func balloonsLive(_ c: Pen, _ t: Double) {
        func fog(_ y: Double, _ a: Double, _ v: Double, _ s: Double) {
            for i in 0..<7 { c.save(); c.translate(fmod(Double(i) * 86 + t * v, 602) - 106, y + Double(i % 2) * 7); c.scale(1, 0.2); c.dot(0, 0, 104 * s, .radial(0, 0, 0, 0, 0, 104 * s, [GradStop(0, 0xFFFAF4, min(1, a * 1.6)), GradStop(1, 0xFFFAF4, 0)])); c.restore() }
        }
        func ball(_ x: Double, _ y: Double, _ s: Double, _ a: Paint, _ b: Paint, _ i: Double) {
            func skin() { c.begin(); c.move(-8, 34); c.curve(-14, 22, -31, 12, -31, -8); c.arc(0, -8, 31, .pi, TAU); c.curve(31, 12, 14, 22, 8, 34); c.close() }
            c.at(x + sin(t * 0.35 + i * 2) * 13, y + sin(t * 0.6 + i) * 6, sin(t * 0.5 + i) * 0.03, s) {
                skin(); c.fill(a); c.save(); skin(); c.clip(); for k in [-1.0, 0, 1] { c.begin(); c.oval(k * 19, -4, k == 0 ? 7.5 : 6.5, 46); c.fill(b) }
                c.rect(-32, -40, 64, 80, .linear(-31, 0, 31, 0, [GradStop(0, 0xFFFFFF, 0.34), GradStop(0.5, 0xB0A0A0, 0), GradStop(1, 0x3C1428, 0.26)])); c.restore()
                c.begin(); c.move(-7, 34); c.line(-5, 44); c.move(7, 34); c.line(5, 44); c.stroke(0x6B4A34, 1)
                let f = max(0, sin(t * 1.7 + i * 2)); if f > 0.3 { c.poly([(-2.5, 42), (0, 42 - 9 * f), (2.5, 42)], 0xFFB23E) }
                c.begin(); c.round(-6, 43, 12, 9, 2.5); c.fill(0x8A5A36)
            }
        }
        fog(172, 0.5, 5, 1); ball(330, 62, 0.52, 0x8D7BE8, 0xCFC5FF, 4); ball(196, 52, 0.6, 0x2FA58F, 0xA9E6D6, 3)
        c.land(0x7FA7A6, [(-10, 198), (70, 176), (160, 200), (260, 178), (400, 200)]); fog(200, 0.55, 8, 1.05); ball(262, 100, 1.08, 0xEE5F4C, 0xFFE1A6, 1)
        c.land(0x4F8074, [(-10, 226), (90, 208), (210, 228), (320, 208), (400, 222)])
        for i in 0..<16 { c.fir(Double(i) * 26 - 4, 246 + rnd(i) * 12, 24 + rnd(i + 2) * 20, i % 2 == 1 ? 0x2F5E55 : 0x386B60) }
        fog(246, 0.3, 11, 1); ball(118, 82, 0.84, 0x3F72D8, 0xFFFFFF, 2)
        for i in 0..<5 { let d = Double(i); c.bird(fmod(t * 12 + d * 11, 470) - 40, 34 + abs(d - 2) * 6 + sin(t) * 3, 5, sin(t * 6 + d) * 2.5, 0x4D6B80, 1.3) }
    }

    // Новогодняя площадь: ёлка с огнями, домики, салют
    func squareBase(_ c: Pen) {
        c.sky(0, 230, [0x0F1740, 0x263673, 0x5B5796]); c.starry(60, 130, 12)
        let H: [(Double, Double, Double, Paint)] = [(0, 92, 58, 0xB5543F), (60, 112, 50, 0xD9954A), (112, 84, 46, 0x4F7C8E), (276, 104, 52, 0x8E5B86), (330, 88, 62, 0xC96B4B)]
        for (i, h) in H.enumerated() {
            let (a, tall, w, f) = h, y = 226 - tall
            c.rect(a, y, w, tall, f); c.rect(a + w - 7, y, 7, tall, .a(0x000000, 0.14))
            let roof: Pts = i % 2 == 1 ? [(a - 3, y), (a + w * 0.2, y - 20), (a + w * 0.8, y - 20), (a + w + 3, y)] : [(a - 3, y), (a + w / 2, y - 30), (a + w + 3, y)]
            c.poly(roof, 0x4A2F3C); c.begin(); for (k, q) in roof.enumerated() { if k == 0 { c.move(q.0, q.1) } else { c.line(q.0, q.1) } }; c.stroke(0xF3F8FF, 6, round: true)
            for r in 0..<3 { for k in 0..<2 { let x = a + Double(k) * (w - 34), z = y + Double(r) * 27; c.rect(x + 9, z + 12, 15, 18, 0x5A2F2A); c.rect(x + 11, z + 14, 11, 14, rnd(i * 5 + r * 3 + k) > 0.2 ? 0xFFD98A : 0x6F6C9A); c.rect(x + 7, z + 29, 19, 3, 0xF3F8FF) } }
        }
        c.land(0xE8F0FC, [(-10, 226), (120, 220), (260, 224), (400, 218)]); c.rect(209, 222, 12, 16, 0x6B4128)
        for i in 0..<6 { let d = Double(i), w = 18 + d * 9.5, y = 78 + d * 24; c.begin(); c.move(215, y); c.quad(215 + w * 0.5, y + 26, 215 + w, y + 36); c.quad(215, y + 47, 215 - w, y + 36); c.quad(215 - w * 0.5, y + 26, 215, y); c.fill(i % 2 == 1 ? 0x1F7A55 : 0x238A60) }
        c.land(0xFFFFFF, [(-10, 244), (110, 238), (250, 242), (400, 236)])
    }
    func squareLive(_ c: Pen, _ t: Double) {
        let tint: [UInt32] = [0xFF7A6B, 0xFFD35C, 0x7BE0C0, 0xA9B8FF, 0xFF9FD0], place = [70.0, 318, 170]
        for k in 0..<3 {
            let p = t * 0.3 + Double(k) / 3, u = fmod(p, 1), n = Int(p), x = place[k] + (rnd(n + k * 9) - 0.5) * 60, y = 44 + rnd(n * 3 + k) * 30
            if u < 0.25 { c.dot(x, 200 - (200 - y) * u / 0.25, 1.7, 0xFFF1C0); continue }
            let q = (u - 0.25) / 0.75, R = 46 * (1 - pow(1 - q, 3)), a = max(0, 1 - q * 1.05)
            for i in 0..<22 { let o = polar(i % 2 == 1 ? R : R * 0.62, Double(i) / 22 * TAU); c.dot(x + o.0, y + o.1 + q * q * 22, 1.9 * (1 - q * 0.5), .a(i % 2 == 1 ? tint[(n + k) % 5] : 0xFFF6D0, a)) }
        }
        let bulb: [Paint] = [0xFF5A4E, 0xFFC93C, 0x7FC4FF, 0xFF9FD0], step = Int(t * 2.6)
        for r in 0..<6 {
            let w = 15 + Double(r) * 9.5, y = 104 + Double(r) * 24
            for i in 0...(r + 2) { let u = Double(i) / Double(r + 2) * 2 - 1, on = (i + r + step) % 3 == 0, by = y + (1 - u * u) * 7; c.dot(215 + u * w, by, on ? 3.6 : 2.3, bulb[(i + r) % 4]); if on { c.dot(215 + u * w, by, 1.8, 0xFFF6DC) } }
        }
        let turn = sin(t * 1.5) * 0.1; c.star(215, 74, 12 + sin(t * 3) * 0.8, 0xFFC93C, turn); c.star(215, 74, 6, 0xFFF1B8, turn)
        let garland: [Paint] = [0xFFD35C, 0xFF7A6B, 0x7BE0C0]
        for i in 0..<26 { let x = Double(i) * 16; guard x < 164 || x > 270 else { continue }; c.dot(x, 146 + sin(Double(i) / 25 * .pi * 4 + 1) * 8, (i + Int(t * 2)) % 2 == 1 ? 2.5 : 1.8, garland[i % 3]) }
        c.flakes(t, 50, 0.7, 1.5, 20, 0.8); c.flakes(t, 16, 1.8, 2.8, 36, 0.95)
    }
}

import Foundation

// Эффекты сделки: t — секунды с начала, ширина рисунка — 390. Всего 5 секунд, гаснет сам (DealEffectView).
enum DealArt: String, CaseIterable, Sendable {
    case confetti, salute, petals, coins, hearts, blizzard
    static let length = 5.0

    func draw(_ c: Pen, _ t: Double, _ w: Double, _ h: Double) {
        switch self { case .confetti: confetti(c, t, w, h); case .salute: salute(c, t, w, h); case .petals: petals(c, t, w, h); case .coins: coins(c, t, w, h); case .hearts: hearts(c, t, w, h); case .blizzard: blizzard(c, t, w, h) }
    }

    private func confetti(_ c: Pen, _ t: Double, _ w: Double, _ h: Double) {
        let f: [Paint] = [0x2F6BFF, 0xFF5A4E, 0xFFC93C, 0x2FB295, 0x8D7BE8], q = (1 - exp(-t * 1.9)) / 1.9
        for i in 0..<110 {
            let n = Double(i), d: Double = i % 2 == 1 ? 1 : -1, a = -.pi / 2 - d * (0.28 + rnd(i) * 0.75), v = h * (1.05 + rnd(i + 9) * 1.35)
            let x = (d > 0 ? w + 8 : -8) + cos(a) * v * q * 0.8 + sin(t * 3 + n) * 8, y = h * 0.92 + sin(a) * v * q + 130 * t * t * (0.55 + rnd(i * 3) * 0.4)
            c.at(x, y, t * (2 + rnd(i) * 5) + n) { c.scale(1, abs(cos(t * 5 + n)) * 0.8 + 0.2); if i % 3 == 0 { c.dot(0, 0, 5, f[i % 5]) } else { c.rect(-6, -4, 12, 8, f[i % 5]) } }
        }
    }

    private func salute(_ c: Pen, _ t: Double, _ w: Double, _ h: Double) {
        let X = [0.5, 0.22, 0.78, 0.38, 0.66, 0.16, 0.84], Y = [0.26, 0.36, 0.3, 0.2, 0.42, 0.22, 0.2], tint: [UInt32] = [0xFF5A4E, 0xFFC22E, 0x2FA5E8, 0x8D7BE8, 0x2FB27E, 0xFF7FB4, 0xFF8A3D], far = [1, 0.68, 0.36]
        for k in 0..<7 {
            let s = t - Double(k) * 0.42; guard s > 0, s < 2.3 else { continue }
            let x = w * X[k], y = h * Y[k], b = 0.5
            if s < b { let q = 1 - pow(1 - s / b, 2), top = h * 0.95 - (h * 0.95 - y) * q; for i in 0..<7 { let d = Double(i); c.dot(x + sin(d * 2 + s * 20) * 1.2, top + d * 7, 3 - d * 0.3, .a(i == 0 ? tint[k] : 0xFFC879, 1 - d / 7)) }; continue }
            let q = (s - b) / 1.8, R = w * 0.3 * (1 - pow(1 - q, 4)), g = q * q * h * 0.07, a = max(0, 1 - pow(q, 1.6))
            for r in 0..<3 { let n = 26 - r * 7, e = R * far[r]; for i in 0..<n {
                let o = polar(e, Double(i) / Double(n) * TAU + Double(r) * 0.2), z = 0.8 + q * 0.15
                c.begin(); c.move(x + o.0 * z, y + o.1 * z + g * 0.8); c.line(x + o.0, y + o.1 + g); c.stroke(.a(r == 1 ? 0xFFD76B : tint[k], a), 3.4 * (1 - q * 0.6), round: true)
                if q > 0.35, (i + r) % 2 == 1 { c.glint(x + o.0, y + o.1 + g, 6 * abs(sin(t * 16 + Double(i))), .a(0xFFF3C4, a)) }
            } }
        }
    }

    private func petals(_ c: Pen, _ t: Double, _ w: Double, _ h: Double) {
        let f: [Paint] = [0xF8A9BE, 0xFBC7D4, 0xEF8AA6, 0xFFDDE6]
        for i in 0..<64 {
            let n = Double(i), s = t - rnd(i) * 1.7; guard s > 0 else { continue }
            let x = rnd(i * 3) * w * 1.3 - w * 0.25 + s * 46 + sin(s * 2 + n) * 22, y = -30 + s * h * (0.24 + rnd(i * 5) * 0.16)
            c.at(x, y, s * (1 + rnd(i)) + n, 0.7 + rnd(i * 7) * 0.8) {
                c.scale(1, 0.35 + 0.65 * abs(sin(s * 2.4 + n)))
                c.begin(); c.move(0, 13); c.curve(-15, 4, -11, -13, -2.5, -12); c.line(0, -8.5); c.line(2.5, -12); c.curve(11, -13, 15, 4, 0, 13); c.fill(f[i % 4])
                c.begin(); c.move(0, 11); c.quad(-1, 2, 0, -6); c.stroke(.a(0xC85073, 0.4), 1)
            }
        }
    }

    private func coins(_ c: Pen, _ t: Double, _ w: Double, _ h: Double) {
        for i in 0..<46 {
            let n = Double(i), s = t - rnd(i * 2) * 1.8; guard s > 0 else { continue }
            let floorY = h * (0.93 - rnd(i * 9) * 0.05), g = h * 1.5, T = sqrt(2 * (floorY + 40) / g)
            var y = -40 + g * s * s / 2, fly = true
            if s >= T {
                var u = s - T, v = sqrt(2 * g * (floorY + 40)) * 0.42, k = 0
                while k < 4, u > 2 * v / g { u -= 2 * v / g; v *= 0.45; k += 1 }
                y = floorY - max(0, v * u - g * u * u / 2); fly = s - T < 1.2
            }
            let x = rnd(i * 5) * w * 0.92 + w * 0.04 + s * (rnd(i) - 0.5) * 30, q = fly ? abs(cos(s * 9 + n)) : 1
            c.at(x, y, fly ? sin(s * 3 + n) * 0.3 : 0, 0.85 + rnd(i * 4) * 0.4) {
                c.begin(); c.oval(0, 2, max(3, 14 * q), 14); c.fill(0xA86A0A); c.scale(max(0.14, q), 1); c.dot(0, 0, 14, 0xFFC93C); c.ring(11, 1.8, 0xE09A1A)
                c.begin(); c.move(-2.5, 7); c.line(-2.5, -6); c.line(1.5, -6); c.curve(6.5, -6, 6.5, 1, 1.5, 1); c.line(-5, 1); c.move(-5, 4); c.line(2.5, 4); c.stroke(0xB87610, 2)
            }
            if fly, sin(s * 9 + n) > 0.97 { c.glint(x + 5, y - 6, 11) }
        }
    }

    private func hearts(_ c: Pen, _ t: Double, _ w: Double, _ h: Double) {
        let f: [Paint] = [0xEE4A62, 0xFF7A8C, 0xFFA9B6, 0xD93A52]
        for i in 0..<40 {
            let n = Double(i), s = t - rnd(i) * 1.9; guard s > 0 else { continue }
            let x = w * (0.08 + rnd(i * 3) * 0.84) + sin(s * 2.2 + n) * 18, y = h * 1.02 - s * h * (0.27 + rnd(i * 5) * 0.17)
            c.at(x, y, sin(s * 2 + n) * 0.2, (0.55 + rnd(i * 7) * 1.15) * (1 + 0.1 * sin(s * 8))) { c.heart(19, f[i % 4]); c.begin(); c.oval(-8, -6, 4, 2.6, -0.6); c.fill(.a(0xFFFFFF, 0.7)) }
        }
    }

    private func blizzard(_ c: Pen, _ t: Double, _ w: Double, _ h: Double) {
        let gust = sin(min(1, t / 4) * .pi), show = min(1, t * 2)
        for i in 0..<130 {
            let n = Double(i), s = t + rnd(i) * 3, r = 1.5 + rnd(i * 9) * 3.2, a = show * (0.6 + rnd(i) * 0.4)
            let x = fmod(rnd(i * 3) * w * 1.6 + s * (60 + 190 * gust) * (0.5 + rnd(i)), w * 1.3) - w * 0.15, y = fmod(rnd(i * 5) * h + s * h * (0.16 + rnd(i * 7) * 0.2), h * 1.1) - h * 0.05
            if i % 7 != 0 { c.dot(x, y, r + 0.8, .a(0x7896CD, 0.4 * a)); c.dot(x, y, r, .a(0xFFFFFF, a)); continue }
            c.at(x, y, s * 1.2 + n) {
                let line: [(Double, UInt32)] = [(5, 0x7EA6E4), (2.2, 0xFFFFFF)]
                for (q, f) in line {
                    c.begin()
                    for k in 0..<6 { let b = Double(k) * TAU / 6, e = polar(12, b), m = polar(7.5, b), u = polar(11, b + 0.34), v = polar(11, b - 0.34); c.move(0, 0); c.line(e.0, e.1); c.move(u.0, u.1); c.line(m.0, m.1); c.line(v.0, v.1) }
                    c.stroke(.a(f, a), q, round: true)
                }
            }
        }
    }
}

import Foundation

// Живые обложки профиля: сцена 390×270, прижата к низу. base — неподвижное (рисуется один раз), live — то, что движется.
enum CoverArt: String, CaseIterable, Sendable {
    case snow, ship, city, orbit, camp, balloons, square
    /// Светлый верх — тёмные часы в строке состояния.
    var lightTop: Bool { self == .balloons }
    func base(_ c: Pen) {
        switch self { case .snow: snowBase(c); case .ship: shipBase(c); case .city: cityBase(c); case .orbit: orbitBase(c); case .camp: campBase(c); case .balloons: balloonsBase(c); case .square: squareBase(c) }
    }
    func live(_ c: Pen, _ t: Double) {
        switch self { case .snow: snowLive(c, t); case .ship: shipLive(c, t); case .city: cityLive(c, t); case .orbit: orbitLive(c, t); case .camp: campLive(c, t); case .balloons: balloonsLive(c, t); case .square: squareLive(c, t) }
    }
}

typealias Pts = [(Double, Double)]

extension Pen {
    func sky(_ y0: Double, _ y1: Double, _ c: [UInt32]) { rect(0, 0, 390, 270, .linear(0, y0, 0, y1, c.enumerated().map { GradStop(Double($0.offset) / Double(c.count - 1), $0.element) })) }
    /// Мягкие холмы.
    func land(_ f: Paint, _ p: Pts, _ base: Double = 270) {
        begin(); move(-10, base); line(-10, p[0].1)
        for i in 0..<(p.count - 1) { let a = p[i], b = p[i + 1]; quad(a.0, a.1, (a.0 + b.0) / 2, (a.1 + b.1) / 2) }
        line(400, p[p.count - 1].1); line(400, base); close(); fill(f)
    }
    func peaks(_ f: Paint, _ p: Pts) { poly([(-10, 270)] + p + [(400, 270)], f) }
    func cloud(_ x: Double, _ y: Double, _ s: Double, _ f: Paint) {
        let b: [(Double, Double, Double)] = [(0, 0, 17), (20, -9, 21), (44, -4, 17), (62, 3, 11), (-16, 4, 10)]
        begin(); for q in b { move(x + (q.0 + q.2) * s, y + q.1 * s); arc(x + q.0 * s, y + q.1 * s, q.2 * s, 0, TAU) }
        move(x - 20 * s, y); line(x + 64 * s, y); line(x + 64 * s, y + 13 * s); line(x - 20 * s, y + 13 * s); close(); fill(f)
    }
    func fir(_ x: Double, _ y: Double, _ h: Double, _ f: Paint, _ snow: Paint? = nil) {
        for i in 0..<4 {
            let d = Double(i), w = h * (0.17 + d * 0.085), t = y - h + d * h * 0.2, b = t + h * 0.34
            begin(); move(x, t); quad(x + w * 0.45, b - h * 0.1, x + w, b); quad(x, b + h * 0.05, x - w, b); quad(x - w * 0.45, b - h * 0.1, x, t); fill(f)
            if let snow { begin(); move(x, t); quad(x + w * 0.3, t + h * 0.12, x + w * 0.55, b - h * 0.1); quad(x + w * 0.2, b - h * 0.13, x, b - h * 0.08); quad(x - w * 0.3, b - h * 0.15, x - w * 0.5, b - h * 0.1); quad(x - w * 0.3, t + h * 0.12, x, t); fill(snow) }
        }
    }
    func starry(_ n: Int, _ h: Double, _ s: Int = 0) { for i in 0..<n { dot(rnd(i * 3 + s) * 390, rnd(i * 7 + s) * h, 0.5 + rnd(i * 5 + s) * 0.9, .a(0xFFFFFF, 0.35 + rnd(i + s) * 0.65)) } }
    func twinkle(_ t: Double, _ n: Int, _ h: Double, _ s: Int = 50) { for i in 0..<n { let k = pow(max(0, sin(t * (0.8 + rnd(i) * 1.2) + Double(i) * 2.1)), 4); glint(rnd(i * 3 + s) * 390, rnd(i * 7 + s) * h, 4.5 * k) } }
    func flakes(_ t: Double, _ n: Int, _ r0: Double, _ r1: Double, _ sp: Double, _ a: Double) {
        begin()
        for i in 0..<n {
            let d = Double(i), r = r0 + rnd(d + r1) * (r1 - r0), fall = rnd(d * 2.3 + sp) * 290 + t * sp * (0.7 + rnd(i) * 0.6), y = fmod(fall, 290) - 10
            let drift = rnd(d * 1.7 + r0) * 410 + sin(t * 0.8 + d) * 9 + t * sp * 0.22, x = fmod(drift, 410) - 10
            move(x + r, y); arc(x, y, r, 0, TAU)
        }
        fill(.a(0xFFFFFF, a))
    }
    func bird(_ x: Double, _ y: Double, _ s: Double, _ f: Double, _ p: Paint, _ w: Double) { begin(); move(x - s, y - f); quad(x - s * 0.4, y - s * 0.4, x, y); quad(x + s * 0.4, y - s * 0.4, x + s, y - f); stroke(p, w, round: true) }
}

// MARK: Снегопад, корабль, вечерний город
private extension CoverArt {
    // Домик в лесу, дым из трубы, три слоя снега
    func snowBase(_ c: Pen) {
        c.sky(0, 200, [0x1C2B57, 0x3B5590, 0x8FA6CC, 0xE4C9C6]); c.starry(40, 110)
        c.dot(316, 52, 27, .a(0xFFF6DC, 0.12)); c.dot(316, 52, 19, 0xFFF3D2); c.dot(310, 47, 3.5, 0xEFDDB2); c.dot(322, 58, 2.3, 0xEFDDB2)
        c.peaks(0x7E95C2, [(-10, 170), (40, 122), (88, 158), (142, 104), (196, 154), (250, 116), (310, 160), (360, 128), (400, 158)])
        c.land(0xA5B8DA, [(-10, 176), (70, 160), (170, 182), (280, 162), (400, 178)])
        for i in 0..<26 { c.fir(Double(i) * 16 - 6, 196 + rnd(i) * 10, 34 + rnd(i + 4) * 26, i % 2 == 1 ? 0x3D5F85 : 0x466B92, .a(0xE8F1FC, 0.55)) }
        c.land(0xDCE8F7, [(-10, 206), (90, 190), (200, 208), (320, 190), (400, 204)])
        let near: [(Double, Double, Double)] = [(24, 226, 74), (62, 220, 52), (372, 228, 86), (334, 218, 56)]; for (x, y, h) in near { c.fir(x, y, h, 0x1F4B53, 0xEEF5FD) }
        c.rect(212, 170, 72, 42, 0x5A3524); for i in 0..<4 { c.rect(212, 170 + Double(i) * 10.5, 72, 10, i % 2 == 1 ? 0x6B412D : 0x75492F) }
        c.rect(262, 134, 11, 24, 0x4A2B1D); c.rect(260, 131, 15, 5, 0xF7FBFF); c.poly([(202, 174), (248, 138), (294, 174), (288, 178), (248, 148), (208, 178)], 0x3E2417)
        c.begin(); c.move(200, 173); c.line(248, 134); c.line(296, 173); c.quad(290, 178, 284, 171); c.quad(270, 172, 262, 160); c.quad(248, 154, 238, 158); c.quad(222, 174, 212, 171); c.quad(206, 178, 200, 173); c.fill(0xF7FBFF)
        c.rect(240, 188, 16, 24, 0x3A2115); c.land(0xF4F9FF, [(-10, 224), (80, 210), (190, 220), (300, 208), (400, 220)])
    }
    func snowLive(_ c: Pen, _ t: Double) {
        let f = 0.82 + 0.18 * sin(t * 5.3) * sin(t * 2.1)
        for x in [219.0, 262] { c.rect(x, 182, 15, 14, .a(0xFFCD6E, f)); c.rect(x + 6.7, 182, 1.6, 14, 0x4A2B1D); c.rect(x, 188.3, 15, 1.6, 0x4A2B1D) }
        for i in 0..<7 { let u = fmod(t * 0.13 + Double(i) / 7, 1); c.dot(268 + sin(u * 5 + t * 0.3) * 7 * u + u * 24, 130 - u * 64, 3.5 + u * 11, .a(0xF1F4FB, 0.34 * (1 - u))) }
        c.flakes(t, 60, 0.6, 1.2, 16, 0.6); c.flakes(t, 40, 1.2, 2, 28, 0.85); c.flakes(t, 14, 2.2, 3.4, 44, 0.95)
    }

    // Закат: солнечная дорожка, волны, чайки
    func shipBase(_ c: Pen) {
        c.sky(0, 168, [0x3D4E9A, 0xA25E9B, 0xF28A6A, 0xFFD08A])
        c.rect(0, 0, 390, 270, .radial(286, 150, 10, 286, 150, 120, [GradStop(0, 0xFFEEB4, 0.85), GradStop(1, 0xFFEEB4, 0)])); c.dot(286, 150, 30, 0xFFF0B8)
        c.rect(0, 164, 390, 106, .linear(0, 164, 0, 270, [GradStop(0, 0xE98A6E), GradStop(0.5, 0x7F5795), GradStop(1, 0x2C3A78)]))
        c.land(0x5A4482, [(-10, 158), (26, 142), (60, 152), (96, 164), (120, 166)], 166)
    }
    func shipLive(_ c: Pen, _ t: Double) {
        let clouds: [(Double, Double, Double, Double)] = [(30, 44, 1, 3), (190, 70, 0.7, 5), (320, 30, 0.85, 4)]
        for (x, y, s, v) in clouds { c.cloud(fmod(x + t * v, 500) - 70, y, s, .a(0xFFD6BE, 0.5)) }
        for i in 0..<13 {
            let d = Double(i), w = (15 + d * 3.2) * (0.62 + 0.38 * sin(t * 2.2 + d * 1.7))
            c.begin(); c.oval(286 + sin(t * 1.3 + d * 0.9) * 4, 169 + d * 7.6, w, 1.9); c.fill(.a(0xFFE3A0, 0.75 - d * 0.045))
        }
        let sx = fmod(t * 7 + 120, 520) - 70, w = sin(t * 1.9) * 2
        c.at(sx, 178 + sin(t * 1.4) * 2.5, sin(t * 1.4 + 0.8) * 0.035, 1.12) {
            func sail(_ x: Double, _ y: Double, _ a: Double, _ b: Double, _ f: Paint) { c.begin(); c.move(x, y); c.quad(x + a + 9 + w, y + b * 0.5, x + a * 0.9, y + b); c.line(x - 1, y + b - 3); c.close(); c.fill(f) }
            c.rect(-13, -66, 2.5, 60, 0x4A2A22); c.rect(13, -76, 2.8, 70, 0x4A2A22); c.rect(34, -52, 2.2, 46, 0x4A2A22)
            sail(-11, -62, 17, 22, 0xFFF4E2); sail(-11, -38, 21, 26, 0xFBE3CB); sail(16, -72, 18, 24, 0xFFF8EC); sail(16, -46, 23, 32, 0xFCE8D2); sail(36, -49, 13, 32, 0xFFF4E2)
            c.poly([(-13, -66), (-28 - w, -62), (-13, -58)], 0xE5533D); c.poly([(14, -76), (-2 - w, -72), (14, -68)], 0xE5533D)
            c.begin(); c.move(-42, -13); c.quad(-20, -6, 0, -7); c.line(46, -9); c.line(66, -16); c.quad(52, 9, 38, 11); c.line(-28, 11); c.quad(-40, 4, -42, -13); c.fill(0x6E3A2C)
            c.begin(); c.move(-40, -5); c.quad(-18, 1, 6, 0); c.line(56, -4); c.stroke(0xF4C076, 2.4); for i in 0..<5 { c.dot(-20 + Double(i) * 13, 5, 1.8, 0xFFD98F) }
        }
        let sea: [UInt32] = [0xA3608F, 0x6F4F93, 0x46478A, 0x2A3873]
        for k in 0..<4 {
            let d = Double(k), y0 = 186 + d * 21, a = 3 + d * 1.1
            c.begin(); c.move(-5, 275)
            for x in stride(from: -5.0, through: 396, by: 8) { let y = sin(x * (0.052 - d * 0.006) + t * (1 + d * 0.28) + d * 2) * a; c.line(x, y0 + y + sin(x * 0.021 - t * 0.6 + d) * 2.2) }
            c.line(396, 275); c.close(); c.fill(.a(sea[k], 0.82))
        }
        for i in 0..<4 { let d = Double(i); c.bird(fmod(rnd(i) * 420 + t * (13 + d * 3), 440) - 25, 60 + d * 15 + sin(t + d) * 6, 8, sin(t * 5 + d * 2) * 4, 0xFFF3E4, 1.7) }
    }

    // Окна зажигаются одно за другим, едут машины
    static let blocks: [(Double, Double, Double, Int)] = { var b: [(Double, Double, Double, Int)] = [], x = -8.0, i = 0; while x < 396 { let w = 30 + rnd(i * 3) * 26; b.append((x, 78 + rnd(i * 5 + 2) * 78, w, i)); x += w + 3; i += 1 }; return b }()
    func cityBase(_ c: Pen) {
        c.sky(0, 220, [0x1D2257, 0x54408B, 0xC9627F, 0xFFB27A]); c.starry(36, 80, 9)
        var a = -10.0, i = 0; while a < 400 { let w = 22 + rnd(i * 9) * 24, h = 88 + rnd(i * 4 + 7) * 72; c.rect(a, 236 - h, w, h, 0x6E4C86); if i % 4 == 1 { c.rect(a + w / 2 - 1, 222 - h, 2, 16, 0x6E4C86) }; a += w; i += 1 }
        let tint: [Paint] = [0x2C2C63, 0x353371, 0x28295A]
        for (x, h, w, i) in Self.blocks { c.rect(x, 236 - h, w, h, tint[i % 3]); c.rect(x, 236 - h, 4, h, .a(0xFFFFFF, 0.06)); if i % 3 == 0 { c.rect(x + w * 0.3, 228 - h, w * 0.4, 8, 0x23244F) } }
        c.rect(0, 236, 390, 34, 0x1B1C40); c.rect(0, 236, 390, 4, 0x2A2B58); for i in 0..<12 { c.rect(Double(i) * 36 + 6, 253, 17, 1.8, 0x55579A) }
    }
    func cityLive(_ c: Pen, _ t: Double) {
        let cyc = fmod(t * 0.055, 1), lit = (cyc < 0.8 ? cyc / 0.8 : 1 - (cyc - 0.8) / 0.2) * 1.05
        for (a, h, w, i) in Self.blocks {
            for (r, y) in stride(from: 244 - h, to: 224, by: 12).enumerated() { for (k, x) in stride(from: a + 7, to: a + w - 8, by: 9.5).enumerated() {
                let s = rnd(i * 31 + r * 7 + k * 3); if s < 0.22 { continue }
                c.rect(x, y, 5, 6.5, s * 0.9 < lit ? (s > 0.82 ? 0x9ED0FF : s > 0.5 ? 0xFFD27A : 0xFFE6AE) : .a(0xFFFFFF, 0.07))
            } }
        }
        let px = fmod(t * 16, 520) - 60, py = 46 - px * 0.03
        c.at(px, py, -0.05) { c.begin(); c.oval(0, 0, 9, 1.7); c.fill(0xD9DBF5); c.poly([(-8, 0), (-12, -5), (-9, -5), (-4, 0)], 0xD9DBF5); c.poly([(-1, 0), (-6, 5), (-3, 5), (4, 0)], 0xB9BDE8) }
        if sin(t * 5) > 0.4 { c.dot(px, py + 2, 1.7, 0xFF6B5E) }
        let paint: [Paint] = [0xE5533D, 0x3F66D8, 0xF2F4FA, 0xF2B63C]
        for i in 0..<7 {
            let right = i % 2 == 1, x = fmod(rnd(i * 4) * 440 + t * (34 + rnd(i) * 26), 460) - 35
            c.at(right ? x : 390 - x, right ? 259 : 246, 0) {
                c.scale(right ? 1 : -1, 1); c.poly([(12, -1), (54, -6), (54, 6), (12, 2)], .linear(12, 0, 54, 0, [GradStop(0, 0xFFECAA, 0.55), GradStop(1, 0xFFECAA, 0)]))
                c.begin(); c.round(-13, -4, 26, 8, 3); c.round(-7, -9, 14, 7, 3); c.fill(paint[i % 4]); c.rect(-4.5, -7.5, 9, 3.5, 0xBFD5F5); c.dot(-7, 4, 2.7, 0x11122B); c.dot(7, 4, 2.7, 0x11122B); c.dot(-13, 0, 1.3, 0xFF5A4E)
            }
        }
    }
}

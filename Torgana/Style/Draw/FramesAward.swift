import Foundation

// Рамки за достижения: спокойнее супер-рамок, но у каждой своё движение.
extension FrameArt {
    static func start(_ c: Pen, _ t: Double, _ av: () -> Void) { c.ring(109, 10, 0x2F6BFF); av(); c.at(0, 0, sin(t * 1.4) * 0.05) { c.begin(); c.arc(0, 0, 133, 0.3 * .pi, 0.7 * .pi); c.stroke(0xFF5A4E, 13, round: true) } }

    static func ribbon(_ c: Pen, _ t: Double, _ av: () -> Void) {
        c.ring(109, 10, 0x1F8E80); c.ring(116, 2, 0x7FD3C7); av()
        c.at(0, 113, sin(t * 1.3) * 0.025) {
            for d in [-1.0, 1.0] { c.poly([(d * 46, -4), (d * 86, 4), (d * 74, 17), (d * 88, 30), (d * 46, 24)], 0xC9402F); c.poly([(d * 46, 24), (d * 46, 15), (d * 58, 26)], 0x8E2618) }
            c.begin(); c.move(-60, -10); c.quad(0, 8, 60, -10); c.line(60, 16); c.quad(0, 34, -60, 16); c.close(); c.fill(0xEC6A55)
            c.star(0, 12.5, 11, 0xFFFFFF); c.star(-28, 8, 6, 0xFFD9D0, -0.12); c.star(28, 8, 6, 0xFFD9D0, 0.12)
        }
    }

    static func compass(_ c: Pen, _ t: Double, _ av: () -> Void) {
        c.ring(113, 18, 0x33436E); c.ring(122, 2, 0x8FA2D8)
        for i in 0..<48 { let a = Double(i) / 48 * TAU, p = polar(i % 4 == 0 ? 108 : 112, a), q = polar(118, a); c.begin(); c.move(p.0, p.1); c.line(q.0, q.1); c.stroke(0xC6D1F2, i % 4 == 0 ? 2.6 : 1.3) }
        av()
        c.at(0, 0, sin(t * 0.7) * 0.28 + sin(t * 2.3) * 0.05) {
            c.at(0, -122, 0) { c.poly([(-12, 14), (0, -26), (0, 14)], 0xFF7A66); c.poly([(12, 14), (0, -26), (0, 14)], 0xD9432F) }
            c.at(0, 122, .pi) { c.poly([(-9, 12), (0, -15), (0, 12)], 0xFFFFFF); c.poly([(9, 12), (0, -15), (0, 12)], 0xB9C5EA) }
        }
    }

    static func spark(_ c: Pen, _ t: Double, _ av: () -> Void) {
        c.ring(109, 9, 0xF0A527); av()
        let b: [(Double, Double)] = [(3, -21), (-11, 3), (-2, 3), (-5, 20), (11, -5), (2, -5)]
        for i in 0..<5 {
            let a = -.pi / 2 + Double(i - 2) * 0.56, k = 1 + 0.14 * max(0, sin(t * 3.4 - Double(i) * 1.1)), p = polar(127, a)
            c.at(p.0, p.1, a + .pi / 2, (i == 2 ? 1.3 : 1) * k) { c.begin(); for (j, q) in b.enumerated() { if j == 0 { c.move(q.0, q.1) } else { c.line(q.0, q.1) } }; c.close(); c.stroke(0xB86E08, 6, round: true); c.poly(b, 0xFFD34F) }
        }
    }

    static func stars(_ c: Pen, _ t: Double, _ av: () -> Void) {
        c.ring(108, 8, 0xD99A1E); c.ring(108, 2.5, 0xFFE08A); av()
        for i in 0..<5 {
            let a = -.pi / 2 + Double(i - 2) * 0.5, k = sin(t * 1.9 - Double(i) * 0.7), base = i == 2 ? 23.0 : i % 4 == 0 ? 14.5 : 18, s = base * (1 + 0.07 * k), p = polar(124, a)
            c.star(p.0, p.1, s + 4, 0xA86F0C, a + .pi / 2); c.star(p.0, p.1, s, 0xFFC93C, a + .pi / 2); c.star(p.0 - 1, p.1 - 1.5, s * 0.55, 0xFFE79A, a + .pi / 2)
            c.glint(p.0 + s * 0.5, p.1 - s * 0.6, 9 * pow(max(0, k), 4))
        }
    }

    static func leaves(_ c: Pen, _ t: Double, _ av: () -> Void) {
        func row(_ r: Double, _ l: Double, _ f: [Paint], _ ph: Double) {
            for i in 0..<22 { let a = (Double(i) + ph) / 22 * TAU, p = polar(r, a); c.at(p.0, p.1, a + 1.05 + sin(t * 1.4 + Double(i) * 0.9) * 0.08) { c.leaf(l + rnd(i + 22) * 7, 11, f[i % f.count], .a(0xFFFFFF, 0.4)) } }
        }
        row(106, 33, [0x2F7D4F, 0x3B8D5B], 0); row(103, 27, [0x5DB36B, 0x86CB7C, 0x4CA362], 0.5); av(); c.ring(103, 5, 0x2F7D4F)
        let berries: [(Double, Double)] = [(0, 0), (0.07, 6), (-0.05, 8)]
        for i in 0..<6 { let a = Double(i) / 6 * TAU + 0.4; for (d, k) in berries { let p = polar(110 + k, a + d); c.dot(p.0, p.1, 5, 0xC93A28); c.dot(p.0 - 1.5, p.1 - 1.5, 1.5, 0xFFB3A5) } }
    }

    static func hearts(_ c: Pen, _ t: Double, _ av: () -> Void) {
        c.ring(107, 8, 0xF08A97); av()
        for i in 0..<9 {
            let a = Double(i) / 9 * TAU - .pi / 2, k = 1 + 0.2 * pow(max(0, sin(t * 2.6 - Double(i) * 0.7)), 3), p = polar(124, a)
            c.at(p.0, p.1, a + .pi / 2, k * (i % 3 == 0 ? 1.35 : 0.9)) { c.heart(13.5, 0xFFFFFF); c.heart(11, i % 3 == 0 ? 0xD93A52 : 0xF0647A); c.dot(-4.5, -3.5, 1.9, .a(0xFFFFFF, 0.75)) }
        }
    }

    private static func wreath(_ c: Pen, _ t: Double, _ leaf1: Paint, _ leaf2: Paint, _ vein: Paint, _ tie: Paint, _ tieDark: Paint) {
        for d in [1.0, -1.0] {
            for i in 0..<10 {
                let u = Double(i) / 9, a = .pi / 2 + d * (0.24 + u * 2.35), p = polar(112, a)
                c.at(p.0, p.1, a + d * .pi / 2 + sin(t * 1.2 + Double(i) * 0.5) * 0.03, 1 - u * 0.32) { c.at(0, 0, -d * 0.55) { c.leaf(31, 9.5, leaf1, vein) }; c.at(0, 0, d * 0.5) { c.leaf(27, 8.5, leaf2, vein) } }
            }
            c.begin(); c.arc(0, 0, 112, .pi / 2 + d * 0.12, .pi / 2 + d * 2.5, back: d < 0); c.stroke(vein, 3, round: true)
        }
        c.at(0, 114, 0) {
            c.poly([(-4, 0), (-19, 17), (-9, 18), (2, 4)], tieDark); c.poly([(4, 0), (19, 17), (9, 18), (-2, 4)], tieDark)
            for d in [-1.0, 1.0] { c.begin(); c.move(0, 0); c.quad(d * 13, -14, d * 21, -3); c.quad(d * 17, 9, 0, 0); c.fill(tie) }
            c.dot(0, 0, 5, tieDark)
        }
    }
    static func laurel(_ c: Pen, _ t: Double, _ av: () -> Void) { c.ring(104, 5, 0x8FA0BE); av(); wreath(c, t, 0x93A5C6, 0xC3CFE4, 0x6E80A3, 0x2F6BFF, 0x1E49C4) }
    static func crown(_ c: Pen, _ t: Double, _ av: () -> Void) {
        c.ring(104, 5, 0xC98F1B); av(); wreath(c, t, 0xE0A52B, 0xF7D272, 0xA9730F, 0xD23F33, 0xA32A20)
        c.at(0, -112, sin(t * 1.1) * 0.03) {
            c.begin(); c.move(-36, 16); c.line(-42, -20); c.line(-20, -4); c.line(0, -32); c.line(20, -4); c.line(42, -20); c.line(36, 16); c.quad(0, 24, -36, 16); c.close()
            c.fill(.linear(-40, 0, 40, 0, [GradStop(0, 0xE0A02A), GradStop(0.45, 0xFFE9A0), GradStop(1, 0xD08E1C)]), keep: true); c.stroke(0x9A650B, 3, round: true)
            let tips: [(Double, Double)] = [(-42, -22), (0, -34), (42, -22)]; for (x, y) in tips { c.dot(x, y, 5, 0xFFE08A) }
            c.poly([(0, -4), (8, 5), (0, 14), (-8, 5)], 0xD23F33); c.dot(-21, 5, 4, 0x2F6BFF); c.dot(21, 5, 4, 0x2F6BFF); c.glint(14, -14, 13 * pow(max(0, sin(t * 1.4)), 5))
        }
    }

    /// Рамка по имени из каталога; nil — такой рамки нет (старая версия приложения и новая вещь).
    static func named(_ id: String) -> ((Pen, Double, () -> Void) -> Void)? {
        switch id {
        case "garland": garland
        case "dragon": dragon
        case "fire": fire
        case "aurora": aurora
        case "gold": gold
        case "sakura": sakura
        case "galaxy": galaxy
        case "ocean": ocean
        case "city": city
        case "start": start
        case "ribbon": ribbon
        case "compass": compass
        case "spark": spark
        case "stars": stars
        case "leaves": leaves
        case "hearts": hearts
        case "laurel": laurel
        case "crown": crown
        default: nil
        }
    }
}

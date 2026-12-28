import SwiftUI

// Печать с узором, как на бланках: зелёная — проверенные документы, синяя — статус продавца (medal.js сайта).
enum Seal: String {
    case doc, `self`, ip, org, priv

    var blue: Bool { self != .doc && self != .priv }
    var ink: Color { self == .priv ? T.text : blue ? .dyn(0x1A2E7E, 0xDCE4FF) : .dyn(0x0B4F3C, 0xD3F3E5) }
    var sub: Color { self == .priv ? T.muted : blue ? .dyn(0x4D5C96, 0xAAB7E6) : .dyn(0x3F6F60, 0x9CCBB8) }
    var soft: Color { self == .priv ? T.raised : blue ? .dyn(0xE4E9FB, 0x232C4C) : .dyn(0xE3F1EA, 0x1D3A30) }
    var bg: LinearGradient { LinearGradient(colors: [soft, self == .priv ? T.raised : blue ? .dyn(0xF1F4FD, 0x252A3B) : .dyn(0xF2F8F4, 0x21302B)], startPoint: .topLeading, endPoint: .bottomTrailing) }
    var net: Color { blue ? Color.dyn(0x2845C8, 0x96ACFF).opacity(0.28) : Color.dyn(0x0F7A58, 0x78D6B2).opacity(0.32) }
    var base: Color { blue ? .dyn(0xFFFFFF, 0x151B30) : .dyn(0xFFFFFF, 0x12241D) }
    var dot: Color { self == .priv ? .dyn(0x5E6370, 0x7C8190) : blue ? .dyn(0x2845C8, 0x4B6BF0) : .dyn(0x0F7A58, 0x1B8F69) }
    var rose: Color { Color(hex: blue ? 0x4E6CE8 : 0x25A67B) }
    var core: [Color] { blue ? [Color(hex: 0x6F8CFF), Color(hex: 0x2845C8), Color(hex: 0x1A2E8C)] : [Color(hex: 0x2FB98A), Color(hex: 0x0F7A58), Color(hex: 0x0A5440)] }
}

/// Защитная сетка: кривые с плавным биением.
struct DocNet: Shape {
    var count = 9
    func path(in r: CGRect) -> Path {
        var p = Path()
        for k in 0..<count {
            for i in 0...60 {
                let t = Double(i) / 60
                let amp = r.height * 0.42 * (0.55 + 0.45 * sin(t * .pi * 3))
                let pt = CGPoint(x: r.minX + r.width * t, y: r.midY + amp * sin(t * .pi * 5 + Double(k) * .pi * 2 / Double(count)))
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
        }
        return p
    }
}

private struct DocRose: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let s = r.width / 64
        for k in 0..<4 {
            for i in 0...120 {
                let a = Double(i) / 120 * .pi * 2, rad = (26.5 + 4 * sin(a * 12 + Double(k) * .pi / 2)) * s
                let pt = CGPoint(x: r.midX + rad * cos(a), y: r.midY + rad * sin(a))
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            p.closeSubpath()
        }
        return p
    }
}

/// Знак внутри печати, поле 64 × 64: галочка, человек, портфель, здание.
private struct SealGlyph: Shape {
    let seal: Seal
    func path(in r: CGRect) -> Path {
        var p = Path()
        func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }
        switch seal {
        case .doc:
            p.move(to: pt(23.5, 32.8)); p.addLine(to: pt(29.5, 38.8)); p.addLine(to: pt(41, 26.2))
        case .`self`, .priv:
            let big = seal == .priv
            p.addEllipse(in: big ? CGRect(x: 25.4, y: 18.4, width: 13.2, height: 13.2) : CGRect(x: 27.1, y: 21.7, width: 9.8, height: 9.8))
            p.move(to: big ? pt(19.5, 45) : pt(22.8, 41))
            if big { p.addCurve(to: pt(44.5, 45), control1: pt(22.5, 31.2), control2: pt(41.5, 31.2)) } else { p.addCurve(to: pt(41.2, 41), control1: pt(25, 30.9), control2: pt(39, 30.9)) }
        case .ip:
            p.addRoundedRect(in: CGRect(x: 21.5, y: 27, width: 21, height: 14), cornerSize: CGSize(width: 2.8, height: 2.8))
            p.move(to: pt(28, 27)); p.addLine(to: pt(28, 25.2)); p.addQuadCurve(to: pt(30.6, 22.8), control: pt(28, 22.8)); p.addLine(to: pt(33.4, 22.8)); p.addQuadCurve(to: pt(36, 25.2), control: pt(36, 22.8)); p.addLine(to: pt(36, 27))
            p.move(to: pt(21.5, 33.2)); p.addLine(to: pt(42.5, 33.2))
        case .org:
            p.move(to: pt(23.5, 42)); p.addLine(to: pt(23.5, 24.6)); p.addQuadCurve(to: pt(25.5, 22.6), control: pt(23.5, 22.6)); p.addLine(to: pt(33.5, 22.6)); p.addQuadCurve(to: pt(35.5, 24.6), control: pt(35.5, 22.6)); p.addLine(to: pt(35.5, 42))
            p.move(to: pt(35.5, 30)); p.addLine(to: pt(39.5, 30)); p.addQuadCurve(to: pt(41.5, 32), control: pt(41.5, 30)); p.addLine(to: pt(41.5, 42))
            p.move(to: pt(21, 42)); p.addLine(to: pt(43, 42))
            for y in [28.0, 33, 38] { p.move(to: pt(28, y)); p.addLine(to: pt(31, y)) }
        }
        return p.applying(CGAffineTransform(scaleX: r.width / 64, y: r.height / 64))
    }
}

struct DocMedal: View {
    var size: CGFloat = 56
    /// Появление: узор поворачивается, рисуется знак. В списках — сразу готовая.
    var animated = false
    var seal: Seal = .doc
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let on = shown || !animated || still
        ZStack {
            if seal == .priv {   // частное лицо: без узора, чтобы не спутать с проверкой
                Circle().fill(T.sunken)
                SealGlyph(seal: seal).stroke(T.text2, style: StrokeStyle(lineWidth: size * (size < 32 ? 4.2 : 3.2) / 64, lineCap: .round))
            } else {
                Circle().fill(seal.base).padding(size * 0.02)
                DocRose().stroke(seal.rose, lineWidth: max(0.5, size / 58)).rotationEffect(.degrees(on ? 0 : -70)).scaleEffect(on ? 1 : 0.7).opacity(on ? 1 : 0)
                Circle().fill(LinearGradient(colors: seal.core, startPoint: .topLeading, endPoint: .bottomTrailing)).padding(size * 10.5 / 64)
                Circle().strokeBorder(.white.opacity(0.38), lineWidth: size / 64).padding(size * 13.4 / 64)
                SealGlyph(seal: seal).trim(from: 0, to: on ? 1 : 0)
                    .stroke(.white, style: StrokeStyle(lineWidth: size * (seal == .doc ? 4.4 : size < 32 ? 3.4 : 2.6) / 64, lineCap: .round, lineJoin: .round)).animation(.easeOut(duration: 0.45).delay(0.25), value: on)
            }
        }
        .frame(width: size, height: size)
        .animation(.spring(duration: 0.9, bounce: 0.1), value: on)
        .onAppear { shown = true }
        .accessibilityHidden(true)
    }
}

import SwiftUI

// Фигуры входа (26.12, выбор владельца «вместо щита — своя фигура на каждом экране»): человек, конверт, замок, ключ.
// Каждая — в трёх цветах: синяя, зелёная (получилось), красная (не подошло). Контуры — те же, что на сайте
// (public/assets/js/figures.js, сетка 80 × 92): правите здесь — поправьте и там. Движение даёт FigureCard.
enum Fig: String { case user, mail, lock, key, net, star, badge, card }
enum FigTint: Int { case blue, green, red }

extension Fig {
    static let grid = CGSize(width: 80, height: 92)

    /// Контур в сетке 80 × 92 (у ключа внутри — отверстие, заливка «чёт-нечет»).
    var outline: Path { shape(hole: true) }
    /// Зелёная и красная фигура: у ключа отверстия нет — галочка и крестик встают в головку.
    var solid: Path { shape(hole: false) }

    private func shape(hole: Bool) -> Path {
        var p = Path()
        switch self {
        case .user:
            p.addEllipse(in: CGRect(x: 20, y: 5, width: 40, height: 40))
            p.move(to: CGPoint(x: 6, y: 80))
            p.addCurve(to: CGPoint(x: 40, y: 51), control1: CGPoint(x: 6, y: 62), control2: CGPoint(x: 21, y: 51))
            p.addCurve(to: CGPoint(x: 74, y: 80), control1: CGPoint(x: 59, y: 51), control2: CGPoint(x: 74, y: 62))
            p.addQuadCurve(to: CGPoint(x: 64, y: 90), control: CGPoint(x: 74, y: 90))
            p.addLine(to: CGPoint(x: 16, y: 90))
            p.addQuadCurve(to: CGPoint(x: 6, y: 80), control: CGPoint(x: 6, y: 90))
            p.closeSubpath()
        case .mail: p.addRoundedRect(in: box, cornerSize: CGSize(width: 15, height: 15))
        case .lock: p.addRoundedRect(in: box, cornerSize: CGSize(width: 17, height: 17))
        case .key:
            p.move(to: CGPoint(x: 33, y: 50))
            p.addArc(center: CGPoint(x: 40, y: 26), radius: 25, startAngle: .degrees(106.26), endAngle: .degrees(433.74), clockwise: false)
            p.addLine(to: CGPoint(x: 47, y: 54))
            p.addLine(to: CGPoint(x: 54, y: 54))
            p.addQuadCurve(to: CGPoint(x: 57, y: 57), control: CGPoint(x: 57, y: 54))
            p.addLine(to: CGPoint(x: 57, y: 61))
            p.addQuadCurve(to: CGPoint(x: 54, y: 64), control: CGPoint(x: 57, y: 64))
            p.addLine(to: CGPoint(x: 47, y: 64))
            p.addLine(to: CGPoint(x: 47, y: 69))
            p.addLine(to: CGPoint(x: 51, y: 69))
            p.addQuadCurve(to: CGPoint(x: 54, y: 72), control: CGPoint(x: 54, y: 69))
            p.addLine(to: CGPoint(x: 54, y: 76))
            p.addQuadCurve(to: CGPoint(x: 51, y: 79), control: CGPoint(x: 54, y: 79))
            p.addLine(to: CGPoint(x: 47, y: 79))
            p.addLine(to: CGPoint(x: 47, y: 84))
            p.addQuadCurve(to: CGPoint(x: 40, y: 91), control: CGPoint(x: 47, y: 91))
            p.addQuadCurve(to: CGPoint(x: 33, y: 84), control: CGPoint(x: 33, y: 91))
            p.closeSubpath()
            if hole { p.addEllipse(in: CGRect(x: 30.5, y: 12.5, width: 19, height: 19)) }
        case .net: p.addEllipse(in: box)
        case .card: p.addRoundedRect(in: box, cornerSize: CGSize(width: 20, height: 20))
        case .star: p = Self.starPath
        case .badge:
            func at(_ a: Double, _ r: Double) -> CGPoint { CGPoint(x: 40 + sin(a) * r, y: 46 - cos(a) * r) }
            let w = 2 * Double.pi / 12
            p.move(to: at(-0.5 * w, 35.5))
            for i in 0..<12 { p.addQuadCurve(to: at((Double(i) + 0.5) * w, 35.5), control: at(Double(i) * w, 43.5)) }
            p.closeSubpath()
        }
        return p
    }

    /// Прямоугольник вокруг контура — по нему ложится градиент.
    var box: CGRect {
        switch self {
        case .user: return CGRect(x: 6, y: 5, width: 68, height: 85)
        case .mail: return CGRect(x: 1, y: 27, width: 78, height: 59)
        case .lock: return CGRect(x: 6, y: 38, width: 68, height: 52)
        case .key: return CGRect(x: 15, y: 1, width: 50, height: 90)
        case .net: return CGRect(x: 1, y: 8, width: 78, height: 78)
        case .star: return CGRect(x: 1, y: 6, width: 78, height: 77)
        case .badge: return CGRect(x: 0.5, y: 6.5, width: 79, height: 79)
        case .card: return CGRect(x: 0, y: 0, width: 80, height: 92)
        }
    }

    /// Блик сверху слева.
    var gloss: CGRect {
        switch self {
        case .user: return CGRect(x: 0, y: -2, width: 60, height: 36)
        case .mail: return CGRect(x: -20, y: 10, width: 100, height: 44)
        case .lock: return CGRect(x: -16, y: 24, width: 88, height: 38)
        case .key: return CGRect(x: -1, y: -7, width: 64, height: 40)
        case .net: return CGRect(x: -7, y: 4, width: 72, height: 48)
        case .star: return CGRect(x: 0, y: 4, width: 60, height: 44)
        case .badge: return CGRect(x: -5, y: 4, width: 68, height: 44)
        case .card: return CGRect(x: -17, y: -14, width: 92, height: 52)
        }
    }

    /// Середина галочки и крестика.
    var markY: CGFloat { switch self { case .user: return 47; case .mail: return 58; case .lock: return 64; case .key: return 26; case .badge, .card: return 46; case .net: return 47; case .star: return 48 } }
    /// Размер галочки и крестика: в головку ключа — меньше.
    var markScale: CGFloat { self == .key ? 0.78 : 1 }
}

extension Fig {
    /// Звезда со скруглёнными лучами: точки сглаживания, как в контуре сайта (Q и T).
    static let starPath: Path = {
        func c(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }
        var p = Path()
        p.move(to: c(40, 6)); p.addQuadCurve(to: c(45.5, 10), control: c(43.5, 6)); p.addLine(to: c(53.5, 27.5)); p.addQuadCurve(to: c(57, 30), control: c(54.5, 29.5))
        p.addLine(to: c(74, 32)); p.addQuadCurve(to: c(79, 36), control: c(78, 32.5)); p.addQuadCurve(to: c(77, 42.5), control: c(80, 39.5))
        p.addLine(to: c(64.5, 54.5)); p.addQuadCurve(to: c(63, 59), control: c(62.5, 56.5)); p.addLine(to: c(66.5, 76.5))
        p.addQuadCurve(to: c(64, 82.5), control: c(67, 80.5)); p.addQuadCurve(to: c(57, 82.5), control: c(61, 84.5)); p.addLine(to: c(42.5, 74.5))
        p.addQuadCurve(to: c(37.5, 74.5), control: c(40, 73)); p.addLine(to: c(23, 82.5)); p.addQuadCurve(to: c(16, 82.5), control: c(19, 84.5)); p.addQuadCurve(to: c(13.5, 76.5), control: c(13, 80.5))
        p.addLine(to: c(17, 59)); p.addQuadCurve(to: c(15.5, 54.5), control: c(17.5, 56.5)); p.addLine(to: c(3, 42.5)); p.addQuadCurve(to: c(1, 36), control: c(0, 39.5)); p.addQuadCurve(to: c(6, 32), control: c(2, 32.5))
        p.addLine(to: c(23, 30)); p.addQuadCurve(to: c(26.5, 27.5), control: c(25.5, 29.5)); p.addLine(to: c(34.5, 10)); p.addQuadCurve(to: c(40, 6), control: c(36.5, 6))
        p.closeSubpath()
        return p
    }()
}

/// Любая линия из сетки 80 × 92, растянутая на место фигуры.
struct FigShape: Shape {
    let line: Path
    func path(in r: CGRect) -> Path {
        line.applying(CGAffineTransform(translationX: r.minX, y: r.minY).scaledBy(x: r.width / Fig.grid.width, y: r.height / Fig.grid.height))
    }
}

/// Крестик: сначала одна линия, потом вторая (t от 0 до 1).
private struct FigCross: Shape {
    var t: CGFloat
    let dy: CGFloat
    var animatableData: CGFloat {
        get { t }
        set { t = newValue }
    }
    func path(in r: CGRect) -> Path {
        var p = Path()
        let a = min(1, t * 2), b = max(0, t * 2 - 1), y = 36.5 + dy
        if a > 0 { p.move(to: CGPoint(x: 29.5, y: y)); p.addLine(to: CGPoint(x: 29.5 + 21 * a, y: y + 21 * a)) }
        if b > 0 { p.move(to: CGPoint(x: 50.5, y: y)); p.addLine(to: CGPoint(x: 50.5 - 21 * b, y: y + 21 * b)) }
        return p
    }
}

/// Фигура 80 × 92: тело в нужном цвете, то, что позади (письмо, дужка), белые детали, галочка и крестик.
struct FigureView: View {
    let fig: Fig
    var tint: FigTint = .blue
    var open = false            // замок открыт
    var glyph = true            // белые детали (замочная скважина, клапан конверта)
    var check: CGFloat = 0
    var cross: CGFloat = 0
    var mark = false            // галочка или крестик видны
    var sheen: CGFloat = 0      // каждый +1 — полоска света пробегает по фигуре
    @State private var here = false

    var body: some View {
        ZStack {
            skin(.blue)
            skin(.green).opacity(tint == .green ? 1 : 0)
            skin(.red).opacity(tint == .red ? 1 : 0)
            LinearGradient(colors: [.white.opacity(0), .white.opacity(0.55), .white.opacity(0)], startPoint: .leading, endPoint: .trailing)
                .frame(width: 44, height: 132).rotationEffect(.degrees(16))
                .modifier(FigKick(t: sheen, keys: [(0, 0), (1, 170)], how: .slide)).offset(x: -78)
                .animation(.easeInOut(duration: 0.36), value: sheen)
                .frame(width: 80, height: 92).clipShape(FigShape(line: fig.outline), style: FillStyle(eoFill: true))
            details.opacity(glyph ? 1 : 0).scaleEffect(glyph ? 1 : 0.6)
            FigShape(line: tick).trim(from: 0, to: check).stroke(.white, style: line(6)).opacity(mark ? 1 : 0).scaleEffect((mark ? 1 : 0.5) * fig.markScale, anchor: UnitPoint(x: 0.5, y: fig.markY / 92))
            FigCross(t: cross, dy: fig.markY - 47.5).stroke(.white, style: line(6)).opacity(mark ? 1 : 0).scaleEffect((mark ? 1 : 0.5) * fig.markScale, anchor: UnitPoint(x: 0.5, y: fig.markY / 92))
        }
        .frame(width: 80, height: 92)
        .rotationEffect(.degrees(fig == .key && !here ? -28 : 0)).scaleEffect(fig == .key && !here ? 0.5 : 1)
        .onAppear { withAnimation(.spring(response: 0.5, dampingFraction: 0.6).delay(0.12)) { here = true } }
        .accessibilityHidden(true)
    }

    private func line(_ w: CGFloat) -> StrokeStyle { StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round) }

    private var tick: Path {
        var p = Path()
        let dy = fig.markY - 47.5
        p.move(to: CGPoint(x: 24.5, y: 48.5 + dy)); p.addLine(to: CGPoint(x: 35, y: 59 + dy)); p.addLine(to: CGPoint(x: 55.5, y: 36 + dy))
        return p
    }

    private func colors(_ t: FigTint) -> [Color] {
        switch t {
        case .blue where fig == .star: return [Color(hex: 0xFFD766), Color(hex: 0xF6B21B), Color(hex: 0xD98A06)]
        case .blue: return [Color(hex: 0x5F7CF0), Color(hex: 0x2F4FD8), Color(hex: 0x1F379F)]
        case .green: return [Color(hex: 0x5FD487), Color(hex: 0x25B553), Color(hex: 0x17833A)]
        case .red: return [Color(hex: 0xF0666E), Color(hex: 0xDC3540), Color(hex: 0xA51F2B)]
        }
    }

    private func skin(_ t: FigTint) -> some View {
        let c = colors(t), b = fig.box, g = fig.gloss, body = t == .blue ? fig.outline : fig.solid
        let from = UnitPoint(x: (b.minX + b.width * 0.25) / 80, y: b.minY / 92), to = UnitPoint(x: (b.minX + b.width * 0.8) / 80, y: b.maxY / 92)
        return ZStack {
            behind(c[1])
            FigShape(line: body).fill(LinearGradient(colors: c, startPoint: from, endPoint: to), style: FillStyle(eoFill: true))
            ZStack(alignment: .topLeading) {
                Ellipse().fill(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom))
                    .frame(width: g.width, height: g.height).offset(x: g.minX, y: g.minY)
                Rectangle().fill(EllipticalGradient(colors: [.white.opacity(0.36), .white.opacity(0)], center: .bottom, startRadiusFraction: 0, endRadiusFraction: 0.5))
                    .frame(width: 80, height: 92)
            }
            .frame(width: 80, height: 92, alignment: .topLeading)
            .clipShape(FigShape(line: body), style: FillStyle(eoFill: true))
            FigShape(line: body).stroke(.white.opacity(0.3), lineWidth: 1)
        }
    }

    /// Позади тела: письмо, выглядывающее из конверта, и дужка замка.
    @ViewBuilder private func behind(_ color: Color) -> some View {
        if fig == .mail {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0xEEF2FF)).overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(hex: 0x2A47C9, alpha: 0.22), lineWidth: 1))
                Capsule().fill(Color(hex: 0x2A47C9, alpha: 0.42)).frame(width: 27.4, height: 3.4).offset(x: 8.3, y: 8.8)
                Capsule().fill(Color(hex: 0x2A47C9, alpha: 0.42)).frame(width: 39.4, height: 3.4).offset(x: 8.3, y: 16.3)
            }
            .frame(width: 56, height: 56).offset(y: -11 + (here ? 0 : 22))
        } else if fig == .lock {
            let up = open && here
            ZStack {
                FigShape(line: Self.shackle).stroke(color, lineWidth: 10.5)
                FigShape(line: Self.shine).stroke(.white.opacity(0.45), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
            }
            .rotationEffect(.degrees(up ? 15 : 0), anchor: UnitPoint(x: 59 / 80, y: 46 / 92))
            .offset(y: up ? -5 : !here && !open ? -8 : 0)
        }
    }

    private static let shackle: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 21, y: 46)); p.addLine(to: CGPoint(x: 21, y: 25))
        p.addArc(center: CGPoint(x: 40, y: 25), radius: 19, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        p.addLine(to: CGPoint(x: 59, y: 46))
        return p
    }()
    private static let shine: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 18.5, y: 44)); p.addLine(to: CGPoint(x: 18.5, y: 25))
        p.addArc(center: CGPoint(x: 40, y: 25), radius: 21.5, startAngle: .degrees(180), endAngle: .degrees(259), clockwise: false)
        return p
    }()

    @ViewBuilder private var details: some View {
        switch fig {
        case .mail:
            FigShape(line: Path { p in
                p.move(to: CGPoint(x: 9, y: 38)); p.addLine(to: CGPoint(x: 34.5, y: 58.5))
                p.addQuadCurve(to: CGPoint(x: 45.5, y: 58.5), control: CGPoint(x: 40, y: 62.6)); p.addLine(to: CGPoint(x: 71, y: 38))
            }).stroke(.white, style: line(5))
        case .lock:
            FigShape(line: Path { p in
                p.addEllipse(in: CGRect(x: 33, y: 54, width: 14, height: 14))
                p.addRoundedRect(in: CGRect(x: 36.5, y: 60, width: 7, height: 17.5), cornerSize: CGSize(width: 3.5, height: 3.5))
            }).fill(.white)
        case .net:
            ZStack {
                FigShape(line: Path { p in
                    p.move(to: CGPoint(x: 3, y: 47)); p.addLine(to: CGPoint(x: 77, y: 47))
                    p.move(to: CGPoint(x: 8.5, y: 27.5)); p.addLine(to: CGPoint(x: 71.5, y: 27.5))
                    p.move(to: CGPoint(x: 8.5, y: 66.5)); p.addLine(to: CGPoint(x: 71.5, y: 66.5))
                }).stroke(.white.opacity(0.88), lineWidth: 3.4)
                Ellipse().stroke(.white.opacity(0.88), lineWidth: 3.4).frame(width: here ? 46 : 24, height: 76).offset(y: 1)
                    .animation(FigFX.calm ? nil : .easeInOut(duration: 3.4).repeatForever(autoreverses: true), value: here)
            }
        case .badge:
            ZStack(alignment: .topLeading) {
                Circle().fill(.white).frame(width: 18, height: 18).offset(x: 31, y: 28.5)
                UnevenRoundedRectangle(topLeadingRadius: 15, bottomLeadingRadius: 3, bottomTrailingRadius: 3, topTrailingRadius: 15, style: .continuous).fill(.white)
                    .frame(width: 33, height: 16.8).offset(x: 23.5, y: 50)
            }
            .frame(width: 80, height: 92, alignment: .topLeading)
        case .user, .key, .star, .card: Color.clear
        }
    }
}

/// Движение «туда и обратно»: каждый +1 к t проходит по ключам (время, значение) один раз.
struct FigKick: GeometryEffect {
    enum How { case slide, turn, zoom, lift(CGFloat) }
    var t: CGFloat
    let keys: [(CGFloat, CGFloat)]
    let how: How
    var anchor = UnitPoint.center
    var animatableData: CGFloat {
        get { t }
        set { t = newValue }
    }

    private var value: CGFloat {
        let u = t - t.rounded(.down)
        guard u > 0.0001, let next = keys.firstIndex(where: { $0.0 >= u }), next > 0 else { return keys[0].1 }
        let a = keys[next - 1], b = keys[next], k = (u - a.0) / max(0.0001, b.0 - a.0)
        return a.1 + (b.1 - a.1) * k * k * (3 - 2 * k)
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let v = value, c = CGPoint(x: size.width * anchor.x, y: size.height * anchor.y)
        var m = CGAffineTransform.identity
        switch how {
        case .slide: m = CGAffineTransform(translationX: v, y: 0)
        case .turn: m = CGAffineTransform(translationX: c.x, y: c.y).rotated(by: v * .pi / 180).translatedBy(x: -c.x, y: -c.y)
        case .zoom: m = CGAffineTransform(translationX: c.x, y: c.y).scaledBy(x: v, y: v).translatedBy(x: -c.x, y: -c.y)
        case .lift(let grow): m = CGAffineTransform(translationX: c.x, y: c.y - 5 * v).scaledBy(x: 1 + grow * v, y: 1 + grow * v).translatedBy(x: -c.x, y: -c.y)
        }
        return ProjectionTransform(m)
    }
}

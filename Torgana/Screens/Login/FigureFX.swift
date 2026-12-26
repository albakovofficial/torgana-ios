import SwiftUI

// Мелкие эффекты карточки входа: вспышка успеха, красные волны, загрузка в кнопке, галочка на плашке.

/// Вспышка: три кольца и частицы расходятся от фигуры (те же числа, что на сайте, — burst.js).
struct FigureBurst: View {
    let start: Date
    private static let size: CGFloat = 460

    private struct Dot { let a, r, s, d: Double; let kind: Int; let color: Color }
    private static let dots: [Dot] = {
        var seed = 7
        func rnd() -> Double { seed = seed * 16807 % 2147483647; return Double(seed) / 2147483647 }
        let colors: [UInt32] = [0x1F9D49, 0x37C46A, 0x6FE59A, 0x27C08F, 0x178238]
        var list: [Dot] = []
        for i in 0..<34 {
            let a: Double = Double(i) * 2.399 + rnd() * 0.5
            let r: Double = 78 + rnd() * 108
            let s: Double = 2 + rnd() * 2.6
            let d: Double = 70 + rnd() * 170
            let kind: Int = i % 6 == 1 ? 1 : (i % 9 == 4 ? 2 : 0)
            list.append(Dot(a: a, r: r, s: s, d: d, kind: kind, color: Color(hex: colors[i % 5])))
        }
        return list
    }()
    private static let rings: [(from: Double, w: Double, max: Double, a: Double)] = [(0, 5, 200, 0.5), (110, 2.4, 192, 0.75), (230, 1.6, 184, 0.6)]

    @State private var ended = false

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: ended)) { ctx in
            let t = ctx.date.timeIntervalSince(start) * 1000
            Canvas { g, size in Self.draw(&g, size, t) }
        }
        .frame(width: Self.size, height: Self.size)
        .frame(width: 1, height: Self.size)     // шире телефона — раскладку не двигает
        .allowsHitTesting(false).accessibilityHidden(true)
        .task { try? await Task.sleep(for: .seconds(1.9)); ended = true }
    }

    private static func out(_ t: Double, _ k: Double) -> Double { 1 - pow(1 - t, k) }
    private static func unit(_ x: Double) -> Double { max(0, min(1, x)) }

    private static func draw(_ g: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        guard t < 1750 else { return }
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        func circle(_ x: Double, _ y: Double, _ r: Double) -> Path { Path(ellipseIn: CGRect(x: c.x + x - r, y: c.y + y - r, width: r * 2, height: r * 2)) }
        let glow = unit(t / 160) * (1 - unit((t - 260) / 620))
        if glow > 0 {
            let r = 70 + 80 * out(unit(t / 700), 3), green = Color(hex: 0x46CD73)
            g.fill(circle(0, 0, r), with: .radialGradient(Gradient(colors: [green.opacity(0.42 * glow), green.opacity(0)]), center: c, startRadius: 10, endRadius: r))
        }
        for x in rings {
            let u = unit((t - x.from) / 1250)
            guard u > 0, u < 1 else { continue }
            let o: Double = unit(u * 9) * pow(1 - u, 1.25) * x.a
            let wide: Double = 34 + (x.max - 34) * out(u, 2.6)
            let p = circle(0, 0, wide)
            g.stroke(p, with: .color(Color(hex: 0x34C468).opacity(o * 0.22)), lineWidth: x.w * 4.5)
            g.stroke(p, with: .color(Color(hex: 0x2BBA5E).opacity(o)), lineWidth: x.w * (1 - u * 0.3))
        }
        for d in dots {
            let u = unit((t - d.d) / 1350)
            guard u > 0, u < 1 else { continue }
            let r: Double = 30 + (d.r - 30) * out(u, 3.2)
            let x: Double = cos(d.a) * r
            let y: Double = sin(d.a) * r + u * u * 10
            let s: Double = d.s * (1 - 0.45 * unit((u - 0.4) / 0.6))
            let o: Double = unit(u * 8) * (1 - unit((u - 0.45) / 0.55))
            switch d.kind {
            case 1:
                var p = Path()
                let q = s * 2.1, m = CGPoint(x: c.x + x, y: c.y + y)
                for i in 0..<4 {
                    let a: Double = Double(i) * Double.pi / 2
                    let b: Double = a + Double.pi / 2
                    let from = CGPoint(x: m.x + cos(a) * q, y: m.y + sin(a) * q)
                    let to = CGPoint(x: m.x + cos(b) * q, y: m.y + sin(b) * q)
                    if i == 0 { p.move(to: from) } else { p.addLine(to: from) }
                    p.addQuadCurve(to: to, control: m)
                }
                g.fill(p, with: .color(d.color.opacity(o)))
            case 2: g.stroke(circle(x, y, s * 1.15), with: .color(d.color.opacity(o)), lineWidth: 1.7)
            default:
                g.fill(circle(x, y, s), with: .color(d.color.opacity(o)))
                g.fill(circle(x - s * 0.3, y - s * 0.35, s * 0.36), with: .color(.white.opacity(0.65 * o)))
            }
        }
    }
}

/// «Не подошло»: от поля расходятся две красные волны.
struct FigureRipples: View {
    let run: Int
    @State private var on = false

    var body: some View {
        ZStack {
            ForEach(0..<2, id: \.self) { i in
                RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(FigFX.crimson, lineWidth: 2)
                    .shadow(color: FigFX.crimson.opacity(0.4), radius: 6)
                    .padding(-3).scaleEffect(x: on ? 1.12 : 1, y: on ? 1.8 : 1).opacity(on ? 0 : i == 0 ? 0.95 : 0.6)
                    .animation(on ? .timingCurve(0.2, 0.6, 0.4, 1, duration: 0.76).delay(Double(i) * 0.13) : nil, value: on)
            }
        }
        .opacity(run > 0 ? 1 : 0)
        .allowsHitTesting(false).accessibilityHidden(true)
        .onChange(of: run) { _, _ in on = false; Task { try? await Task.sleep(for: .milliseconds(20)); on = true } }
    }
}

/// Загрузка в круглой кнопке; full — дуга замыкается (сервер ответил «верно»).
struct FigureSpinner: View {
    let full: Bool
    var color = Color.white

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.28), lineWidth: 2.5)
            TimelineView(.animation(minimumInterval: nil, paused: full || FigFX.calm)) { c in
                Circle().trim(from: 0, to: full ? 1 : 0.32).stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .animation(.easeInOut(duration: 0.36), value: full)
                    .rotationEffect(.degrees(c.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.8) / 0.8 * 360))
            }
        }
        .frame(width: 17, height: 17)
    }
}

/// Зелёный кружок с галочкой на плашке успеха.
struct FigurePop: View {
    @State private var on = false

    var body: some View {
        ZStack {
            Circle().fill(FigFX.okGrad).shadow(color: FigFX.green.opacity(0.4), radius: 5, y: 4)
            AuthCheck().trim(from: 0, to: on ? 1 : 0).stroke(.white, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round)).frame(width: 18, height: 18)
                .animation(.easeInOut(duration: 0.28).delay(0.26), value: on)
        }
        .frame(width: 29, height: 29).scaleEffect(on ? 1 : 0)
        .animation(FigureModel.pop.delay(0.1), value: on)
        .onAppear { on = true }
        .accessibilityHidden(true)
    }
}

/// Галочка линией (сетка 24 × 24).
struct AuthCheck: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let s = r.width / 24
        p.move(to: CGPoint(x: r.minX + 5 * s, y: r.minY + 12.5 * s))
        p.addLine(to: CGPoint(x: r.minX + 9.5 * s, y: r.minY + 17 * s))
        p.addLine(to: CGPoint(x: r.minX + 19 * s, y: r.minY + 7.5 * s))
        return p
    }
}

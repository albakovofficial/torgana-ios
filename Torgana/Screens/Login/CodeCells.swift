import SwiftUI

// Клетки кода и анимация проверки (по видео владельца; на сайте — code.js, те же времена и кривые).

/// Состояние анимации. phase: ряд → шестиугольник (идёт проверка) → линии втягиваются → клетки слетаются →
/// зелёная плитка → галочка. lines — какие диагонали прочерчены, greens — какие клетки уже зелёные.
struct CodeFx {
    enum Phase: Int, Comparable {
        case row, hex, pull, gather, win, tick
        static func < (a: Phase, b: Phase) -> Bool { a.rawValue < b.rawValue }
    }
    var phase: Phase = .row
    var lines = [false, false, false]
    var greens: Set<Int> = []
    var bad = false
}

struct CodeCells: View {
    let code: String
    let focused: Bool
    let fx: CodeFx

    private let gap: CGFloat = 8
    private let green = Color(hex: 0x1E9E52)
    private let glow = Color(hex: 0x4ED17F)

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let cw = (w - gap * 5) / 6
            let c = CGPoint(x: w / 2, y: h / 2)
            let hex = (0..<6).map { (i: Int) -> CGPoint in
                let a = (-120 + 60 * Double(i)) * .pi / 180
                return CGPoint(x: c.x + 62 * CGFloat(cos(a)), y: c.y + 62 * CGFloat(sin(a)))
            }
            ZStack {
                lines(hex, center: c)
                ForEach(0..<6, id: \.self) { i in
                    cell(i, width: cw).scaleEffect(scale(i))
                        .position(position(i, cw: cw, h: h, hex: hex, center: c))
                        .opacity(fx.phase >= .gather ? 0 : 1)
                        .animation(motion(i), value: fx.phase)
                }
                ring(cw: cw, h: h)
                tile.position(c)
            }
            .modifier(Shake(amount: fx.bad ? 1 : 0))
        }
    }

    private func position(_ i: Int, cw: CGFloat, h: CGFloat, hex: [CGPoint], center c: CGPoint) -> CGPoint {
        switch fx.phase {
        case .row: return CGPoint(x: cw / 2 + CGFloat(i) * (cw + gap), y: h / 2)
        case .hex, .pull: return hex[i]
        default:
            let a = (-120 + 60 * Double(i)) * .pi / 180
            return CGPoint(x: c.x + 9 * CGFloat(cos(a)), y: c.y + 9 * CGFloat(sin(a)))
        }
    }

    private func scale(_ i: Int) -> CGFloat { fx.phase == .row ? 1 : fx.phase >= .gather ? 0.42 : 0.8 }

    private func motion(_ i: Int) -> Animation {
        switch fx.phase {
        case .row: return .timingCurve(0.3, 0.8, 0.3, 1, duration: 0.3)
        case .hex: return .spring(response: 0.34, dampingFraction: 0.62).delay(Double(i) * 0.03)
        default: return .timingCurve(0.55, 0, 1, 0.45, duration: 0.26)
        }
    }

    private func cell(_ i: Int, width cw: CGFloat) -> some View {
        let ch = i < code.count ? String(code[code.index(code.startIndex, offsetBy: i)]) : ""
        let on = fx.greens.contains(i)
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        return ZStack {
            if !ch.isEmpty {
                Text(ch).font(.on(26, .heavy)).monospacedDigit()
                    .foregroundStyle(on ? Color.white : fx.bad ? T.danger : T.text)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.16, dampingFraction: 0.6), value: ch)
        .frame(width: fx.phase == .row ? cw : 52, height: fx.phase == .row ? 60 : 52)
        .background(shape.fill(on ? green : fx.bad ? T.dangerSoft : T.card))
        .overlay(shape.strokeBorder(on ? glow : fx.bad ? T.danger : fx.phase == .row ? T.line : T.text.opacity(0.18), lineWidth: 1.5))
        .shadow(color: on ? glow.opacity(0.45) : Color.black.opacity(fx.phase == .row ? 0.04 : 0.12), radius: on ? 10 : 6, y: on ? 0 : 4)
        .animation(.easeOut(duration: 0.25), value: on)
        .animation(.easeOut(duration: 0.2), value: fx.bad)
    }

    /// Рамка фокуса переезжает к клетке, в которую пойдёт следующая цифра.
    private func ring(cw: CGFloat, h: CGFloat) -> some View {
        let i = min(code.count, 5)
        return RoundedRectangle(cornerRadius: 15, style: .continuous)
            .strokeBorder(T.text, lineWidth: 2)
            .frame(width: cw, height: 60)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(T.text.opacity(0.08), lineWidth: 4).padding(-4))
            .position(x: cw / 2 + CGFloat(i) * (cw + gap), y: h / 2)
            .opacity(focused && fx.phase == .row && !fx.bad ? 1 : 0)
            .animation(.timingCurve(0.3, 0.8, 0.3, 1, duration: 0.1), value: i)
            .animation(.easeOut(duration: 0.15), value: focused)
    }

    /// Диагонали через центр: каждая прочерчивается за 0,2 с; на «втягивании» сжимаются в точку.
    private func lines(_ hex: [CGPoint], center c: CGPoint) -> some View {
        ZStack {
            ForEach(0..<3, id: \.self) { i in
                Path { p in p.move(to: hex[i]); p.addLine(to: hex[i + 3]) }
                    .trim(from: 0, to: fx.lines[i] ? 1 : 0)
                    .stroke(glow, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .shadow(color: glow.opacity(0.8), radius: 4)
                    .animation(.linear(duration: 0.2), value: fx.lines[i])
            }
            .scaleEffect(fx.phase >= .pull ? 0.001 : 1, anchor: UnitPoint(x: 0.5, y: 0.5))
            .animation(.timingCurve(0.5, 0, 0.75, 0, duration: 0.2), value: fx.phase)
            Circle().fill(Color(hex: 0xDFFFEA)).frame(width: 8, height: 8).shadow(color: glow, radius: 6)
                .position(c)
                .opacity(fx.lines[0] && fx.phase < .win ? 1 : 0)
                .animation(.easeOut(duration: 0.2).delay(0.25), value: fx.lines[0])
        }
        .opacity(fx.phase >= .win ? 0 : 1)
    }

    /// Зелёная плитка: из наклона и малого размера — ровно; точка в ней становится галочкой, расходится кольцо.
    private var tile: some View {
        let on = fx.phase >= .win, tick = fx.phase >= .tick
        return ZStack {
            RoundedRectangle(cornerRadius: 21, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x3FD47A), green], startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 21, style: .continuous).strokeBorder(.white.opacity(0.35), lineWidth: 1.5))
                .shadow(color: green.opacity(0.4), radius: 14, y: 10)
            Circle().fill(.white).frame(width: 7, height: 7).shadow(color: .white, radius: 4)
                .scaleEffect(tick ? 0.01 : 1).opacity(tick ? 0 : 1)
                .animation(.easeOut(duration: 0.15), value: tick)
            Path { p in p.move(to: CGPoint(x: 5.5, y: 12.5)); p.addLine(to: CGPoint(x: 9.7, y: 16.7)); p.addLine(to: CGPoint(x: 18.5, y: 8)) }
                .trim(from: 0, to: tick ? 1 : 0)
                .stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                .frame(width: 24, height: 24).scaleEffect(34 / 24)
                .animation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.28).delay(0.08), value: tick)
            Halo(on: tick)
        }
        .frame(width: 68, height: 68)
        .rotationEffect(.degrees(on ? 0 : -26))
        .scaleEffect(on ? 1 : 0.4)
        .opacity(on ? 1 : 0)
        .animation(.spring(response: 0.42, dampingFraction: 0.55), value: on)
    }
}

/// Кольцо вокруг плитки расходится и тает (один раз).
private struct Halo: View {
    let on: Bool
    @State private var go = false
    var body: some View {
        RoundedRectangle(cornerRadius: 27, style: .continuous).strokeBorder(Color(hex: 0x4ED17F).opacity(0.55), lineWidth: 1.5)
            .padding(-8)
            .scaleEffect(go ? 1.35 : 0.9).opacity(on ? (go ? 0 : 0.9) : 0)
            .onChange(of: on) { _, v in
                guard v else { return }
                withAnimation(.easeOut(duration: 0.75).delay(0.2)) { go = true }
            }
    }
}

/// Ряд клеток вздрагивает (неверный код): amount 0 → 1 — три затухающих качания.
struct Shake: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 9 * sin(amount * .pi * 6) * (1 - amount), y: 0))
    }
}

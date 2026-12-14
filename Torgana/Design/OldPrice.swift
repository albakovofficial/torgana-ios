import SwiftUI

/// Старая цена, зачёркнутая «от руки» (как на сайте 1.94.0, .price-was .hs): две неровные линии цвета улыбки логотипа
/// рисуются по очереди, когда цена появляется. Сама цена заметнее серого — вторичным цветом текста.
struct OldPrice: View {
    let text: String
    var size: CGFloat = 15
    @State private var drawn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text(text).font(.on(size, .semibold)).foregroundStyle(T.text2)
            .overlay {
                GeometryReader { g in
                    ZStack {
                        StrikeLine(main: true).trim(from: 0, to: drawn ? 1 : 0)
                            .stroke(T.hot, style: StrokeStyle(lineWidth: max(1.6, size * 0.17), lineCap: .round))
                            .animation(.timingCurve(0.6, 0.1, 0.3, 1, duration: 0.45).delay(0.25), value: drawn)
                        StrikeLine(main: false).trim(from: 0, to: drawn ? 1 : 0)
                            .stroke(T.hot.opacity(0.8), style: StrokeStyle(lineWidth: max(1.2, size * 0.11), lineCap: .round))
                            .animation(.timingCurve(0.6, 0.1, 0.3, 1, duration: 0.35).delay(0.6), value: drawn)
                    }
                    .frame(width: g.size.width * 1.14, height: g.size.height * 0.74)
                    .offset(x: -g.size.width * 0.07, y: g.size.height * 0.14)
                }
                .allowsHitTesting(false)
            }
            .onAppear {
                if reduceMotion { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { drawn = true } } else { drawn = true }
            }
            .accessibilityLabel("Было \(text)")
    }
}

/// Линии зачёркивания — те же кривые, что в SVG сайта (сетка 120 × 24).
private struct StrikeLine: Shape {
    let main: Bool

    func path(in r: CGRect) -> Path {
        let sx = r.width / 120, sy = r.height / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * sx, y: r.minY + y * sy) }
        var path = Path()
        if main {
            path.move(to: p(3, 15.5))
            path.addCurve(to: p(46, 9.1), control1: p(16, 12.9), control2: p(30, 10.1))
            path.addCurve(to: p(93, 7.5), control1: p(63, 8), control2: p(79, 9.4))
            path.addCurve(to: p(117, 2.3), control1: p(102.6, 6.2), control2: p(109, 4.4))
        } else {
            path.move(to: p(8, 19.5))
            path.addCurve(to: p(69, 13.2), control1: p(26, 16.2), control2: p(47, 13.4))
            path.addCurve(to: p(115, 9.3), control1: p(84, 13), control2: p(98, 13.6))
        }
        return path
    }
}

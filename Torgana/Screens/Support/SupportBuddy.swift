import SwiftUI

// Собеседник поддержки — облачко с улыбкой (29.12). Контуры — те же, что на сайте (public/assets/js/support-art.js,
// сетка 132 × 122): правите здесь — поправьте и там. Лицо опускается к полю, пока человек пишет.
struct SupportBuddy: View {
    var writing = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ZStack {
            Self.small.fill(LinearGradient(colors: [Color(hex: 0xFF8F84), Color(hex: 0xF4493C)], startPoint: .topLeading, endPoint: .bottomTrailing))
            Self.big.fill(LinearGradient(stops: [.init(color: Color(hex: 0x6B86F5), location: 0), .init(color: Color(hex: 0x2F4FD8), location: 0.55),
                                                 .init(color: Color(hex: 0x2440B4), location: 1)], startPoint: UnitPoint(x: 0.2, y: 0), endPoint: UnitPoint(x: 0.8, y: 1)))
            Self.gloss.stroke(.white.opacity(0.5), style: StrokeStyle(lineWidth: 6, lineCap: .round))
            ZStack {
                Self.eyes.fill(.white)
                Self.smile.stroke(.white, style: StrokeStyle(lineWidth: 7, lineCap: .round))
            }
            .offset(x: writing ? -5 : 0, y: writing ? 7 : 0)
            .animation(still ? nil : .spring(response: 0.3, dampingFraction: 0.6), value: writing)
        }
        .frame(width: 132, height: 122)
        .accessibilityHidden(true)
    }

    private static let small = Path { p in
        p.move(to: CGPoint(x: 104, y: 4))
        p.addCurve(to: CGPoint(x: 129, y: 26), control1: CGPoint(x: 118, y: 4), control2: CGPoint(x: 129, y: 13.5))
        p.addCurve(to: CGPoint(x: 120, y: 43), control1: CGPoint(x: 129, y: 33), control2: CGPoint(x: 125.5, y: 39))
        p.addLine(to: CGPoint(x: 121.5, y: 53))
        p.addCurve(to: CGPoint(x: 118, y: 55.3), control1: CGPoint(x: 121.8, y: 55), control2: CGPoint(x: 119.7, y: 56.4))
        p.addLine(to: CGPoint(x: 108, y: 48.5))
        p.addCurve(to: CGPoint(x: 79, y: 26), control1: CGPoint(x: 93.5, y: 49.5), control2: CGPoint(x: 79, y: 41))
        p.addCurve(to: CGPoint(x: 104, y: 4), control1: CGPoint(x: 79, y: 13.5), control2: CGPoint(x: 90, y: 4))
        p.closeSubpath()
    }
    private static let big = Path { p in
        p.move(to: CGPoint(x: 60, y: 14))
        p.addCurve(to: CGPoint(x: 116, y: 61), control1: CGPoint(x: 93, y: 14), control2: CGPoint(x: 116, y: 34))
        p.addCurve(to: CGPoint(x: 60, y: 108), control1: CGPoint(x: 116, y: 88), control2: CGPoint(x: 93, y: 108))
        p.addCurve(to: CGPoint(x: 43.3, y: 106), control1: CGPoint(x: 54, y: 108), control2: CGPoint(x: 48.5, y: 107.3))
        p.addLine(to: CGPoint(x: 21, y: 118.5))
        p.addCurve(to: CGPoint(x: 15.4, y: 114.2), control1: CGPoint(x: 18, y: 120.2), control2: CGPoint(x: 14.5, y: 117.5))
        p.addLine(to: CGPoint(x: 19.7, y: 97.7))
        p.addCurve(to: CGPoint(x: 4, y: 61), control1: CGPoint(x: 9.5, y: 89), control2: CGPoint(x: 4, y: 76))
        p.addCurve(to: CGPoint(x: 60, y: 14), control1: CGPoint(x: 4, y: 34), control2: CGPoint(x: 27, y: 14))
        p.closeSubpath()
    }
    private static let gloss = Path { p in
        p.move(to: CGPoint(x: 24, y: 38))
        p.addCurve(to: CGPoint(x: 59, y: 22.5), control1: CGPoint(x: 32, y: 27.5), control2: CGPoint(x: 45, y: 22.5))
    }
    private static let smile = Path { p in
        p.move(to: CGPoint(x: 40, y: 74))
        p.addCurve(to: CGPoint(x: 60, y: 87), control1: CGPoint(x: 44.5, y: 83), control2: CGPoint(x: 52, y: 87))
        p.addCurve(to: CGPoint(x: 80, y: 74), control1: CGPoint(x: 68, y: 87), control2: CGPoint(x: 75.5, y: 83))
    }
    private static let eyes = Path { p in
        p.addEllipse(in: CGRect(x: 37, y: 48, width: 12, height: 16))
        p.addEllipse(in: CGRect(x: 71, y: 48, width: 12, height: 16))
    }
}

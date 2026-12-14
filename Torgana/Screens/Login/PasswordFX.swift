import SwiftUI

// Пароль точками с линией под полем (холст «Торгана — меню и код из письма», версия 3; на сайте — authfx.js pwField).
// Неверный: линия краснеет и наклоняется, точки падают на неё и скатываются вправо, поле очищается.
// Верный: точки справа налево собираются в одну зелёную и становятся галочкой.
struct PasswordFX: View {
    enum Phase: Equatable { case idle, drop, slide, won, ok }

    let placeholder: String
    @Binding var text: String
    var phase: Phase
    var bad = false
    var content: UITextContentType = .password
    @State private var shown = false
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let tilt = 7.0
    private var slope: CGFloat { CGFloat(tan(tilt * .pi / 180)) }
    private var masked: Bool { !shown || phase != .idle }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            ZStack(alignment: .topLeading) {
                HStack(spacing: 12) {
                    Image(systemName: "lock").font(.system(size: 17)).foregroundStyle(focused ? T.accent : T.faint).frame(width: 22)
                    Group {
                        if masked { SecureField(placeholder, text: $text).foregroundStyle(.clear) } else { TextField(placeholder, text: $text).foregroundStyle(T.text) }
                    }
                    .focused($focused)
                    .textContentType(content)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.on(16.5))
                    .tint(T.accent)
                    .disabled(phase != .idle)
                    Button { shown.toggle() } label: {
                        Image(systemName: shown ? "eye.slash" : "eye").font(.system(size: 16)).foregroundStyle(T.faint)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(shown ? "Скрыть пароль" : "Показать пароль")
                }
                .padding(.horizontal, 16).frame(height: 56)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(focused ? T.card : T.surface))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(focused ? T.accent : .clear, lineWidth: 1.5))

                if masked { dots(w) }

                Circle().fill(T.good)
                    .overlay(Image(systemName: "checkmark").font(.system(size: 15, weight: .heavy)).foregroundStyle(.white))
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(T.good.opacity(0.18)).frame(width: 44, height: 44))
                    .scaleEffect(phase == .ok ? 1 : 0.2)
                    .opacity(phase == .ok ? 1 : 0)
                    .animation(.spring(response: 0.45, dampingFraction: 0.6), value: phase)
                    .position(x: w / 2, y: 28)
                    .allowsHitTesting(false)

                Capsule().fill(lineColor)
                    .frame(width: w - 12, height: 2)
                    .shadow(color: lineColor.opacity(bad || phase != .idle ? 0.6 : 0), radius: 5)
                    .rotationEffect(.degrees(phase == .drop || phase == .slide ? tilt : 0), anchor: .leading)
                    .animation(.spring(response: phase == .idle ? 0.6 : 0.3, dampingFraction: 0.55), value: phase)
                    .offset(x: 6, y: 55)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
        }
        .frame(height: 58)
        .animation(.easeOut(duration: 0.15), value: focused)
    }

    private var lineColor: Color {
        switch phase {
        case .drop, .slide: T.danger
        case .won, .ok: T.good
        case .idle: bad ? T.danger : T.line
        }
    }

    private func dots(_ w: CGFloat) -> some View {
        let n = min(text.count, 22)
        return ZStack(alignment: .topLeading) {
            ForEach(0..<n, id: \.self) { i in
                let x0 = 50 + CGFloat(i) * 13
                let pos: CGPoint = {
                    switch phase {
                    case .idle: CGPoint(x: x0, y: 24)
                    case .drop: CGPoint(x: x0, y: 55 + x0 * slope - 9)
                    case .slide: CGPoint(x: w + 24, y: 55 + (w + 24) * slope - 9)
                    case .won, .ok: CGPoint(x: w / 2 - 4, y: 24)
                    }
                }()
                let back = Double(n - 1 - i)
                let anim: Animation? = reduceMotion ? nil : {
                    switch phase {
                    case .drop: .timingCurve(0.5, 0, 0.9, 0.5, duration: 0.24).delay(Double(i) * 0.012)
                    case .slide: .timingCurve(0.55, 0, 0.85, 0.45, duration: 0.75).delay(back * 0.022)
                    case .won, .ok: .timingCurve(0.2, 0.9, 0.25, 1, duration: 0.5).delay(back * 0.018)
                    case .idle: nil
                    }
                }()
                Circle()
                    .fill(phase == .won || phase == .ok ? T.good : T.text)
                    .frame(width: 8, height: 8)
                    .shadow(color: phase == .won ? T.good : .clear, radius: 5)
                    .offset(x: pos.x, y: pos.y)
                    .opacity(phase == .slide || phase == .ok ? 0 : 1)
                    .animation(anim, value: phase)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

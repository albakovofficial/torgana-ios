import SwiftUI

// Поле пароля по видео владельца (14 декабря, сверено кадр в кадр; на сайте — public/assets/js/pwfield.js).
// Точки вместо букв, только что набранный символ мелькает буквой. Линия под полем: при регистрации — надёжность
// (слабый: красная дуга, надёжный: зелёная прямая). Неверный пароль: линия вспыхивает и наклоняется, точки падают
// на неё и скатываются вправо, у края собираются и тают. Верный: точки волной, зеленеют, слетаются в одну —
// она раскрывается в зелёный круг с галочкой и кольцом.
struct PasswordFX: View {
    enum Phase: Equatable { case idle, flash, tilt, drop, roll, wave, gather, dot, ok }

    let placeholder: String
    @Binding var text: String
    var phase: Phase
    var bad = false
    var register = false
    var content: UITextContentType = .password
    @State private var shown = false
    @State private var reveal = false
    @State private var revealTask: Task<Void, Never>?
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let h: CGFloat = 50
    private var masked: Bool { !shown || phase != .idle }
    private var won: Bool { [.wave, .gather, .dot, .ok].contains(phase) }

    /// Уровень надёжности: 0 — пусто, 1 — не проходит правило, 2 — средний, 3 — надёжный (как на сайте).
    static func level(_ pw: String) -> Int { pw.isEmpty ? 0 : PasswordRule.problem(pw) != nil ? 1 : pw.count < 12 ? 2 : 3 }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            ZStack(alignment: .topLeading) {
                field
                if masked { dots(w) }
                line(w)
                check.position(x: w / 2, y: h / 2)
            }
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
        }
        .frame(height: h + 2)
        .animation(.easeOut(duration: 0.15), value: focused)
        .onChange(of: text) { old, new in
            guard new.count > old.count, !reduceMotion else { reveal = false; return }
            reveal = true
            revealTask?.cancel()
            revealTask = Task { try? await Task.sleep(for: .milliseconds(420)); if !Task.isCancelled { reveal = false } }
        }
    }

    private var field: some View {
        HStack(spacing: 10) {
            Group {
                if masked { SecureField(placeholder, text: $text).foregroundStyle(.clear) } else { TextField(placeholder, text: $text).foregroundStyle(T.text) }
            }
            .focused($focused)
            .textContentType(content)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .font(.on(16.5))
            .tint(T.hot)
            .disabled(phase != .idle)
            Button { shown.toggle() } label: {
                Image(systemName: shown ? "eye.slash" : "eye").font(.system(size: 16)).foregroundStyle(T.faint)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(shown ? "Скрыть пароль" : "Показать пароль")
        }
        .padding(.leading, 16).padding(.trailing, 14).frame(height: h)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(T.surface))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(focused ? T.accent.opacity(0.55) : .clear, lineWidth: 1.5))
        .shadow(color: focused ? T.accent.opacity(0.14) : .clear, radius: 6)
    }

    // MARK: Линия

    private func line(_ w: CGFloat) -> some View {
        let lv = Self.level(text)
        let sag: CGFloat = phase == .idle && register ? [0, 7, 3, 0][lv] : 0
        let tilt: CGFloat = switch phase {
        case .tilt: w * CGFloat(tan(11 * Double.pi / 180))
        case .drop, .roll: w * CGFloat(tan(4 * Double.pi / 180))
        default: 0
        }
        let (color, glow) = lineColor(lv)
        let anim: Animation = switch phase {
        case .flash: .linear(duration: 0.07)
        case .tilt: .easeInOut(duration: 0.15)
        case .drop: .easeInOut(duration: 0.52)
        default: .easeInOut(duration: 0.42)
        }
        return PwLine(sag: sag, tilt: tilt)
            .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            .shadow(color: color.opacity(glow ? 0.55 : 0), radius: 4)
            .frame(width: w, height: 1)
            .offset(y: h)
            .animation(anim, value: phase)
            .animation(.easeInOut(duration: 0.42), value: lv)
            .animation(.easeOut(duration: 0.3), value: bad)
            .allowsHitTesting(false)
    }

    private func lineColor(_ lv: Int) -> (Color, Bool) {
        if phase == .flash { return (T.text, true) }
        if won { return (T.good, true) }
        if phase == .tilt || phase == .drop || phase == .roll || bad { return (T.danger, true) }
        guard register else { return (T.faint.opacity(0.6), false) }
        switch lv {
        case 1: return (T.danger, true)
        case 2: return (Color(hex: 0xD97706), false)
        case 3: return (T.good, true)
        default: return (T.faint.opacity(0.6), false)
        }
    }

    // MARK: Точки

    private func dotPosition(_ i: Int, of n: Int, width w: CGFloat) -> CGPoint {
        let slope = CGFloat(tan(4 * Double.pi / 180))
        let x0 = 20 + CGFloat(i) * 13
        let k = n - 1 - i
        switch phase {
        case .idle, .flash, .tilt: return CGPoint(x: x0, y: h / 2)
        case .drop: return CGPoint(x: x0, y: h + x0 * slope - 4)
        case .roll:
            let x1 = w - 14 - CGFloat(min(k, 3)) * 7
            return CGPoint(x: x1, y: h + x1 * slope - 4 - (k > 3 ? 6 : 0))
        case .wave: return CGPoint(x: x0, y: h / 2 - 6)
        case .gather, .dot, .ok: return CGPoint(x: w / 2, y: h / 2)
        }
    }

    private func dotMotion(_ i: Int, of n: Int) -> Animation? {
        guard !reduceMotion else { return nil }
        let k = Double(n - 1 - i)
        switch phase {
        case .drop: return .timingCurve(0.5, 0, 0.9, 0.5, duration: 0.2).delay(Double(i) * 0.008)
        case .roll: return .timingCurve(0.55, 0, 0.7, 0.3, duration: 0.86 + k * 0.03).delay(k * 0.014)
        case .wave: return .easeInOut(duration: 0.16).delay(Double(i) * 0.022)
        case .gather: return .timingCurve(0.5, 0, 0.3, 1, duration: 0.36).delay(Double(i) * 0.016)
        default: return nil
        }
    }

    private func dots(_ w: CGFloat) -> some View {
        let n = min(text.count, 24)
        let last = text.last.map(String.init) ?? ""
        return ZStack(alignment: .topLeading) {
            ForEach(0..<n, id: \.self) { i in
                let fade: Animation = phase == .roll ? .easeOut(duration: 0.25).delay(1.08 + Double(n - 1 - i) * 0.01) : .easeOut(duration: 0.15)
                Group {
                    if reveal && i == n - 1 && phase == .idle {
                        Text(last).font(.on(16)).foregroundStyle(T.muted).fixedSize()
                    } else {
                        Circle().fill(won && phase != .wave ? T.good : T.text).frame(width: 8, height: 8)
                            .shadow(color: phase == .gather ? T.good : .clear, radius: 5)
                    }
                }
                .opacity(phase == .roll || phase == .dot || phase == .ok ? 0 : 1)
                .animation(fade, value: phase)
                .position(dotPosition(i, of: n, width: w))
                .animation(dotMotion(i, of: n), value: phase)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Галочка

    private var check: some View {
        let on = phase == .dot || phase == .ok
        return ZStack {
            Circle().strokeBorder(T.good.opacity(0.45), lineWidth: 2).frame(width: 46, height: 46)
                .scaleEffect(phase == .ok ? 1.5 : 0.85).opacity(phase == .ok ? 0 : (on ? 0.9 : 0))
                .animation(.easeOut(duration: 0.7).delay(0.1), value: phase)
            Circle().fill(T.good).frame(width: 32, height: 32).shadow(color: T.good.opacity(0.7), radius: 7)
            Path { p in p.move(to: CGPoint(x: 6, y: 12.5)); p.addLine(to: CGPoint(x: 10, y: 16.5)); p.addLine(to: CGPoint(x: 18, y: 8)) }
                .trim(from: 0, to: phase == .ok ? 1 : 0)
                .stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                .frame(width: 24, height: 24).scaleEffect(20 / 24)
                .animation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.25).delay(0.12), value: phase)
        }
        .scaleEffect(phase == .ok ? 1 : on ? 0.42 : 0.2)
        .opacity(on ? 1 : 0)
        .animation(.spring(response: 0.4, dampingFraction: 0.55), value: phase)
        .allowsHitTesting(false)
    }
}

/// Линия под полем: провисание (sag) и наклон (tilt — насколько опущен правый конец), обе анимируются.
private struct PwLine: Shape {
    var sag: CGFloat
    var tilt: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(sag, tilt) }
        set { sag = newValue.first; tilt = newValue.second }
    }

    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: 2, y: 0))
            p.addQuadCurve(to: CGPoint(x: r.width - 2, y: tilt), control: CGPoint(x: r.width / 2, y: sag * 2 + tilt / 2))
        }
    }
}

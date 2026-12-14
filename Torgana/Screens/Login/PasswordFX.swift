import SwiftUI

// Поле пароля по видео владельца (14 декабря; на сайте — public/assets/js/pwfield.js).
// Точки вместо букв (свой курсор после точек — системный стоял бы не там), только что набранный символ мелькает
// буквой. Линия под полем: при регистрации — надёжность (слабый: красная дуга, надёжный: зелёная прямая).
// Неверный пароль: линия вспыхивает и наклоняется, точки краснеют, падают и скатываются вправо — расчёт по времени
// (PasswordFall), без рывков. Верный: точки волной зеленеют, слетаются в одну — она раскрывается в круг с галочкой.
struct PasswordFX: View {
    enum Phase: Equatable { case idle, fail, wave, gather, dot, ok }

    let placeholder: String
    @Binding var text: String
    var phase: Phase
    var bad = false
    var register = false
    var content: UITextContentType = .password
    /// 1.4 (вариант 1 владельца, 14.12): подпись внутри поля и значок слева — как у остальных полей входа.
    var label: String? = nil
    var icon: String? = nil
    @State private var shown = false
    @State private var reveal = false
    @State private var revealTask: Task<Void, Never>?
    @State private var failStart = Date.distantPast
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var h: CGFloat { label == nil ? 50 : 58 }
    /// Сдвиг точек вправо — место под значок; высота строки ввода — под подписью.
    private var dx: CGFloat { icon == nil ? 0 : 31 }
    private var dotY: CGFloat { label == nil ? h / 2 : 38 }
    private var masked: Bool { !shown || phase != .idle }
    private var won: Bool { [.wave, .gather, .dot, .ok].contains(phase) }

    /// Уровень надёжности: 0 — пусто, 1 — не проходит правило, 2 — средний, 3 — надёжный (как на сайте).
    static func level(_ pw: String) -> Int { pw.isEmpty ? 0 : PasswordRule.problem(pw) != nil ? 1 : pw.count < 12 ? 2 : 3 }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            ZStack(alignment: .topLeading) {
                field
                if phase == .fail && !reduceMotion {
                    TimelineView(.animation) { ctx in
                        let t = ctx.date.timeIntervalSince(failStart)
                        failLayer(w, t: t)
                    }
                } else {
                    if masked { dots(w) }
                    line(w)
                }
                check.position(x: w / 2, y: h / 2)
            }
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
        }
        .frame(height: h + 2)
        .animation(.easeOut(duration: 0.15), value: focused)
        .onChange(of: phase) { _, p in if p == .fail { failStart = .now } }
        .onChange(of: text) { old, new in
            guard new.count > old.count, !reduceMotion, phase == .idle else { reveal = false; return }
            reveal = true
            revealTask?.cancel()
            revealTask = Task { try? await Task.sleep(for: .milliseconds(450)); if !Task.isCancelled { reveal = false } }
        }
    }

    private var field: some View {
        HStack(spacing: 10) {
            if let icon { Image(systemName: icon).font(.system(size: 17)).foregroundStyle(focused ? T.accent : T.faint).frame(width: 22) }
            VStack(alignment: .leading, spacing: 1) {
                if let label { Text(label).font(.on(11.5, .semibold)).foregroundStyle(T.muted) }
                input
            }
            Button { shown.toggle() } label: {
                Image(systemName: shown ? "eye.slash" : "eye").font(.system(size: 16)).foregroundStyle(T.faint)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(shown ? "Скрыть пароль" : "Показать пароль")
        }
        .padding(.leading, icon == nil ? 16 : 13).padding(.trailing, 14).padding(.top, label == nil ? 0 : 4).frame(height: h)
        .background(RoundedRectangle(cornerRadius: label == nil ? 13 : 16, style: .continuous).fill(label != nil && focused ? T.card : T.surface))
        .overlay(RoundedRectangle(cornerRadius: label == nil ? 13 : 16, style: .continuous)
            .strokeBorder(focused ? T.accent.opacity(label == nil ? 0.55 : 1) : .clear, lineWidth: 1.5))
    }

    private var input: some View {
            Group {
                if masked { SecureField(placeholder, text: $text).foregroundStyle(.clear).tint(.clear) }
                else { TextField(placeholder, text: $text).foregroundStyle(T.text).tint(T.hot) }
            }
            .focused($focused)
            .textContentType(content)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .font(.on(16.5))
            .disabled(phase != .idle)
    }

    // MARK: Падение (неверный пароль) — кадр по времени t

    private func failLayer(_ w: CGFloat, t: Double) -> some View {
        let n = min(text.count, 24)
        let model = PasswordFall(width: w, count: n, fieldHalf: h - dotY)
        let flash = PasswordFall.flash(t)
        let tilt = w * CGFloat(tan(PasswordFall.tilt(t) * .pi / 180))
        return ZStack(alignment: .topLeading) {
            PwLine(sag: 0, tilt: tilt)
                .stroke(flash ? T.text : T.danger, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .shadow(color: (flash ? T.text : T.danger).opacity(0.5), radius: 4)
                .frame(width: w, height: 1)
                .offset(y: h)
            ForEach(0..<n, id: \.self) { i in
                let p = model.dot(i, x0: PasswordFall.x0(i) + dx, at: t)
                Circle().fill(flash ? T.text : T.danger).frame(width: 8, height: 8)
                    .position(x: p.x, y: h + p.y)
                    .opacity(p.opacity)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Линия в покое и при успехе

    private func line(_ w: CGFloat) -> some View {
        let lv = Self.level(text)
        let sag: CGFloat = phase == .idle && register ? [0, 7, 3, 0][lv] : 0
        let (color, glow) = lineColor(lv)
        // 1.3 (решение владельца 14.12): серой линии в покое нет — видна, только когда что-то говорит
        // (надёжность пароля при регистрации, неверный пароль, успех).
        let shown = won || bad || phase == .fail || (register && lv > 0)
        return PwLine(sag: sag, tilt: 0)
            .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            .shadow(color: color.opacity(glow ? 0.55 : 0), radius: 4)
            .opacity(shown ? 1 : 0)
            .frame(width: w, height: 1)
            .offset(y: h)
            .animation(.easeInOut(duration: 0.42), value: lv)
            .animation(.easeOut(duration: 0.3), value: bad)
            .animation(.easeOut(duration: 0.3), value: phase)
            .allowsHitTesting(false)
    }

    private func lineColor(_ lv: Int) -> (Color, Bool) {
        if won { return (T.good, true) }
        if bad || phase == .fail { return (T.danger, true) }
        guard register else { return (T.faint.opacity(0.6), false) }
        switch lv {
        case 1: return (T.danger, true)
        case 2: return (Color(hex: 0xD97706), false)
        case 3: return (T.good, true)
        default: return (T.faint.opacity(0.6), false)
        }
    }

    // MARK: Точки в покое и при успехе

    private func dotPosition(_ i: Int, width w: CGFloat) -> CGPoint {
        switch phase {
        case .wave: CGPoint(x: PasswordFall.x0(i) + dx, y: dotY - 6)
        case .gather, .dot, .ok: CGPoint(x: w / 2, y: h / 2)
        default: CGPoint(x: PasswordFall.x0(i) + dx, y: dotY)
        }
    }

    private func dotMotion(_ i: Int) -> Animation? {
        guard !reduceMotion else { return nil }
        switch phase {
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
                ZStack {
                    if reveal && i == n - 1 && phase == .idle {
                        Text(last).font(.on(17, .semibold)).foregroundStyle(T.text).fixedSize()
                            .transition(.opacity)
                    } else {
                        Circle().fill(won && phase != .wave ? T.good : T.text).frame(width: 8, height: 8)
                            .shadow(color: phase == .gather ? T.good : .clear, radius: 5)
                            .transition(.opacity)
                    }
                }
                .animation(.easeOut(duration: 0.12), value: reveal)
                .opacity(phase == .dot || phase == .ok ? 0 : 1)
                .animation(.easeOut(duration: 0.15), value: phase)
                .position(dotPosition(i, width: w))
                .animation(dotMotion(i), value: phase)
            }
            // Свой курсор сразу после последней точки — мигает, пока поле в фокусе.
            if focused && phase == .idle && !shown {
                Caret().frame(width: 2, height: 20)
                    .position(x: (n == 0 ? 17 : PasswordFall.x0(n - 1) + (reveal ? 10 : 8)) + dx, y: dotY)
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
            Circle().fill(T.good).frame(width: 32, height: 32)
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

/// Мигающий курсор.
private struct Caret: View {
    @State private var on = true
    var body: some View {
        RoundedRectangle(cornerRadius: 1).fill(T.hot).opacity(on ? 1 : 0)
            .onAppear { withAnimation(.easeInOut(duration: 0.5).repeatForever()) { on = false } }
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

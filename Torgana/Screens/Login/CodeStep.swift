import SwiftUI

// MARK: - Код из письма

/// Код из письма: шесть клеток, «Отправить ещё раз» через минуту. Вход и регистрация — код из /api/auth/code/resend;
/// подтверждение почты из настроек — resend: /api/me/verify, без «Изменить почту».
struct CodeStep: View {
    let email: String
    let back: () -> Void
    let done: () async -> Void
    var resendCode: (() async throws -> Void)? = nil
    var canChange = true
    @EnvironmentObject private var app: AppState
    @State private var code = ""
    @State private var busy = false
    @State private var wait = 60
    @State private var fx: Fx = .row          // анимация проверки (холст «Торгана — меню и код из письма», версия 3)
    @State private var bad = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    init(email: String, back: @escaping () -> Void, done: @escaping () async -> Void,
         resendCode: (() async throws -> Void)? = nil, canChange: Bool = true) {
        self.email = email
        self.back = back
        self.done = done
        self.resendCode = resendCode
        self.canChange = canChange
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackButton(action: back)
                Image(systemName: "envelope").font(.system(size: 28, weight: .medium)).foregroundStyle(T.accent)
                    .frame(width: 64, height: 64).background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.accentSoft))
                    .padding(.top, 28)
                Text("Подтвердите почту").font(.on(30, .heavy)).foregroundStyle(T.text).padding(.top, 18)
                (Text("Отправили код на ").foregroundStyle(T.muted) + Text(email).foregroundStyle(T.text).fontWeight(.bold))
                    .font(.on(15)).padding(.top, 8)
                ZStack {
                    TextField("", text: $code)
                        .keyboardType(.numberPad).textContentType(.oneTimeCode)
                        .focused($focused).opacity(0.02)
                        .onChange(of: code) { _, v in
                            let d = String(v.filter(\.isNumber).prefix(6))
                            if d != v { code = d }
                            if bad && !d.isEmpty { bad = false }
                            if d.count == 6 { Task { await submit() } }
                        }
                    cells
                        .allowsHitTesting(false)
                }
                .contentShape(Rectangle())
                .onTapGesture { focused = true }
                .padding(.top, 26)
                Group {
                    if wait > 0 {
                        (Text("Отправить ещё раз через ").foregroundStyle(T.muted) + Text(String(format: "0:%02d", wait)).foregroundStyle(T.text).fontWeight(.bold))
                    } else {
                        Text("Отправить код ещё раз").foregroundStyle(T.accent).fontWeight(.semibold)
                    }
                }
                .font(.on(14.5)).padding(.top, 18)
                .onTapGesture { if wait == 0 { Task { await resend() } } }
                if canChange {
                    Button("Изменить почту", action: back).font(.on(14.5, .semibold)).foregroundStyle(T.accent).padding(.top, 12)
                }
                Text("Письма нет? Проверьте папку «Спам» — код приходит в течение минуты.")
                    .font(.on(13)).foregroundStyle(T.muted).padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.surface))
                    .padding(.top, 28)
            }
            .padding(.horizontal, 22).padding(.top, 12)
        }
        .background(T.bg.ignoresSafeArea())
        .onAppear { focused = true }
        .onReceive(tick) { _ in if wait > 0 { wait -= 1 } }
    }

    // Цифры собираются в шестиугольник (пока идёт проверка) → линии через центр → схлопываются в точку →
    // зелёная плашка с галочкой. Неверный код — цифры возвращаются в ряд красными, ряд вздрагивает.
    private func submit() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        bad = false
        let slow = !reduceMotion
        if slow { withAnimation(.timingCurve(0.2, 0.9, 0.25, 1, duration: 0.62)) { fx = .round } }
        let started = Date()
        var failure: Error?
        do { _ = try await API.shared.post("/api/auth/code", ["email": email, "code": code], as: JSONValue.self) } catch { failure = error }
        if slow, Date().timeIntervalSince(started) < 0.7 { try? await Task.sleep(for: .seconds(0.7 - Date().timeIntervalSince(started))) }
        if let failure {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { fx = .row; bad = true }
            Haptic.impact(.medium)
            app.fail(failure, "Неверный код")
            code = ""
            return
        }
        if slow {
            withAnimation(.easeInOut(duration: 0.45)) { fx = .link }
            try? await Task.sleep(for: .milliseconds(600))
            withAnimation(.timingCurve(0.5, 0, 0.75, 0, duration: 0.42)) { fx = .collapse }
            try? await Task.sleep(for: .milliseconds(380))
            withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) { fx = .win }
            Haptic.success()
            try? await Task.sleep(for: .milliseconds(850))
        }
        await done()
    }

    private func resend() async {
        do {
            if let resendCode { try await resendCode() }
            else { _ = try await API.shared.post("/api/auth/code/resend", ["email": email], as: JSONValue.self) }
            wait = 60
            app.show("Отправили новый код")
        } catch { app.fail(error) }
    }

    enum Fx { case row, round, link, collapse, win }

    /// Шесть клеток: в ряд — для ввода, в шестиугольник — пока проверяем, затем точка и зелёная плашка.
    private var cells: some View {
        GeometryReader { g in
            cellsLayer(width: g.size.width)
        }
        .frame(height: fx == .row ? 60 : 170)
        .modifier(Shake(amount: bad ? 1 : 0))
    }

    private func hexPoints(_ center: CGPoint) -> [CGPoint] {
        (0..<6).map { (i: Int) -> CGPoint in
            let a: Double = (-90 + 60 * Double(i)) * Double.pi / 180
            return CGPoint(x: center.x + 62 * CGFloat(cos(a)), y: center.y + 62 * CGFloat(sin(a)))
        }
    }

    private func cellsLayer(width w: CGFloat) -> some View {
        let h: CGFloat = fx == .row ? 60 : 170
        let cw: CGFloat = (w - 40) / 6
        let center = CGPoint(x: w / 2, y: h / 2)
        let hex = hexPoints(center)
        let gone = fx == .collapse || fx == .win
        let round = fx == .round || fx == .link
        return ZStack {
            Path { p in for i in 0..<3 { p.move(to: hex[i]); p.addLine(to: hex[i + 3]) } }
                .trim(from: 0, to: fx == .link ? 1 : 0)
                .stroke(T.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .opacity(fx == .link ? 1 : 0)
            ForEach(0..<6, id: \.self) { (i: Int) in
                let row = CGPoint(x: cw / 2 + CGFloat(i) * (cw + 8), y: h / 2)
                cell(i, width: cw, round: round, gone: gone)
                    .position(gone ? center : (round ? hex[i] : row))
            }
            winTile.position(center)
        }
        .frame(width: w, height: h)
    }

    private func cell(_ i: Int, width cw: CGFloat, round: Bool, gone: Bool) -> some View {
        let ch: String = i < code.count ? String(code[code.index(code.startIndex, offsetBy: i)]) : ""
        let cur: Bool = focused && fx == .row && i == min(code.count, 5)
        let fg: Color = round ? T.accent : (bad ? T.danger : T.text)
        let fill: Color = round ? T.accent.opacity(0.12) : (bad ? T.danger.opacity(0.08) : (cur ? T.card : T.surface))
        let stroke: Color = round ? T.accent : (bad ? T.danger : (cur ? T.accent : Color.clear))
        let side: CGFloat = round ? 46 : (gone ? 10 : 60)
        let shape = RoundedRectangle(cornerRadius: round ? 23 : 14, style: .continuous)
        return Text(ch)
            .font(.on(round ? 20 : 26, .bold))
            .foregroundStyle(fg)
            .frame(width: round ? 46 : (gone ? 10 : cw), height: side)
            .background(shape.fill(fill))
            .overlay(shape.strokeBorder(stroke, lineWidth: 2))
            .rotation3DEffect(.degrees(round ? 360 : 0), axis: (x: 0, y: 1, z: 0))
            .opacity(gone ? 0 : 1)
    }

    private var winTile: some View {
        let on = fx == .win
        return RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.good)
            .overlay(Image(systemName: "checkmark").font(.system(size: 30, weight: .heavy)).foregroundStyle(.white))
            .frame(width: 68, height: 68)
            .shadow(color: T.good.opacity(0.35), radius: 14, y: 10)
            .rotation3DEffect(.degrees(on ? 0 : 180), axis: (x: 0, y: 1, z: 0))
            .scaleEffect(on ? 1 : 0.15)
            .opacity(on ? 1 : 0)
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

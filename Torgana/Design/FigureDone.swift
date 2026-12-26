import SwiftUI

// Концовка обычной страницы (26.12, макет владельца «Торгана: вид в приложении»; на сайте — figdone.js): кнопка сжимается
// в круг с загрузкой и галочкой, затем — фигура и «Отправили на проверку». Публикация, отзыв, проверка ИП, экран VPN.
// Вход и пароли — Screens/Login/FigureCard.swift.

/// Кнопка, которая сжимается в круг. Ждать нечего лишнего: как только ответ пришёл — галочка.
struct SendButton: View {
    enum Phase { case idle, busy, ok }
    let title: String
    let phase: Phase
    var kind: TButton.Kind = .accent
    var height: CGFloat = 52
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        GeometryReader { g in
            Button(action: action) {
                ZStack {
                    Capsule().fill(kind == .dark ? T.ink : T.accentFill).shadow(color: T.shDark, radius: 7, y: 5)
                    Capsule().fill(FigFX.okGrad).shadow(color: FigFX.green.opacity(0.34), radius: 9, y: 8).opacity(phase == .ok ? 1 : 0)
                    Text(title).font(.on(16, .semibold)).fixedSize().frame(width: 1).opacity(phase == .idle ? 1 : 0)
                    if phase == .busy { FigureSpinner(full: false, color: kind == .dark ? T.onInk : .white).transition(.opacity) }
                    AuthCheck().trim(from: 0, to: phase == .ok ? 1 : 0).stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)).frame(width: 26, height: 26)
                        .animation(.easeInOut(duration: 0.24), value: phase)
                }
                .foregroundStyle(kind == .dark ? T.onInk : .white)
                .frame(width: phase == .idle ? g.size.width : height, height: height)
                .scaleEffect(phase == .ok ? 1.06 : 1)
                .contentShape(Capsule())
            }
            .buttonStyle(FigurePress())
            .frame(width: g.size.width)
            .opacity(enabled || phase != .idle ? 1 : 0.5)
        }
        .frame(height: height)
        .animation(.spring(response: 0.5, dampingFraction: 0.86), value: phase)
        .allowsHitTesting(phase == .idle)
        .accessibilityLabel(phase == .idle ? title : "Минутку…")
    }

    /// Отправить: круг виден хотя бы 0,42 с (кнопка успевает сжаться), галочка — 0,42 с. Ошибка — кнопка возвращается.
    @MainActor static func run(_ phase: Binding<Phase>, _ work: () async throws -> Void) async throws {
        phase.wrappedValue = .busy
        let from = Date()
        do {
            try await work()
            let left = 0.42 - Date().timeIntervalSince(from)
            if left > 0 { try? await Task.sleep(for: .seconds(left)) }
            phase.wrappedValue = .ok
            Haptic.success()
            try? await Task.sleep(for: .seconds(0.42))
        } catch {
            phase.wrappedValue = .idle
            throw error
        }
    }
}

/// Фигура, заголовок, пояснение и кнопки. photo — сначала фото объявления, оно переворачивается в зелёную плитку с галочкой.
struct FigureDoneView: View {
    let fig: Fig
    var photo: Image?
    let title: String
    let sub: String
    let buttons: [(title: String, action: () -> Void)]

    @State private var on = false
    @State private var turn = 0.0
    @State private var flipped = false
    @State private var green = false
    @State private var check: CGFloat = 0
    @State private var cheer: CGFloat = 0
    @State private var burstAt: Date?
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                if let burstAt { FigureBurst(start: burstAt).offset(y: -184) }
                Ellipse().fill(fig == .star ? Color(hex: 0xF6B21B, alpha: 0.55) : green ? FigFX.green.opacity(0.52) : Color(hex: 0x2A47C9, alpha: photo != nil && !flipped ? 0 : 0.5))
                    .frame(width: 62, height: 15).blur(radius: 8).padding(.top, 94)
                ZStack {
                    FigureView(fig: fig, tint: green ? .green : .blue, glyph: !green, check: check, mark: check > 0).opacity(photo == nil || flipped ? 1 : 0)
                    if let photo { photo.resizable().scaledToFill().frame(width: 80, height: 92).clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous)).shadow(color: .black.opacity(0.18), radius: 11, y: 8).opacity(flipped ? 0 : 1) }
                }
                .rotation3DEffect(.degrees(turn), axis: (0, 1, 0), perspective: 0.3)
                .modifier(FigKick(t: cheer, keys: [(0, 1), (0.3, 1.14), (0.68, 0.965), (1, 1)], how: .zoom, anchor: .bottom)).animation(.linear(duration: 0.78), value: cheer)
                .scaleEffect(on ? 1 : 0.7)
            }
            .frame(height: 112, alignment: .top).accessibilityHidden(true)   // сверху: вспышка выше места фигуры и сдвигала бы её
            Text(title).font(.on(26, .heavy)).kerning(-0.7).foregroundStyle(T.text).multilineTextAlignment(.center).padding(.top, 22).modifier(Rise(on: on, wait: 0.08))
                .accessibilityAddTraits(.isHeader)
            Text(sub).font(.on(15.5)).foregroundStyle(T.muted).lineSpacing(3).multilineTextAlignment(.center).frame(maxWidth: 300).padding(.top, 10).modifier(Rise(on: on, wait: 0.14))
            VStack(spacing: 10) {
                ForEach(buttons.indices, id: \.self) { i in
                    Button(buttons[i].title, action: buttons[i].action).buttonStyle(TButton(kind: i == 0 ? .dark : .soft)).modifier(Rise(on: on, wait: 0.2 + Double(i) * 0.06))
                }
            }
            .padding(.top, 30)
        }
        .frame(maxWidth: 366).padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(T.bg.ignoresSafeArea())
        .task { await play() }
    }

    private struct Rise: ViewModifier {
        let on: Bool
        let wait: Double
        func body(content: Content) -> some View {
            content.opacity(on ? 1 : 0).offset(y: on ? 0 : 12).animation(.spring(response: 0.5, dampingFraction: 0.95).delay(wait), value: on)
        }
    }

    private func play() async {
        guard !on else { return }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { on = true }
        try? await Task.sleep(for: .milliseconds(300))
        if calm { flipped = true; if fig == .card { green = true; check = 1 }; return }
        withAnimation(.easeInOut(duration: fig == .card ? 0.62 : 0.95)) { turn = 360 }
        guard fig == .card else { return }
        try? await Task.sleep(for: .milliseconds(200))
        withAnimation(.easeInOut(duration: 0.12)) { flipped = true }
        withAnimation(.easeInOut(duration: 0.24)) { green = true }
        try? await Task.sleep(for: .milliseconds(330))
        withAnimation(.timingCurve(0.3, 0.7, 0.3, 1, duration: 0.23)) { check = 1 }
        try? await Task.sleep(for: .milliseconds(220))
        cheer += 1
        try? await Task.sleep(for: .milliseconds(170))
        burstAt = .now
    }
}

import SwiftUI

// «Входим…» по видео владельца (14 декабря; на сайте — veil/ball в authfx.js): экран быстро размывается и светлеет,
// белый шар со знаком Торганы вращается на месте — знак проплывает по шару и остаётся прямым, свет и тень стоят;
// у «Входим» бегут точки. «Уменьшение движения» — шар неподвижен, точки не бегут.

/// Белый шар со знаком. period — полный оборот, с.
struct BallMark: View {
    var size: CGFloat = 72
    var period: Double = 2.6
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { ctx in
            let t = reduceMotion ? period / 4 : ctx.date.timeIntervalSinceReferenceDate
            VStack(spacing: 0) {
                ZStack {
                    Circle().fill(RadialGradient(colors: [.white, Color(hex: 0xF6F8FD), Color(hex: 0xDDE4F2), Color(hex: 0xC9D2E6)],
                                                 center: UnitPoint(x: 0.34, y: 0.28), startRadius: 0, endRadius: size * 0.72))
                    // Два знака на противоположных сторонах шара.
                    ForEach(0..<2, id: \.self) { k in
                        let phase = ((t / period) + Double(k) * 0.5).truncatingRemainder(dividingBy: 1)
                        // Передняя половина оборота: θ от −90° до 90°; x = R·sin θ, ширина = cos θ.
                        let theta = (phase * 2 - 0.5) * .pi
                        BrandMark(width: size * 0.47)
                            .scaleEffect(x: max(0.001, CGFloat(cos(theta))), y: 1)
                            .offset(x: CGFloat(sin(theta)) * size * 0.47)
                            .opacity(phase < 0.5 ? 1 : 0)
                    }
                    Ellipse().fill(.white.opacity(0.85)).frame(width: size * 0.3, height: size * 0.17).blur(radius: 2)
                        .rotationEffect(.degrees(-24)).offset(x: -size * 0.16, y: -size * 0.28)
                }
                .frame(width: size, height: size)
                .clipShape(Circle())
                .overlay(Circle().stroke(Color.black.opacity(0.04), lineWidth: 1))
                .shadow(color: Color.black.opacity(0.2), radius: 9, y: 8)
                Ellipse().fill(RadialGradient(colors: [Color.black.opacity(0.28), .clear], center: .center, startRadius: 0, endRadius: size * 0.36))
                    .frame(width: size * 0.72, height: size * 0.13)
                    .padding(.top, size * 0.14)
            }
        }
        .accessibilityHidden(true)
    }
}

/// «Входим» и точки, которые набегают по одной: «.», «..», «...».
private struct RunningDots: View {
    let word: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.35)) { ctx in
            let n = reduceMotion ? 3 : Int(ctx.date.timeIntervalSinceReferenceDate / 0.35) % 3 + 1
            HStack(spacing: 0) {
                Text(word)
                Text("...").opacity(0).overlay(alignment: .leading) { Text(String(repeating: ".", count: n)) }
            }
        }
    }
}

/// Вуаль поверх приложения. Показывает app.veil.
struct VeilOverlay: View {
    @EnvironmentObject private var app: AppState
    @State private var shown = false

    var body: some View {
        ZStack {
            if let v = app.veil {
                ZStack {
                    Rectangle().fill(.ultraThinMaterial)
                    T.bg.opacity(0.45)
                }
                .ignoresSafeArea()
                .transition(.opacity.animation(.easeOut(duration: 0.18)))
                VStack(spacing: 4) {
                    BallMark()
                    RunningDots(word: v.title.trimmingCharacters(in: CharacterSet(charactersIn: ".…")))
                        .font(.on(18, .heavy)).foregroundStyle(T.text).padding(.top, 16)
                    Text(v.sub).font(.on(14)).foregroundStyle(T.muted)
                }
                .scaleEffect(shown ? 1 : 0.7).opacity(shown ? 1 : 0)
                .onAppear { withAnimation(.spring(response: 0.3, dampingFraction: 0.62)) { shown = true } }
                .onDisappear { shown = false }
                .transition(.opacity.combined(with: .scale(scale: 0.96)).animation(.easeIn(duration: 0.2)))
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(v.title). \(v.sub)")
                .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .animation(.easeOut(duration: 0.22), value: app.veil)
        .allowsHitTesting(app.veil != nil)
    }
}

extension AppState {
    /// Показать вуаль на время work и плавно убрать (не короче minimum — чтобы шар успел обернуться).
    func withVeil(_ title: String = "Входим", _ sub: String = "Готовим вашу ленту", minimum: Double = 1.3,
                  _ work: @escaping @MainActor () async -> Void) async {
        veil = Veil(title: title, sub: sub)
        let start = Date()
        // Вуаль не висит дольше 8 с, даже если что-то не ответило (работа доделается без неё).
        _ = await atMost(8) { await work() }
        let left = minimum - Date().timeIntervalSince(start)
        if left > 0 { try? await Task.sleep(for: .seconds(left)) }
        veil = nil
    }
}

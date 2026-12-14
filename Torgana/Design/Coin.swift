import SwiftUI

// Знак-монета (холст «Торгана — меню и код из письма», версия 3): белый диск со знаком и ребром, вращается вокруг
// вертикальной оси и подпрыгивает дважды за оборот; тень под ним сжимается в такт. «Уменьшение движения» — неподвижно.
struct CoinMark: View {
    var size: CGFloat = 72
    var period: Double = 2.2
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { ctx in
            let t = reduceMotion ? 0 : ctx.date.timeIntervalSinceReferenceDate
            let a = (t / period).truncatingRemainder(dividingBy: 1) * 2 * .pi
            let c = cos(a), s = sin(a)
            let lift = abs(s)
            VStack(spacing: 0) {
                ZStack {
                    // Ребро: виден, когда монета повёрнута боком.
                    Circle().fill(Color(hex: 0xC3CCDD))
                        .scaleEffect(x: max(abs(c), 0.13), y: 1)
                        .offset(x: CGFloat(s) * size * 0.06)
                    Circle()
                        .fill(RadialGradient(colors: [.white, Color(hex: 0xEDF1F7)], center: UnitPoint(x: 0.35, y: 0.28), startRadius: 0, endRadius: size * 0.6))
                        .overlay(Circle().strokeBorder(Color(hex: 0xDDE3EE), lineWidth: 2))
                        .overlay(BrandMark(width: size * 0.5).scaleEffect(x: c < 0 ? -1 : 1, y: 1))
                        .scaleEffect(x: abs(c), y: 1)
                }
                .frame(width: size, height: size)
                .shadow(color: Color(hex: 0x101318).opacity(0.14), radius: 12, y: 10)
                .offset(y: -CGFloat(lift) * size * 0.14)
                Ellipse().fill(T.text.opacity(0.35 - 0.17 * lift))
                    .frame(width: size * 0.83 * (1 - 0.3 * lift), height: size * 0.14)
                    .padding(.top, size * 0.2)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Вуаль «Входим… · Готовим вашу ленту»: экран размывается, по центру монета. Показывает app.veil.
struct VeilOverlay: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        ZStack {
            if let v = app.veil {
                Rectangle().fill(.ultraThinMaterial).ignoresSafeArea()
                VStack(spacing: 4) {
                    CoinMark()
                    Text(v.title).font(.on(18, .heavy)).foregroundStyle(T.text).padding(.top, 14)
                    Text(v.sub).font(.on(14)).foregroundStyle(T.muted)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.45), value: app.veil)
        .allowsHitTesting(app.veil != nil)
    }
}

extension AppState {
    /// Показать вуаль на время work и плавно убрать (не короче minimum — чтобы монета успела сделать оборот).
    func withVeil(_ title: String = "Входим…", _ sub: String = "Готовим вашу ленту", minimum: Double = 1.3,
                  _ work: @escaping @MainActor () async -> Void) async {
        veil = Veil(title: title, sub: sub)
        let start = Date()
        await work()
        let left = minimum - Date().timeIntervalSince(start)
        if left > 0 { try? await Task.sleep(for: .seconds(left)) }
        veil = nil
    }
}

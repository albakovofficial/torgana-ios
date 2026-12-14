import SwiftUI

// Заставка при запуске — знак-монета (14 декабря, холст «Торгана — меню и код из письма», версия 3).
// Первый кадр — как экран запуска iOS: фон и белая монета со знаком. Затем монета подпрыгивает и медленно делает
// оборот; лента проступает, пока монета ещё вращается (вход во время движения, а не после остановки).
// Лента грузится параллельно (MainView под заставкой живёт с первого кадра). Только при запуске с нуля.
// «Уменьшение движения» — монета неподвижна, короткое растворение.

/// Кадр заставки.
struct IntroFrame: Equatable {
    var angle: Double = 0      // поворот монеты вокруг вертикальной оси, градусы
    var lift: CGFloat = 0      // высота прыжка, pt
    var squash: CGFloat = 0    // сплющивание при толчке и приземлении (−1…1)
    var word: CGFloat = 0      // «Торгана» и слоган проявляются
    var shown: CGFloat = 1     // заставка видна (1) или растаяла (0)
}

/// Раскадровка: время (с) → кадр. Одна на всё — заставка, снимки экрана (-introAt) и тесты читают её.
enum IntroTimeline {
    static let still = 0.65        // неподвижный первый кадр
    static let spin = 3.6          // прыжок с оборотом — медленно (просьба владельца)
    static let leave = 2.7         // лента начинает проступать посреди оборота
    static let fade = 0.9
    static var duration: Double { leave + fade }
    static let reducedDuration = 1.4

    static func frame(_ t: Double, reduced: Bool = false) -> IntroFrame {
        if reduced {
            let shown = 1 - clamp((t - 1.0) / 0.4)
            return IntroFrame(word: 1, shown: CGFloat(shown))
        }
        let p = clamp((t - still) / spin)
        let e = p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2      // плавный разгон и торможение
        let hop: Double = {
            // толчок 0…0.14, полёт вверх до 0.45, вниз к 0.72, лёгкий отскок
            if p < 0.14 { return 0 }
            if p < 0.72 { let q = (p - 0.14) / 0.58; return sin(q * .pi) }
            if p < 0.86 { let q = (p - 0.72) / 0.14; return 0.18 * sin(q * .pi) }
            return 0
        }()
        let squash: Double = {
            if p > 0 && p < 0.14 { return sin(p / 0.14 * .pi) }
            if p >= 0.7 && p < 0.8 { return sin((p - 0.7) / 0.1 * .pi) }
            return 0
        }()
        return IntroFrame(angle: 360 * e, lift: CGFloat(34 * hop), squash: CGFloat(squash),
                          word: CGFloat(clamp((t - still) / 0.4)), shown: CGFloat(1 - clamp((t - leave) / fade)))
    }

    private static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
}

/// Заставка поверх приложения: сама доигрывает и зовёт finish.
struct LaunchIntro: View {
    /// Остановленный кадр (снимки экрана: -introAt 1.5) — только в отладочной сборке.
    var frozenAt: Double?
    var finish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var start = Date.now

    var body: some View {
        TimelineView(.animation(paused: frozenAt != nil)) { context in
            let time = frozenAt ?? context.date.timeIntervalSince(start)
            IntroScene(frame: IntroTimeline.frame(time, reduced: reduce))
        }
        .allowsHitTesting(false)
        .task {
            guard frozenAt == nil else { return }
            try? await Task.sleep(for: .seconds(reduce ? IntroTimeline.reducedDuration : IntroTimeline.duration))
            finish()
        }
    }

    /// Играть ли заставку при этом запуске. Снимки экрана и UI-тесты (-route) — без неё, кроме -introAt.
    static var plan: (play: Bool, frozenAt: Double?) {
        #if DEBUG
        if let raw = UserDefaults.standard.string(forKey: "introAt"), let t = Double(raw) { return (true, t) }
        if UserDefaults.standard.string(forKey: "route") != nil { return (false, nil) }
        #endif
        return (true, nil)
    }
}

/// Один кадр: фон экрана запуска, монета с тенью, «Торгана» и слоган.
private struct IntroScene: View {
    let frame: IntroFrame
    private let size: CGFloat = 96

    var body: some View {
        let c = cos(frame.angle * .pi / 180)
        let s = sin(frame.angle * .pi / 180)
        ZStack {
            Color("LaunchBackground")
            VStack(spacing: 0) {
                ZStack {
                    Circle().fill(Color(hex: 0xC3CCDD))                        // ребро
                        .scaleEffect(x: max(abs(c), 0.12), y: 1)
                        .offset(x: CGFloat(s) * size * 0.05)
                    Circle()
                        .fill(RadialGradient(colors: [.white, Color(hex: 0xEDF1F7)], center: UnitPoint(x: 0.35, y: 0.28), startRadius: 0, endRadius: size * 0.6))
                        .overlay(Circle().strokeBorder(Color(hex: 0xDDE3EE), lineWidth: 2))
                        .overlay(BrandMark(width: size * 0.5).scaleEffect(x: c < 0 ? -1 : 1, y: 1))
                        .scaleEffect(x: abs(c), y: 1)
                }
                .frame(width: size, height: size)
                .scaleEffect(x: 1 + 0.08 * frame.squash, y: 1 - 0.08 * frame.squash, anchor: .bottom)
                .shadow(color: Color(hex: 0x101318).opacity(0.16), radius: 16, y: 12)
                .offset(y: -frame.lift)
                Ellipse().fill(T.text.opacity(0.32 - 0.2 * Double(frame.lift / 34)))
                    .frame(width: 68 * (1 - 0.45 * frame.lift / 34), height: 11)
                    .padding(.top, 14)
                Text("Торгана").font(.on(26, .heavy)).foregroundStyle(T.text).padding(.top, 16)
                Text("Найдётся всё — и все").font(.on(14)).foregroundStyle(T.muted).padding(.top, 4).opacity(frame.word)
            }
        }
        .opacity(frame.shown)
        .blur(radius: (1 - frame.shown) * 14)
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Торгана")
    }
}

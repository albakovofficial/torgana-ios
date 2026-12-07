import SwiftUI

// Заставка при запуске — решение «Сборка и слово» (7 декабря, варианты 1 + 2 на холсте, без увеличений и пружинок).
// Экран запуска iOS — пустой фон LaunchBackground; поверх ленты на том же фоне собирается знак: перекладина выезжает
// из центра, ножка опускается, улыбка дорисовывается линией. Знак уменьшается до размера в слове, из-под него выезжает
// «органа», логотип поднимается и тает — под ним уже лента. Около 1,5 с; лента грузится параллельно (MainView под
// заставкой живёт с первого кадра). Только при запуске с нуля: из фона приложение возвращается сразу к экрану.
// «Уменьшение движения» — логотип целиком и короткое растворение.

/// Кадр заставки: доли 0…1 каждой части.
struct IntroFrame: Equatable {
    var bar: CGFloat = 0      // перекладина
    var stem: CGFloat = 0     // ножка
    var smile: CGFloat = 0    // улыбка
    var word: CGFloat = 0     // «органа» выезжает, знак уменьшается
    var rise: CGFloat = 0     // логотип уходит вверх
    var shown: CGFloat = 1    // заставка видна (1) или растаяла (0)

    static let done = IntroFrame(bar: 1, stem: 1, smile: 1, word: 1, rise: 1, shown: 0)
}

/// Раскадровка: время (с) → кадр. Одна на всё — заставка, снимки экрана (-introAt) и тесты читают её.
@MainActor
enum IntroTimeline {
    /// Мягкое торможение без перелёта — как на холсте (cubic-bezier .22, 1, .36, 1).
    private static let out = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.22, y: 1), endControlPoint: UnitPoint(x: 0.36, y: 1))

    static let full = KeyframeTimeline(initialValue: IntroFrame()) {
        KeyframeTrack(\.bar) { wait(0.02, 0); move(to: 1, 0.32) }
        KeyframeTrack(\.stem) { wait(0.24, 0); move(to: 1, 0.32) }
        KeyframeTrack(\.smile) { wait(0.50, 0); move(to: 1, 0.30) }
        KeyframeTrack(\.word) { wait(0.80, 0); move(to: 1, 0.36) }
        KeyframeTrack(\.rise) { wait(1.16, 0); move(to: 1, 0.36) }
        KeyframeTrack(\.shown) { wait(1.20, 1); LinearKeyframe(0, duration: 0.32, timingCurve: .easeInOut) }
    }

    /// «Уменьшение движения»: логотип уже собран, только растворяется.
    static let reduced = KeyframeTimeline(initialValue: IntroFrame(bar: 1, stem: 1, smile: 1, word: 1)) {
        KeyframeTrack(\.shown) { wait(0.35, 1); LinearKeyframe(0, duration: 0.25, timingCurve: .easeInOut) }
    }

    private static func wait(_ seconds: Double, _ value: CGFloat) -> LinearKeyframe<CGFloat> {
        LinearKeyframe(value, duration: seconds)
    }

    private static func move(to value: CGFloat, _ seconds: Double) -> LinearKeyframe<CGFloat> {
        LinearKeyframe(value, duration: seconds, timingCurve: out)
    }
}

/// Заставка поверх приложения: сама доигрывает и зовёт finish.
struct LaunchIntro: View {
    /// Остановленный кадр (снимки экрана: -introAt 0.4) — только в отладочной сборке.
    var frozenAt: Double?
    var finish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var start = Date.now

    private var timeline: KeyframeTimeline<IntroFrame> { reduce ? IntroTimeline.reduced : IntroTimeline.full }

    var body: some View {
        TimelineView(.animation(paused: frozenAt != nil)) { context in
            let time = frozenAt ?? context.date.timeIntervalSince(start)
            IntroScene(frame: timeline.value(time: time))
        }
        .task {
            guard frozenAt == nil else { return }
            try? await Task.sleep(for: .seconds(timeline.duration))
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

/// Один кадр: фон экрана запуска и логотип в нужной стадии.
private struct IntroScene: View {
    let frame: IntroFrame
    @State private var wordWidth: CGFloat = 0

    private static let size: CGFloat = 56          // кегль «органа» в конце; знак в начале — 64 pt, как был на экране запуска
    private static let startMark: CGFloat = 64

    var body: some View {
        let size = Self.size
        let markWidth = Self.startMark + (BrandWordmark.markWidth(size) - Self.startMark) * frame.word
        let xHeight = BrandWordmark.xHeight(size)          // перекладина — на высоте строчных «органа»
        ZStack {
            Color("LaunchBackground")
            HStack(alignment: .firstTextBaseline, spacing: BrandWordmark.gap(size) * frame.word) {
                BrandMarkBuild(width: markWidth, bar: frame.bar, stem: frame.stem, smile: frame.smile)
                    .alignmentGuide(.firstTextBaseline) { _ in xHeight }
                Text("органа")
                    .font(.custom("Onest-ExtraBold", fixedSize: size))
                    .kerning(-size * 0.012)
                    .foregroundStyle(T.text)
                    .fixedSize()
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { wordWidth = $0 }
                    .frame(width: wordWidth * frame.word, alignment: .leading)
                    .clipped()
                    .opacity(frame.word)
            }
            .offset(y: -18 * frame.rise)
        }
        .opacity(frame.shown)
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Торгана")
    }
}

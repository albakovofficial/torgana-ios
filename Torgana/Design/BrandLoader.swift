import SwiftUI

// Загрузка Торганы (15 декабря, выбор владельца; заменила монету): серый знак «т» закрашивается своими цветами
// слева направо ровно вместе с полоской под ним (полоска шириной со знак), затем серый так же догоняет цвет —
// и по кругу, пока данные не пришли. Данные пришли — загрузка исчезает только после полной заливки знака:
// пришли во время заливки — знак докрашивается в том же темпе; во время «сереет» — шаг доходит до конца
// и идёт новая полная заливка (никогда не разворачивается назад). Без свечения.
// Где: заставка при запуске (LaunchIntro), вуаль входа и смены аккаунта (Veil). На сайте — то же (loader.js).
// «Уменьшение движения» — знак неподвижен и закрашен, только появляется и тает.

/// Раскадровка: время от появления (с) и момент, когда пришли данные → кадр. Одна на всё — вид, вуаль, снимки, тесты.
enum LoaderTimeline {
    static let fill = 1.0, hold = 0.2, back = 0.6
    static var period: Double { fill + hold + back }
    static let appear = 0.18    // проявление
    static let rest = 0.22      // знак целиком цветной перед исчезновением
    static let fade = 0.33      // исчезновение

    struct Frame: Equatable {
        var head: Double        // докуда цвет (0…1 ширины знака)
        var tail: Double        // откуда цвет
        var appear: Double      // проявилась (0…1)
        var out: Double         // растаяла (0…1)
    }

    /// Первый момент (с), начиная с done, когда знак закрашен целиком.
    static func full(after done: Double) -> Double {
        let u = done.truncatingRemainder(dividingBy: period)
        if u < fill { return done - u + fill }              // идёт заливка — докрашиваем в том же темпе
        if u < fill + hold { return done }                  // уже целиком
        return done - u + period + fill                     // сереет — шаг до конца и новая заливка
    }

    /// Когда загрузка растаяла полностью.
    static func end(done: Double, reduced: Bool = false) -> Double {
        reduced ? done + fade : full(after: done) + rest + fade
    }

    static func frame(_ t: Double, done: Double?, reduced: Bool = false) -> Frame {
        let shown = ease(t / appear)
        if reduced {
            return Frame(head: 1, tail: 0, appear: shown, out: done.map { ease((t - $0) / fade) } ?? 0)
        }
        let u = max(0, t).truncatingRemainder(dividingBy: period)
        let cycle = Frame(head: u < fill ? ease(u / fill) : 1,
                          tail: u < fill + hold ? 0 : ease((u - fill - hold) / back), appear: shown, out: 0)
        guard let d = done else { return cycle }
        let f = full(after: d)
        guard t >= f else { return cycle }
        return Frame(head: 1, tail: 0, appear: shown, out: ease((t - f - rest) / fade))
    }

    /// Мягкий разгон и торможение.
    private static func ease(_ x: Double) -> Double {
        let x = min(1, max(0, x))
        return (1 - cos(.pi * x)) / 2
    }
}

/// Загрузка поверх фона. Время и момент «данные пришли» задаёт владелец (он же убирает её после LoaderTimeline.end):
/// так вуаль и заставка считают по одним часам с картинкой.
struct BrandLoader<Backdrop: View>: View {
    let text: String
    let start: Date
    var doneAt: Date?
    /// Фон проявляется вместе со знаком (вуаль) или виден с первого кадра (заставка — продолжение экрана запуска).
    var backdropFadesIn = true
    @ViewBuilder var backdrop: () -> Backdrop

    @Environment(\.accessibilityReduceMotion) private var reduce

    /// Остановленный кадр для снимков экрана: -loaderAt 0.6 (вуаль) или -introAt 0.6 (заставка) — только в отладочной сборке.
    static var frozenAt: Double? {
        #if DEBUG
        for key in ["loaderAt", "introAt"] {
            if let raw = UserDefaults.standard.string(forKey: key), let t = Double(raw) { return t }
        }
        #endif
        return nil
    }

    var body: some View {
        let frozen = Self.frozenAt
        TimelineView(.animation(paused: frozen != nil)) { ctx in
            let t = frozen ?? ctx.date.timeIntervalSince(start)
            let f = LoaderTimeline.frame(t, done: frozen == nil ? doneAt.map { $0.timeIntervalSince(start) } : nil, reduced: reduce)
            ZStack {
                backdrop().opacity((backdropFadesIn ? f.appear : 1) * (1 - f.out))
                LoaderFace(frame: f, text: text)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// Знак, полоска и подпись — один кадр.
private struct LoaderFace: View {
    let frame: LoaderTimeline.Frame
    let text: String

    static let width: CGFloat = 54
    private static let gray = Color.dyn(0xE2E5EF, 0x323950)
    private static let track = Color.dyn(0xE8EBF5, 0x252B3C)
    private static let caption = Color.dyn(0x6B7188, 0x9AA1B6)

    var body: some View {
        let w = Self.width
        let from = CGFloat(frame.tail) * w, span = max(0, CGFloat(frame.head - frame.tail)) * w
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                ZStack {
                    BrandMark(width: w, tint: Self.gray)
                    BrandMark(width: w)
                        .mask(alignment: .leading) { Rectangle().frame(width: span).offset(x: from) }
                }
                ZStack(alignment: .leading) {
                    Capsule().fill(Self.track)
                    LinearGradient(colors: [Color(hex: 0x4A85FF), T.brandSmile], startPoint: .leading, endPoint: .trailing)
                        .mask(alignment: .leading) { Capsule().frame(width: span).offset(x: from) }
                }
                .frame(width: w, height: 4)
                .padding(.top, 22)
            }
            .scaleEffect(1 - 0.035 * frame.out)
            Text(text)
                .font(.on(15.5, .semibold))
                .foregroundStyle(Self.caption)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .padding(.top, 16)
                .padding(.horizontal, 32)
        }
        .compositingGroup()
        .opacity(frame.appear * (1 - frame.out))
    }
}

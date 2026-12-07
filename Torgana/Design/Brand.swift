import SwiftUI

// Знак Торганы — решение «В слове» (6 декабря): синяя «т» (перекладина и ножка со скруглёнными концами) и коралловая
// улыбка под ней. В логотипе знак встаёт на место первой «т»: перекладина на высоте строчных, улыбка уходит вниз,
// как хвостик у «р». Рисуется векторно по сетке 73 × 86,5 — чёткий в любом размере, в обеих темах одинаковый.
// Растровые копии (иконка, аватар поддержки) — ci/brand/make_brand.py по той же сетке. Экран запуска — пустой фон,
// знак собирается уже в приложении (Design/LaunchIntro.swift).

extension T {
    static let brandBlue = Color(hex: 0x2F6BFF)
    static let brandSmile = Color(hex: 0xFF5A4E)
}

/// Перекладина «т» 68 × 19,5 по сетке 73 × 86,5.
struct MarkBar: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 73
        return Path(roundedRect: CGRect(x: r.minX + 2.5 * s, y: r.minY, width: 68 * s, height: 19.5 * s),
                    cornerSize: CGSize(width: 9.75 * s, height: 9.75 * s))
    }
}

/// Ножка «т» 19 × 54 по центру.
struct MarkStem: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 73
        return Path(roundedRect: CGRect(x: r.minX + 27 * s, y: r.minY, width: 19 * s, height: 54 * s),
                    cornerSize: CGSize(width: 9.5 * s, height: 9.5 * s))
    }
}

/// Улыбка — средняя линия; толщина 13, концы круглые.
struct MarkSmile: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 73
        var p = Path()
        p.move(to: CGPoint(x: r.minX + 6.5 * s, y: r.minY + 66 * s))
        p.addQuadCurve(to: CGPoint(x: r.minX + 66.5 * s, y: r.minY + 66 * s), control: CGPoint(x: r.minX + 36.5 * s, y: r.minY + 94 * s))
        return p
    }
}

/// Знак: ширина задаёт всё остальное (высота = ширина × 86,5 / 73).
struct BrandMark: View {
    var width: CGFloat

    var body: some View {
        ZStack {
            MarkStem().fill(T.brandBlue)
            MarkBar().fill(T.brandBlue)
            MarkSmile().stroke(T.brandSmile, style: StrokeStyle(lineWidth: 13 * width / 73, lineCap: .round))
        }
        .frame(width: width, height: width * 86.5 / 73)
        .accessibilityHidden(true)
    }
}

/// Логотип одним словом: знак вместо «т» + «органа» шрифтом Onest ExtraBold.
/// size — кегль букв; перекладина знака — на высоте строчных (x-height Onest = 0,527 кегля), ножка — до строки.
struct BrandWordmark: View {
    var size: CGFloat = 24
    var color: Color = T.text

    /// Высота строчных Onest — 0,527 кегля.
    static func xHeight(_ size: CGFloat) -> CGFloat { size * 0.527 }
    /// Ширина знака в слове: высота «т» (54 по сетке) — 0,95 высоты строчных.
    static func markWidth(_ size: CGFloat) -> CGFloat { xHeight(size) * 0.95 * 73 / 54 }
    /// Зазор между знаком и «органа».
    static func gap(_ size: CGFloat) -> CGFloat { xHeight(size) * 0.17 }

    var body: some View {
        let xHeight = Self.xHeight(size)
        HStack(alignment: .firstTextBaseline, spacing: Self.gap(size)) {
            BrandMark(width: Self.markWidth(size))
                .alignmentGuide(.firstTextBaseline) { _ in xHeight }   // верх перекладины — верх строчных
            Text("органа")
                .font(.custom("Onest-ExtraBold", fixedSize: size))
                .kerning(-size * 0.012)
                .foregroundStyle(color)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Торгана")
    }
}

/// Знак на белой плитке — как иконка приложения (шапка входа, «О приложении»).
struct BrandTile: View {
    var size: CGFloat = 40

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
            .fill(.white)
            .overlay(BrandMark(width: size * 0.456).offset(y: size * 0.006))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Знак по частям — для заставки при запуске: доли 0…1 перекладины (растёт из центра), ножки (опускается от перекладины)
/// и улыбки (дорисовывается слева направо). Все по 1 — тот же знак, что BrandMark.
struct BrandMarkBuild: View {
    var width: CGFloat
    var bar: CGFloat
    var stem: CGFloat
    var smile: CGFloat

    var body: some View {
        ZStack {
            MarkStem().fill(T.brandBlue)
                .scaleEffect(x: 1, y: max(stem, 0.001), anchor: .top)
            MarkBar().fill(T.brandBlue)
                .scaleEffect(x: max(bar, 0.001), y: 1, anchor: .center)
            MarkSmile().trim(from: 0, to: smile)
                .stroke(T.brandSmile, style: StrokeStyle(lineWidth: 13 * width / 73, lineCap: .round))
                .opacity(smile > 0.001 ? 1 : 0)
        }
        .opacity(bar > 0.001 ? 1 : 0)
        .frame(width: width, height: width * 86.5 / 73)
        .accessibilityHidden(true)
    }
}

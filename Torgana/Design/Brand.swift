import SwiftUI

// Знак Торганы — решение «В слове» (6 декабря): синяя «т» (перекладина и ножка со скруглёнными концами) и коралловая
// улыбка под ней. В логотипе знак встаёт на место первой «т»: перекладина на высоте строчных, улыбка уходит вниз,
// как хвостик у «р». Рисуется векторно по сетке 73 × 86,5 — чёткий в любом размере, в обеих темах одинаковый.
// Растровые копии (иконка, экран запуска, аватар поддержки) — ci/brand/make_brand.py по той же сетке.

extension T {
    static let brandBlue = Color(hex: 0x2F6BFF)
    static let brandSmile = Color(hex: 0xFF5A4E)
}

/// Синяя «т»: перекладина 68 × 19,5 и ножка 19 × 54 по центру.
private struct MarkT: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 73
        var p = Path()
        p.addRoundedRect(in: CGRect(x: r.minX + 2.5 * s, y: r.minY, width: 68 * s, height: 19.5 * s),
                         cornerSize: CGSize(width: 9.75 * s, height: 9.75 * s))
        p.addRoundedRect(in: CGRect(x: r.minX + 27 * s, y: r.minY, width: 19 * s, height: 54 * s),
                         cornerSize: CGSize(width: 9.5 * s, height: 9.5 * s))
        return p
    }
}

/// Улыбка — средняя линия; толщина 13, концы круглые.
private struct MarkSmile: Shape {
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
            MarkT().fill(T.brandBlue)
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

    var body: some View {
        let xHeight = size * 0.527
        let markWidth = xHeight * 0.95 * 73 / 54          // высота «т» (54 по сетке) — 0,95 высоты строчных
        HStack(alignment: .firstTextBaseline, spacing: xHeight * 0.17) {
            BrandMark(width: markWidth)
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

import SwiftUI

// Мягкие плитки (решение владельца 31.12, вариант А1): приглушённые цвета и значок в мягком круге — модерация, шторка
// «Почему снимаете?», плашка продаж в профиле. Цвета — те же, что .sf-… сайта (19-admin-tiles.css).
enum Soft: String, CaseIterable {
    case blue, lav, mint, peach, sand, sky, rose

    var fill: Color {
        switch self {
        case .blue: .dyn(0xE3E9FC, 0x28335C)
        case .lav: .dyn(0xECE7FB, 0x342D50)
        case .mint: .dyn(0xDDF1E6, 0x203A2F)
        case .peach: .dyn(0xFCE8DD, 0x45301F)
        case .sand: .dyn(0xF8EED2, 0x40361F)
        case .sky: .dyn(0xDCEFF7, 0x1F3947)
        case .rose: .dyn(0xFBE3E6, 0x472A30)
        }
    }
    var ink: Color {
        switch self {
        case .blue: .dyn(0x2A47C9, 0xB4C1FF)
        case .lav: .dyn(0x5A44B5, 0xCBBEFF)
        case .mint: .dyn(0x1D7049, 0x96E0B9)
        case .peach: .dyn(0xA8481A, 0xF6B78F)
        case .sand: .dyn(0x7F5506, 0xF0CC80)
        case .sky: .dyn(0x17637F, 0x98D5EE)
        case .rose: .dyn(0xA52E40, 0xF6ABB5)
        }
    }
    /// Столбики недели; «сегодня» — цветом T.accentFill.
    static let bar = Color.dyn(0xD5DDF8, 0x47558C)
    /// Белое на цветном: круг значка и капсулы в большой плитке.
    static let onTint = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.1) : .white })
    /// Зелёный решения «да» — с белым значком или текстом.
    static let done = Color(hex: 0x1F7F50)
}

/// Значок в мягком круге.
struct SoftIcon: View {
    let icon: String
    var tone: Soft = .blue
    var size: CGFloat = 36
    /// На цветной плитке — белый круг.
    var white = false
    var body: some View {
        Glyph(name: icon, size: size * 0.44, weight: .semibold)
            .foregroundStyle(tone.ink)
            .frame(width: size, height: size)
            .background(Circle().fill(white ? Soft.onTint : tone.fill))
            .accessibilityHidden(true)
    }
}

/// Зелёная плашка в карточке профиля: сколько продано на Торгане и сколько подтвердили. Продаж нет — плашки нет.
struct SalesPlate: View {
    let sales: Sales
    var body: some View {
        HStack(spacing: 13) {
            SoftIcon(icon: sales.deals ? "asset:Handshake" : "bag.fill", tone: .mint, size: 44, white: true)
            VStack(alignment: .leading, spacing: 1) {
                Text(sales.title).font(.on(16.5, .bold)).foregroundStyle(T.text)
                Text(sales.note).font(.on(14, .semibold)).foregroundStyle(Soft.mint.ink)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.vertical, 13)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Soft.mint.fill))
        .accessibilityElement(children: .combine)
    }
}

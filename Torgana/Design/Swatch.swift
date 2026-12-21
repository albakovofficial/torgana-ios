import SwiftUI

// Цвета товаров (характеристика «Цвет», варианты 1.70.0) — те же оттенки, что у кружков на сайте (COLOR_HEX в ui.js).
enum ProductColor {
    /// Порядок — как в списке цветов сервера (taxonomy.COLORS).
    static let all = ["Чёрный", "Белый", "Серый", "Серебристый", "Бежевый", "Коричневый", "Красный", "Оранжевый", "Жёлтый",
                      "Зелёный", "Голубой", "Синий", "Фиолетовый", "Розовый", "Золотой", "Разноцветный"]

    private static let hex: [String: UInt32] = [
        "Чёрный": 0x141414, "Белый": 0xFFFFFF, "Серый": 0x9A9A96, "Серебристый": 0xC9CDD2, "Бежевый": 0xE5D5BA,
        "Коричневый": 0x7A5235, "Красный": 0xC8312B, "Оранжевый": 0xEE7B30, "Жёлтый": 0xF2C94C, "Зелёный": 0x2E8B57,
        "Голубой": 0x86C8F0, "Синий": 0x2D4F9E, "Фиолетовый": 0x7B4FB8, "Розовый": 0xF2A7C3, "Золотой": 0xD4AF37
    ]

    /// Заливка кружка: «Разноцветный» — радугой по кругу, неизвестный — серым.
    static func fill(_ name: String) -> AnyShapeStyle {
        if name == "Разноцветный" {
            return AnyShapeStyle(AngularGradient(colors: ([0xC8312B, 0xF2C94C, 0x2E8B57, 0x2D4F9E, 0x7B4FB8, 0xC8312B] as [UInt32]).map { Color(hex: $0) }, center: .center))
        }
        return AnyShapeStyle(Color(hex: hex[name] ?? 0xCCCCCC))
    }
}

/// Кружок цвета с тонкой обводкой (белый виден на белом, чёрный — в тёмной теме).
struct Swatch: View {
    let color: String
    var size: CGFloat = 14

    var body: some View {
        Circle().fill(ProductColor.fill(color))
            .overlay(Circle().strokeBorder(T.faint.opacity(0.45), lineWidth: 1))
            .frame(width: size, height: size)
            .accessibilityHidden(true)   // название цвета всегда рядом текстом или в подписи кнопки
    }
}

/// Строка карточки: кружки цветов внахлёст и «S–XL» (.card-var сайта).
struct CardVariantsRow: View {
    let v: CardVariants

    var body: some View {
        let colors = v.colors ?? []
        HStack(spacing: 6) {
            if !colors.isEmpty {
                HStack(spacing: -4) {
                    ForEach(colors, id: \.self) { c in
                        Swatch(color: c, size: 13).background(Circle().fill(T.raised).padding(-1.5))
                    }
                }
            }
            if let s = v.sizes, !s.isEmpty { Text(s).font(.on(12.5)).foregroundStyle(T.text2).lineLimit(1) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([colors.isEmpty ? nil : "Цвета: \(colors.joined(separator: ", "))", v.sizes].compactMap { $0 }.joined(separator: ". "))
    }
}

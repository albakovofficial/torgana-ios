import SwiftUI

// Части страницы объявления, которые есть и в профиле продавца: плашки, галочка.

/// Значок 16 и текст через 6 — строки «просмотров» и «в избранном» сайта.
struct MetaLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 13, weight: .regular)).frame(width: 16)
            configuration.title
        }
    }
}

/// Плашка со значком в кружке: 28 точек, 13/700.
struct Pill: View {
    let icon: String
    let text: String
    let tint: Color
    let fill: AnyShapeStyle
    let iconFill: AnyShapeStyle
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                .frame(width: 20, height: 20).background(Circle().fill(iconFill))
            Text(text).font(.on(13, .bold)).foregroundStyle(tint).lineLimit(1)
        }
        .padding(.leading, 4).padding(.trailing, 10)
        .frame(height: 28)
        .background(Capsule().fill(fill))
    }
}

/// Галочка «Официальный аккаунт» / проверенный магазин — та же, что на сайте (verifiedSeal).
struct Verified: View {
    var size: CGFloat = 18
    var body: some View {
        Image("VerifiedSeal").resizable().frame(width: size, height: size)
            .accessibilityLabel("Подтверждённый аккаунт")
    }
}

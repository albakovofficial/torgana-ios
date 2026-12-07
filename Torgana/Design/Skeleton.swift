import SwiftUI

// Скелетоны загрузки (.skeleton сайта): серые формы будущего содержимого и перелив --surface → --c-f8f8f6 за 1,2 с.
// Экран сразу показывает свою «форму» — лента, объявление, переписка, — и данные встают на место без прыжков.

extension T {
    /// Светлая полоса перелива (--c-f8f8f6 сайта).
    static let shine = Color.dyn(0xF8F8F6, 0x272D3E)
}

/// Перелив поверх формы: светлая полоса проходит слева направо. С «Уменьшить движение» — без анимации.
struct Shimmer: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var x: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .overlay {
                if !reduce {
                    GeometryReader { g in
                        LinearGradient(stops: [.init(color: T.shine.opacity(0), location: 0), .init(color: T.shine, location: 0.5),
                                               .init(color: T.shine.opacity(0), location: 1)], startPoint: .leading, endPoint: .trailing)
                            .frame(width: g.size.width * 0.7)
                            .offset(x: -g.size.width * 0.7 + x * g.size.width * 1.7)
                    }
                    .mask(content)
                    .allowsHitTesting(false)
                }
            }
            .onAppear { withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) { x = 1 } }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Загрузка")
    }
}

extension View {
    func shimmer() -> some View { modifier(Shimmer()) }
}

/// Серая форма (строка текста, фото, кнопка).
struct Bone: View {
    var width: CGFloat? = nil
    var height: CGFloat = 12
    var radius: CGFloat = 6
    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous).fill(T.surface)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
    }
}

/// Карточка ленты: фото 1:1, цена, две строки названия, город, продавец.
struct SkeletonCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.surface).aspectRatio(1, contentMode: .fit)
            VStack(alignment: .leading, spacing: 7) {
                Bone(width: 86, height: 17)
                Bone(height: 13)
                Bone(width: 110, height: 13)
                Bone(width: 96, height: 11).padding(.top, 2)
                HStack(spacing: 6) { Circle().fill(T.surface).frame(width: 20, height: 20); Bone(width: 80, height: 11) }.padding(.top, 6)
            }
            .padding(.horizontal, 2).padding(.top, 10)
        }
    }
}

/// Лента: ряды по две карточки.
struct SkeletonGrid: View {
    var count = 6
    var body: some View {
        VStack(spacing: 26) {
            ForEach(0..<(count + 1) / 2, id: \.self) { _ in
                HStack(alignment: .top, spacing: 12) { SkeletonCard(); SkeletonCard() }
            }
        }
        .shimmer()
    }
}

/// Список строк: значок или фото слева, две строки текста (сообщения, уведомления, настройки).
struct SkeletonRows: View {
    var count = 6
    var image: CGFloat = 52
    var round = true
    var body: some View {
        VStack(spacing: 18) {
            ForEach(0..<count, id: \.self) { i in
                HStack(spacing: 12) {
                    Group {
                        if round { Circle().fill(T.surface) } else { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.surface) }
                    }
                    .frame(width: image, height: image)
                    VStack(alignment: .leading, spacing: 8) {
                        Bone(width: [150, 120, 170, 135][i % 4], height: 14)
                        Bone(height: 12)
                    }
                }
            }
        }
        .padding(.vertical, 8)
        .shimmer()
    }
}

/// Объявление: фото во всю ширину, карточка с названием, ценой и кнопками, блок характеристик.
struct SkeletonListing: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.surface).aspectRatio(4 / 3, contentMode: .fit)
            VStack(alignment: .leading, spacing: 12) {
                Bone(height: 22, radius: 8)
                Bone(width: 200, height: 22, radius: 8)
                Bone(width: 150, height: 13)
                Bone(width: 170, height: 34, radius: 10).padding(.top, 10)
                Bone(height: 58, radius: 29).padding(.top, 14)
                Bone(height: 58, radius: 29)
            }
            .padding(20)
            .background(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(T.line, lineWidth: 1))
            .padding(.top, 28)
            VStack(alignment: .leading, spacing: 10) {
                Bone(width: 160, height: 20, radius: 8)
                ForEach(0..<4, id: \.self) { _ in Bone(height: 14) }
            }
            .padding(.top, 36)
        }
        .shimmer()
    }
}

/// Переписка: пузыри по очереди справа и слева.
struct SkeletonChat: View {
    var body: some View {
        VStack(spacing: 10) {
            ForEach(Array([(false, 210.0, 44.0), (false, 150, 44), (true, 230, 62), (false, 180, 44), (true, 120, 44), (true, 200, 62)].enumerated()), id: \.offset) { _, b in
                HStack {
                    if b.0 { Spacer() }
                    RoundedRectangle(cornerRadius: 20, style: .continuous).fill(b.0 ? T.accentSoft : T.surface).frame(width: b.1, height: b.2)
                    if !b.0 { Spacer() }
                }
            }
        }
        .padding(.horizontal, 12)
        .shimmer()
    }
}

/// Профиль: карточка продавца, переключатель, карточки своих объявлений.
struct SkeletonProfile: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Шапка профиля (SellerCard, «лист поверх обложки»): аватарка по центру, имя, числа, кнопки.
            VStack(spacing: 12) {
                Circle().fill(T.surface).frame(width: 100, height: 100)
                Bone(width: 180, height: 24, radius: 8)
                Bone(width: 150, height: 26, radius: 13)
                HStack(spacing: 18) { ForEach(0..<3, id: \.self) { _ in Bone(height: 40, radius: 12) } }.padding(.top, 6)
                Bone(height: 48, radius: 24)
            }
            .padding(.top, 16)
            .frame(maxWidth: .infinity)
            Bone(height: 48, radius: 24)
            ForEach(0..<2, id: \.self) { _ in
                HStack(alignment: .top, spacing: 12) {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.surface).frame(width: 84, height: 84)
                    VStack(alignment: .leading, spacing: 8) { Bone(width: 90, height: 11); Bone(height: 14); Bone(width: 80, height: 16) }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(T.line, lineWidth: 1))
            }
        }
        .shimmer()
    }
}

/// Общая страница: блоки-карточки со строками (настройки, статистика, документы).
struct SkeletonPage: View {
    var blocks = 3
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(0..<blocks, id: \.self) { i in
                VStack(alignment: .leading, spacing: 10) {
                    Bone(width: [140, 180, 120][i % 3], height: 16, radius: 7)
                    Bone(height: 12)
                    Bone(width: 220, height: 12)
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(T.line, lineWidth: 1))
            }
        }
        .padding(.top, 14)
        .shimmer()
    }
}

import SwiftUI

/// 21.12, мягкий стиль: шапка шторки — слева и справа приподнятые капсулы, название по центру.
/// Вместо системной панели (белые «стеклянные» кнопки) — те же кнопки, что на экранах.
struct SoftSheetHeader: View {
    let title: String
    var left: (title: String, action: () -> Void)? = nil
    var right: (title: String, action: () -> Void)? = nil

    var body: some View {
        // 21.12: кнопки по краям в слотах одной ширины, заголовок — между ними по центру и не залезает под кнопки
        // (раньше ZStack: «Пожаловаться» обрезалось «Отправить», «Предложить цену» налезало на «Отмена»).
        HStack(spacing: 8) {
            ZStack(alignment: .leading) { button(left, .soft); button(right, .accent).hidden() }
            Text(title).font(.on(18, .bold)).foregroundStyle(T.text).lineLimit(1).minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity)
            ZStack(alignment: .trailing) { button(right, .accent); button(left, .soft).hidden() }
        }
        .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 10)
    }

    @ViewBuilder private func button(_ b: (title: String, action: () -> Void)?, _ kind: TButton.Kind) -> some View {
        if let b { Button(b.title, action: b.action).buttonStyle(TButton(kind: kind, height: 40, full: false)).fixedSize() }
    }
}

/// Подпись раздела над панелью шторки.
struct SoftSectionTitle: View {
    let text: String
    var body: some View {
        Text(text).font(.on(14, .bold)).foregroundStyle(T.muted).padding(.leading, 6).padding(.top, 14).padding(.bottom, 8)
    }
}

/// Строка-выбор внутри панели: подпись слева, значение кобальтом и стрелки справа; список — системное меню.
struct SoftMenuRow<Content: View>: View {
    let label: String
    let value: String
    @ViewBuilder let menu: () -> Content
    var body: some View {
        Menu { menu() } label: {
            HStack(spacing: 8) {
                Text(label).font(.on(16)).foregroundStyle(T.text)
                Spacer(minLength: 8)
                Text(value).font(.on(16, .semibold)).foregroundStyle(T.accent).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .bold)).foregroundStyle(T.accent)
            }
            .padding(.vertical, 15).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Тонкий разделитель строк внутри панели.
struct SoftDivider: View {
    var body: some View { T.line.frame(height: 1) }
}

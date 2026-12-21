import SwiftUI

/// 21.12, мягкий стиль: шапка шторки — слева и справа приподнятые капсулы, название по центру.
/// Вместо системной панели (белые «стеклянные» кнопки) — те же кнопки, что на экранах.
struct SoftSheetHeader: View {
    let title: String
    var left: (title: String, action: () -> Void)? = nil
    var right: (title: String, action: () -> Void)? = nil

    var body: some View {
        ZStack {
            Text(title).font(.on(18, .bold)).foregroundStyle(T.text)
            HStack {
                if let left { Button(left.title, action: left.action).buttonStyle(TButton(kind: .soft, height: 40, full: false)) }
                Spacer()
                if let right { Button(right.title, action: right.action).buttonStyle(TButton(kind: .accent, height: 40, full: false)) }
            }
        }
        .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 10)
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

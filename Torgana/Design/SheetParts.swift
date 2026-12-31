import SwiftUI

// Части шторок «Почему снимаете?», «Вход и безопасность», «Изменить почту»: одна белая карточка, заголовок, песочная подсказка, тихая кнопка.

/// Белая карточка со строками; между строками — SoftDivider.
struct SoftGroup<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(spacing: 0) { content() }
            .padding(.horizontal, 18).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(T.raisedSm))
    }
}

struct SheetTitle: View {
    let title: String
    let sub: Text
    init(_ title: String, _ sub: String) { self.init(title, Text(sub)) }
    init(_ title: String, _ sub: Text) { self.title = title; self.sub = sub }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.on(24, .heavy)).foregroundStyle(T.text).accessibilityAddTraits(.isHeader)
            sub.font(.on(15)).foregroundStyle(T.muted).lineSpacing(2)
        }
        .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4).padding(.bottom, 2)
    }
}

struct SandNote: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.on(14.5, .semibold)).foregroundStyle(T.text).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Soft.sand.fill))
    }
}

struct QuietButton: View {
    let title: String
    var tint = T.muted
    let action: () -> Void
    init(_ title: String, tint: Color = T.muted, action: @escaping () -> Void) { self.title = title; self.tint = tint; self.action = action }
    var body: some View {
        Button(title, action: action).font(.on(15, .semibold)).foregroundStyle(tint).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()).buttonStyle(.plain)
    }
}

/// Поле шторки: белое, с тонкой рамкой; в работе — синей.
struct SheetField: ViewModifier {
    var on = false
    func body(content: Content) -> some View {
        content.font(.on(16.5, .medium)).foregroundStyle(T.text).padding(.horizontal, 18).frame(minHeight: 54)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.card))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(on ? T.accent : T.line, lineWidth: on ? 2 : 1))
    }
}

/// Код из письма: шесть клеток поверх одного поля — работают вставка и подстановка кода с клавиатуры.
struct CodeCells: View {
    @Binding var code: String
    var bad = false
    @FocusState.Binding var focus: Bool

    var body: some View {
        ZStack {
            HStack(spacing: 8) {
                ForEach(0..<6, id: \.self) { i in
                    let on = focus && i == min(code.count, 5)
                    Text(i < code.count ? String(Array(code)[i]) : " ").font(.on(26, .heavy)).monospacedDigit().foregroundStyle(T.text).minimumScaleFactor(0.5).lineLimit(1)
                        .frame(maxWidth: .infinity).frame(height: 60)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(bad ? T.dangerSoft : T.card))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(on ? T.accent : bad ? T.danger : T.line, lineWidth: on ? 2 : 1))
                }
            }
            .accessibilityHidden(true)
            TextField("", text: $code).keyboardType(.numberPad).textContentType(.oneTimeCode).focused($focus)
                .foregroundStyle(.clear).tint(.clear).frame(maxWidth: .infinity).frame(height: 60).contentShape(Rectangle())
                .accessibilityLabel("Код из письма").accessibilityIdentifier("mail-code")
                .onChange(of: code) { _, v in let d = String(v.filter(\.isNumber).prefix(6)); if d != v { code = d } }
        }
    }
}

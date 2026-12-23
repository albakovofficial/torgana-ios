import SwiftUI

// Общие части экранов входа (дизайн по видео владельца, палитра Торганы; на сайте — .auth в app.css):
// карточка, шапка «знак на белой плитке + заголовок и пояснение», подпись над полем, главная кнопка.

/// Карточка: заливка, тонкая рамка, скругление 26. Синих свечений и цветных теней нет.
struct AuthCard<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) { content() }
            .padding(.horizontal, 20).padding(.vertical, 24)
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(T.raised)
                .shadow(color: Color(hex: 0x101318).opacity(0.05), radius: 20, y: 10))   // 1.4: без рамки, мягкая тень (вариант 1 владельца)
    }
}

/// Шапка карточки (1.4, вариант 1 владельца 14.12): знак на белой плитке, под ним по центру заголовок и пояснение.
struct AuthHead: View {
    let title: String
    let sub: String

    var body: some View {
        VStack(spacing: 14) {
            BrandTile(size: 64)
                .overlay(RoundedRectangle(cornerRadius: 64 * 0.225, style: .continuous).strokeBorder(Color.black.opacity(0.06), lineWidth: 1))
            VStack(spacing: 4) {
                Text(title).font(.on(28, .heavy)).foregroundStyle(T.text).kerning(-0.6)
                Text(sub).font(.on(15)).foregroundStyle(T.muted).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 6)
    }
}

/// Подпись над полем.
struct Labeled<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.on(14, .semibold)).foregroundStyle(T.text2)
            content()
        }
    }
}

/// Главная кнопка: прямоугольник со скруглением и синий градиент; выключенная — серая.
struct AuthCTAStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.on(16.5, .bold)).foregroundStyle(enabled ? Color.white : T.muted)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(enabled ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0x3654D6), Color(hex: 0x2A47C9)], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(T.surface2)))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(.white.opacity(enabled ? 0.18 : 0), lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.2), value: enabled)
    }
}

/// Полоски шагов сверху: текущий — длинный синий, пройденные — бледно-синие.
struct AuthSteps: View {
    let step: Int

    var body: some View {
        HStack(spacing: 5) {
            ForEach(1...3, id: \.self) { i in
                Capsule().fill(i == step ? T.accent : i < step ? T.accent.opacity(0.45) : T.line)
                    .frame(width: i == step ? 24 : 8, height: 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, -6).padding(.bottom, 4)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: step)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Шаг \(step) из 3")
    }
}

/// Кнопка, которая сжимается в кружок: «Продолжить» → прыгающие точки → зелёная галочка (как на сайте, forgot.js).
struct MorphButton: View {
    enum Phase: Equatable { case idle, busy, ok }
    let title: String
    let phase: Phase
    let enabled: Bool
    let action: () -> Void
    @State private var hop = false

    var body: some View {
        GeometryReader { g in
            Button(action: action) {
                ZStack {
                    Text(title).opacity(phase == .idle ? 1 : 0)
                    HStack(spacing: 4) {
                        ForEach(0..<3, id: \.self) { i in
                            Circle().frame(width: 6, height: 6)
                                .offset(y: hop ? -5 : 0)
                                .animation(.easeInOut(duration: 0.3).repeatForever().delay(Double(i) * 0.12), value: hop)
                        }
                    }
                    .opacity(phase == .busy ? 1 : 0)
                    Path { p in p.move(to: CGPoint(x: 6, y: 12.5)); p.addLine(to: CGPoint(x: 10, y: 16.5)); p.addLine(to: CGPoint(x: 18, y: 8)) }
                        .trim(from: 0, to: phase == .ok ? 1 : 0)
                        .stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                        .frame(width: 24, height: 24)
                        .animation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.3).delay(0.12), value: phase)
                }
                .font(.on(16.5, .bold)).foregroundStyle(enabled || phase != .idle ? Color.white : T.muted)
                .frame(width: phase == .idle ? g.size.width : 54, height: 52)
                .background(RoundedRectangle(cornerRadius: phase == .idle ? 13 : 26, style: .continuous).fill(fill))
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .disabled(!enabled || phase != .idle)
        }
        .frame(height: 52)
        .animation(.timingCurve(0.2, 0.9, 0.25, 1, duration: 0.45), value: phase)
        .animation(.easeOut(duration: 0.2), value: enabled)
        .onChange(of: phase) { _, p in hop = p == .busy }
    }

    private var fill: AnyShapeStyle {
        if phase == .ok { return AnyShapeStyle(T.good) }
        if enabled || phase != .idle { return AnyShapeStyle(LinearGradient(colors: [Color(hex: 0x3654D6), Color(hex: 0x2A47C9)], startPoint: .top, endPoint: .bottom)) }
        return AnyShapeStyle(T.surface2)
    }
}

// MARK: - Поле с значком: подсветка при вводе, «глазок» у пароля

struct AuthField: View {
    var icon: String?
    /// 1.4 (вариант 1 владельца, 14.12): подпись внутри поля, над вводом.
    var label: String? = nil
    let placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    var secure = false
    var content: UITextContentType? = nil
    @State private var shown = false
    @FocusState private var focused: Bool

    init(icon: String? = nil, label: String? = nil, placeholder: String, text: Binding<String>, keyboard: UIKeyboardType = .default, secure: Bool = false,
         content: UITextContentType? = nil) {
        self.icon = icon
        self.label = label
        self.placeholder = placeholder
        _text = text
        self.keyboard = keyboard
        self.secure = secure
        self.content = content
    }

    var body: some View {
        HStack(spacing: 12) {
            if let icon { Image(systemName: icon).font(.system(size: 17)).foregroundStyle(focused ? T.accent : T.faint).frame(width: 22) }
            VStack(alignment: .leading, spacing: 1) {
                if let label { Text(label).font(.on(11.5, .semibold)).foregroundStyle(T.muted) }
                Group {
                    if secure && !shown { SecureField(placeholder, text: $text) } else { TextField(placeholder, text: $text) }
                }
                .focused($focused)
                .keyboardType(keyboard)
                .textContentType(content)
                .textInputAutocapitalization(keyboard == .emailAddress || secure ? .never : .words)
                .autocorrectionDisabled()
                .font(.on(16.5)).foregroundStyle(T.text)
            }
            if secure {
                Button { shown.toggle() } label: {
                    Image(systemName: shown ? "eye.slash" : "eye").font(.system(size: 16)).foregroundStyle(T.faint)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(shown ? "Скрыть пароль" : "Показать пароль")
            }
        }
        .padding(.horizontal, label == nil ? 16 : 13).padding(.top, label == nil ? 0 : 4).frame(height: label != nil ? 58 : icon == nil ? 50 : 56)
        .background(RoundedRectangle(cornerRadius: label == nil ? 13 : 16, style: .continuous).fill(label != nil && focused ? T.card : T.surface))
        .overlay(RoundedRectangle(cornerRadius: label == nil ? 13 : 16, style: .continuous)
            .strokeBorder(focused ? T.accent.opacity(label == nil ? 0.55 : 1) : .clear, lineWidth: 1.5))
        .animation(.easeOut(duration: 0.15), value: focused)
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }
}

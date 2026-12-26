import SwiftUI

// Мелочи экрана входа: нажатие круглой кнопки и переключатель темы. Карточка — FigureCard.swift.

/// Нажатие — кнопка мягко вдавливается.
struct AuthPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// Тема прямо на экране входа (как на видео): солнце / луна. Меняется плавно — окна перекрашиваются растворением.
struct AuthThemePill: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 4) {
            item("sun.max", .light)
            item("moon", .dark)
        }
        .padding(4)
        .background(Capsule().fill(T.sunken))
    }

    private func item(_ icon: String, _ s: ColorScheme) -> some View {
        Button {
            guard scheme != s else { return }
            Haptic.select()
            UserDefaults.standard.set(s == .dark ? "dark" : "light", forKey: "theme")
            let style: UIUserInterfaceStyle = s == .dark ? .dark : .light
            for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                for w in scene.windows { UIView.transition(with: w, duration: 0.4, options: .transitionCrossDissolve) { w.overrideUserInterfaceStyle = style } }
            }
        } label: {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(scheme == s ? T.text : T.faint)
                .frame(width: 34, height: 30)
                .background { if scheme == s { Capsule().fill(T.raisedSm) } }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(s == .dark ? "Тёмная тема" : "Светлая тема")
    }
}

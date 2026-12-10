import SwiftUI

// «Пора обновиться» — вариант E «Стекло» (выбор владельца 10 декабря): насыщенный фирменный фон, по центру матовая
// стеклянная карточка, значок выходит за её верхний край, «ВЕРСИЯ 1.3», «Пора обновиться», «Новая версия уже в App Store.
// Обновите, чтобы продолжить.» и одна кнопка «Обновить» → App Store. Закрыть нельзя.
struct UpdateView: View {
    let release: UpdateCheck.Release
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL

    var body: some View {
        let dark = scheme == .dark
        ZStack {
            background(dark: dark)
            VStack(spacing: 18) {
                tile.padding(.top, -86)
                Text("ВЕРСИЯ \(release.version)")
                    .font(.on(12.5, .bold)).kerning(1.75)
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(.top, 4)
                Text("Пора обновиться")
                    .font(.on(30, .heavy)).kerning(-0.9)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
                    .padding(.top, -6)
                Text("Новая версия уже в App Store.\nОбновите, чтобы продолжить.")
                    .font(.on(16)).lineSpacing(3)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.86))
                    .padding(.top, -6)
                Button {
                    Haptic.select()
                    openURL(release.url)
                } label: {
                    Text("Обновить")
                        .font(.on(17, .bold))
                        .foregroundStyle(Color(red: 0.12, green: 0.31, blue: 0.85))
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .background(Capsule().fill(.white))
                        .shadow(color: .black.opacity(0.25), radius: 15, y: 12)
                }
                .buttonStyle(CardPress())
                .padding(.top, 8)
            }
            .padding(.horizontal, 24).padding(.top, 34).padding(.bottom, 26)
            .background {
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .fill(.white.opacity(dark ? 0.08 : 0.16))
                    .background(.ultraThinMaterial.opacity(0.35), in: RoundedRectangle(cornerRadius: 34, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 34, style: .continuous).strokeBorder(.white.opacity(dark ? 0.16 : 0.38), lineWidth: 1))
                    .shadow(color: Color(red: 0.04, green: 0.05, blue: 0.16).opacity(0.35), radius: 40, y: 30)
            }
            .padding(.horizontal, 22)
            .padding(.top, 40)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .statusBarHidden(true)   // тёмные часы на синем фоне — некрасиво; экран и так на весь дисплей
    }

    /// Значок приложения с глянцем.
    private var tile: some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(LinearGradient(colors: [.white, Color(red: 0.93, green: 0.95, blue: 0.98)], startPoint: .top, endPoint: .bottom))
            .overlay(BrandMark(width: 52))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(LinearGradient(colors: [.white.opacity(0.9), .white.opacity(0)], startPoint: .topLeading, endPoint: .center)).opacity(0.6))
            .frame(width: 104, height: 104)
            .shadow(color: Color(red: 0.12, green: 0.35, blue: 0.94).opacity(0.3), radius: 30, y: 24)
            .accessibilityHidden(true)
    }

    /// Фон-«сетка»: синий, коралл и фиолет пятнами на глубоком синем.
    private func background(dark: Bool) -> some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                (dark ? Color(red: 0.05, green: 0.07, blue: 0.19) : Color(red: 0.18, green: 0.31, blue: 0.85))
                RadialGradient(colors: [dark ? Color(red: 0.18, green: 0.36, blue: 0.86) : Color(red: 0.36, green: 0.55, blue: 1), .clear],
                               center: .topLeading, startRadius: 0, endRadius: w * 1.1)
                RadialGradient(colors: [dark ? Color(red: 0.72, green: 0.26, blue: 0.23) : Color(red: 1, green: 0.42, blue: 0.37), .clear],
                               center: UnitPoint(x: 1, y: 0.3), startRadius: 0, endRadius: w * 0.85)
                RadialGradient(colors: [dark ? Color(red: 0.29, green: 0.21, blue: 0.72) : Color(red: 0.48, green: 0.38, blue: 1), .clear],
                               center: UnitPoint(x: 0.3, y: 1), startRadius: 0, endRadius: h * 0.6)
            }
        }
        .ignoresSafeArea()
    }
}

import SwiftUI

// Экраны подтверждения возраста (вариант C «18+», решение 8 декабря): первый — крупное «18+» в переливе
// синий → коралл и логотип одной строкой; дальше «Возраст подтверждён», «Без подтверждения нельзя», «Торгана — с 18 лет».
// Окно «Поделиться возрастом» между ними — системное, его рисует iOS. Логика — Native/AgeCheck.swift.
struct AgeGateView: View {
    @ObservedObject var check: AgeCheck

    var body: some View {
        Group {
            switch check.stage {
            case .ask, .checking: ask
            case .ok:
                result(title: "Возраст подтверждён", text: "Спасибо! Больше спрашивать не будем — можно продолжать.") { okIcon } button: {
                    Button("Перейти к объявлениям") { check.finish() }.buttonStyle(TButton(kind: .accent, height: 56))
                }
            case .declined:
                result(title: "Без подтверждения нельзя",
                       text: "В вашем штате Торгана доступна только тем, кто подтвердил, что ему есть 18. Если передумаете, поделитесь возрастом — это займёт пару секунд.") {
                    shieldIcon
                } button: {
                    continueButton("Поделиться возрастом")
                }
            case .minor:
                // Кнопки нет: дальше пути нет, экран остаётся, пока возраст не изменится.
                result(title: "Торгана — с 18 лет",
                       text: "По закону вашего штата приложение доступно только взрослым. Будем рады видеть вас, когда вам исполнится 18.") {
                    minorIcon
                } button: { EmptyView() }
            case .hidden: EmptyView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(T.bg.ignoresSafeArea())
        .animation(.easeOut(duration: 0.25), value: check.stage)
    }

    // MARK: первый экран — «18+»
    private var ask: some View {
        VStack(alignment: .leading, spacing: 0) {
            BrandWordmark(size: 26)
                .padding(.top, 24)
            Text("18+")
                .font(.custom(Onest.name(.heavy), fixedSize: 168))
                .kerning(-10)
                .foregroundStyle(LinearGradient(colors: [T.brandBlue, Color(hex: 0x5B47F0), T.brandSmile],
                                                startPoint: .topLeading, endPoint: .bottomTrailing))
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.top, 48)
                .accessibilityLabel("18 плюс")
            Text("Подтвердите,\nчто вам есть 18")
                .font(.on(30, .heavy)).foregroundStyle(T.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 20)
            Text("Так требует закон вашего штата. Один раз — и больше не спросим.")
                .font(.on(16)).foregroundStyle(T.text2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
            Spacer(minLength: 24)
            continueButton("Продолжить")
            Label("Возраст подтверждает Apple. Дату рождения мы не видим.", systemImage: "lock")
                .font(.on(13)).foregroundStyle(T.muted)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
                .padding(.top, 14)
        }
        .padding(.horizontal, 28).padding(.bottom, 20)
    }

    private func continueButton(_ title: String) -> some View {
        Button { Task { await check.request() } } label: {
            if check.stage == .checking { ProgressView().tint(.white) } else { Text(title) }
        }
        .buttonStyle(TButton(kind: .accent, height: 56))
        .disabled(check.stage == .checking)
    }

    // MARK: итоги
    private func result<I: View, B: View>(title: String, text: String, @ViewBuilder icon: () -> I, @ViewBuilder button: () -> B) -> some View {
        VStack(spacing: 0) {
            Spacer()
            icon()
            Text(title).font(.on(28, .heavy)).foregroundStyle(T.text).multilineTextAlignment(.center).padding(.top, 28)
            Text(text).font(.on(16)).foregroundStyle(T.text2).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            Spacer()
            Spacer()
            button()
        }
        .padding(.horizontal, 28).padding(.bottom, 20)
    }

    private var okIcon: some View {
        Circle().fill(T.accentSoft).frame(width: 112, height: 112)
            .overlay(Circle().fill(T.accentFill).frame(width: 72, height: 72)
                .overlay(Image(systemName: "checkmark").font(.system(size: 32, weight: .bold)).foregroundStyle(.white)))
            .accessibilityHidden(true)
    }

    private var shieldIcon: some View {
        Circle().fill(T.accentSoft).frame(width: 112, height: 112)
            .overlay(Image(systemName: "checkmark.shield").font(.system(size: 46, weight: .medium)).foregroundStyle(T.accent))
            .accessibilityHidden(true)
    }

    private var minorIcon: some View {
        Circle().fill(T.hot.opacity(0.14)).frame(width: 112, height: 112)
            .overlay(Text("18+").font(.on(34, .heavy)).foregroundStyle(T.hot))
            .accessibilityHidden(true)
    }
}

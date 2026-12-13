import SwiftUI
import AuthenticationServices

// Общее для экрана входа и шторки входа: градиентная шапка, плашки категорий, кнопка Apple,
// шторка входа для гостя и значок письма. 1.2: вход через Яндекс ID и VK ID убран (решение владельца 13 декабря).

// MARK: - Общее для экрана входа и шторки

/// Фирменный переход цвета шапки входа.
struct AuthGradient: View {
    var body: some View {
        LinearGradient(colors: [Color(hex: 0x4A85FF), Color(hex: 0x2F6BFF), Color(hex: 0x2450E6)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// «Стеклянные» плашки категорий на градиенте.
struct CategoryChips: View {
    var count = 7
    var size: CGFloat = 13.5
    private static let all: [(String, String)] = [("🚗", "Авто"), ("🏠", "Квартиры"), ("📱", "Электроника"), ("👟", "Одежда"),
                                                   ("🛋", "Для дома"), ("🔧", "Услуги"), ("🐾", "Животные")]
    var body: some View {
        FlowLayout(spacing: 8, center: true) {
            ForEach(Array(Self.all.prefix(count).enumerated()), id: \.offset) { i, c in
                Text("\(c.0) \(c.1)")
                    .font(.on(size, .semibold)).foregroundStyle(.white)
                    .padding(.horizontal, size - 0.5).frame(height: size * 2.5)
                    .background(Capsule().fill(.white.opacity(0.16)))
                    .overlay(Capsule().strokeBorder(.white.opacity(0.28), lineWidth: 1))
                    .rotationEffect(.degrees([-5, 3, -2, 4, -3, 2, -4][i]))
            }
        }
        .accessibilityHidden(true)
    }
}

/// «Продолжить с Apple» — широкая кнопка; под ней — согласие.
struct AuthButtons: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        VStack(spacing: 12) {
            Button { Task { await apple() } } label: {
                HStack(spacing: 8) {
                    Image(systemName: "apple.logo").font(.system(size: 19, weight: .medium))
                    Text("Продолжить с Apple").font(.on(16.5, .semibold))
                }
                .frame(maxWidth: .infinity).frame(height: 50).foregroundStyle(.white)
                .background(Capsule().fill(Color.black))
                .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Войти с Apple")
            Text("Входя через Apple, вы принимаете правила Торганы и обработку данных").font(.on(12)).foregroundStyle(T.faint)
                .frame(maxWidth: .infinity).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func apple() async {
        guard await AppleSignIn.shared.prefetchNonce() else { app.show(APIError.offline.message, bad: true); return }
        var body: [String: JSONValue]
        do { body = try await AppleSignIn.shared.authorize() } catch {
            if (error as? ASAuthorizationError)?.code != .canceled { app.show(error.userMessage("Apple не подтвердил вход — попробуйте ещё раз"), bad: true) }
            return
        }
        do {
            body["consent"] = .bool(true)
            _ = try await API.shared.post("/api/auth/apple", body, as: JSONValue.self)
            await Self.signedIn()
        } catch { app.fail(error, "Не получилось войти") }
    }

    /// Вошли: сессия — страницам сайта и в Связку ключей, профиль — родным экранам.
    @MainActor
    static func signedIn() async {
        Haptic.success()
        await CookieSync.shared.adoptNative()
        await AppState.shared.refreshMe()
    }
}

// MARK: - Шторка входа для гостя

struct LoginSheet: View {
    let ask: AppState.LoginAsk
    @State private var height: CGFloat = 440
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                CategoryChips(count: 4, size: 12.5).padding(.horizontal, 14).padding(.top, 26)
                Text(ask.title).font(.on(23, .heavy)).foregroundStyle(.white).multilineTextAlignment(.center).padding(.top, 16)
                Text(ask.text).font(.on(14.5)).foregroundStyle(.white.opacity(0.88)).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 5).padding(.horizontal, 22)
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 22)
            .background {
                AuthGradient().overlay(alignment: .topTrailing) {
                    Circle().fill(.white.opacity(0.08)).frame(width: 220, height: 220).offset(x: 70, y: -70)
                }
                .clipped()
            }
            VStack(spacing: 12) {
                AuthButtons()
                Button { open(.login) } label: { HStack(spacing: 10) { MailBadge(); Text("Войти по почте") } }
                    .buttonStyle(TButton(kind: .accent, height: 52))
                Button { open(.register) } label: {
                    (Text("Нет профиля? ").foregroundStyle(T.muted) + Text("Зарегистрироваться").foregroundStyle(T.accent).fontWeight(.bold))
                        .font(.on(15))
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
            .padding(18).padding(.bottom, 8)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }   // шторка — ровно по содержимому
        .frame(maxHeight: .infinity, alignment: .top)
        .background(T.card)
        .presentationDetents([.height(max(height, 300))])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(34)
        .onChange(of: app.me?.id) { _, id in if id != nil { dismiss() } }
        .task { await AppleSignIn.shared.prefetchNonce() }
    }

    /// Почта и пароль — на полном экране входа; шторка закрывается, начатое действие ждёт входа.
    private func open(_ mode: LoginView.Mode) {
        app.keepPending = true
        dismiss()
        Task { try? await Task.sleep(nanoseconds: 350_000_000); app.loginFull = mode }
    }
}

/// Значок на «Войти по почте» (решение 26.11, «A»): белая плашка, конверт в фирменном градиенте.
struct MailBadge: View {
    var body: some View {
        Image(systemName: "envelope.fill").font(.system(size: 15, weight: .semibold)).foregroundStyle(T.grad)
            .frame(width: 30, height: 30)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white))
    }
}

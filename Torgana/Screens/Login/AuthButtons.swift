import SwiftUI
import AuthenticationServices

// Общее для экрана входа: градиентная шапка и кнопка Apple. 1.2: вход через Яндекс ID и VK ID убран (13 декабря);
// 1.3: шторка входа для гостя, плашки категорий и значок письма удалены — гостю сразу экран входа (14 декабря).

// MARK: - Общее для экрана входа

/// Фирменный переход цвета шапки входа.
struct AuthGradient: View {
    var body: some View {
        LinearGradient(colors: [Color(hex: 0x3654D6), Color(hex: 0x2A47C9), Color(hex: 0x2A47C9)], startPoint: .topLeading, endPoint: .bottomTrailing)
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

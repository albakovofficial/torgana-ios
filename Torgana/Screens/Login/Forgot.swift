import SwiftUI

// «Забыли пароль?» — дизайн по видео владельца в палитре Торганы (как на сайте, forgot.js): три шага с полосками.
// 1) Почта: адрес похож на почту — в поле галочка, «Продолжить» оживает; нажали — кнопка сжимается в кружок
//    с прыгающими точками, затем зелёная галочка, экран мягко сменяется вторым шагом.
// 2) «Проверьте почту»: конверт, адрес со звёздочками, сколько действует ссылка, «Отправить ещё раз через 0:30».
// 3) Новый пароль по ссылке: полоска надёжности со словом, условия с галочками, «Пароли совпадают»;
//    затем «Пароль изменён» — круг с рисующейся галочкой и «Продолжить» («Входим…» и профиль).

/// Каркас: «‹», карточка по центру, снизу место под меню.
private struct ForgotPage<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageHeader()
                content().padding(.top, 18)
            }
            .padding(.horizontal, 16)
            TabBarSpace()
        }
        .scrollDismissesKeyboard(.interactively)
        .sitePage()
    }
}

/// Смена шага: старое тает и чуть уходит вверх, новое проявляется снизу.
private extension AnyTransition {
    static var step: AnyTransition {
        .asymmetric(insertion: .opacity.combined(with: .offset(y: 10)), removal: .opacity.combined(with: .offset(y: -8)))
    }
}

enum MailMask {
    /// d•••••i@gmail.com — адрес не целиком.
    static func masked(_ email: String) -> String {
        let parts = email.split(separator: "@", maxSplits: 1).map(String.init)
        guard parts.count == 2, let first = parts[0].first else { return email }
        let u = parts[0]
        if u.count <= 2 { return "\(first)•@\(parts[1])" }
        return "\(first)\(String(repeating: "•", count: min(6, u.count - 2)))\(u.last!)@\(parts[1])"
    }

    static func looksLikeMail(_ s: String) -> Bool {
        s.trimmingCharacters(in: .whitespaces).firstMatch(of: #/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/#) != nil
    }
}

struct ForgotView: View {
    @EnvironmentObject private var app: AppState
    @State private var email = ""
    @State private var phase: MorphButton.Phase = .idle
    @State private var error: String?
    @State private var sentTo: String?
    @State private var wait = 30
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ForgotPage {
            AuthCard {
                AuthSteps(step: sentTo == nil ? 1 : 2)
                if let to = sentTo { sent(to).transition(.step) } else { form.transition(.step) }
            }
            .animation(.easeInOut(duration: 0.3), value: sentTo)
        }
        .onAppear { if email.isEmpty { email = app.me?.email ?? "" } }
        .onReceive(tick) { _ in if sentTo != nil && wait > 0 { wait -= 1 } }
    }

    private var valid: Bool { MailMask.looksLikeMail(email) }

    private var form: some View {
        VStack(alignment: .leading, spacing: 16) {
            AuthHead(title: "Забыли пароль?", sub: "Не страшно. Укажите почту аккаунта — пришлём ссылку для нового пароля.")
            Labeled("Почта аккаунта") {
                AuthField(placeholder: "name@mail.ru", text: $email, keyboard: .emailAddress, content: .username)
                    .overlay(alignment: .trailing) {
                        Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(T.good)
                            .padding(.trailing, 16)
                            .scaleEffect(valid ? 1 : 0.4).opacity(valid ? 1 : 0)
                            .animation(.spring(response: 0.35, dampingFraction: 0.55), value: valid)
                            .allowsHitTesting(false)
                    }
            }
            if let error { Text(error).font(.on(14)).foregroundStyle(T.danger).fixedSize(horizontal: false, vertical: true) }
            MorphButton(title: "Продолжить", phase: phase, enabled: valid) { Task { await send() } }
            Button { app.loginFull = .login } label: {
                (Text("Вспомнили? ").foregroundStyle(T.muted) + Text("Войти").foregroundStyle(T.text).fontWeight(.bold)).font(.on(15))
            }
            .buttonStyle(.plain).frame(maxWidth: .infinity)
        }
    }

    private func sent(_ to: String) -> some View {
        VStack(spacing: 16) {
            EnvelopeFX()
            VStack(spacing: 6) {
                Text("Проверьте почту").font(.on(26, .heavy)).foregroundStyle(T.text)
                (Text("Отправили ссылку для нового пароля на ").foregroundStyle(T.muted) + Text(MailMask.masked(to)).foregroundStyle(T.text).fontWeight(.bold))
                    .font(.on(15)).multilineTextAlignment(.center)
            }
            VStack(spacing: 0) {
                Label("Ссылка действует 1 час", systemImage: "clock").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                Divider()
                Label("Не видно письма? Загляните в «Спам»", systemImage: "folder").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            .font(.on(14.5)).foregroundStyle(T.text)
            .padding(.horizontal, 16).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.surface))
            Button("Вернуться ко входу") { app.loginFull = .login }.buttonStyle(AuthCTAStyle())
            HStack(spacing: 6) {
                Text("Не пришло письмо?").foregroundStyle(T.muted)
                Button { Task { await resend(to) } } label: {
                    Label(wait > 0 ? String(format: "Отправить ещё раз через 0:%02d", wait) : "Отправить ещё раз", systemImage: "arrow.clockwise")
                        .font(.on(14, .bold)).monospacedDigit().foregroundStyle(wait > 0 ? T.text : T.accent)
                }
                .disabled(wait > 0)
            }
            .font(.on(14))
        }
        .frame(maxWidth: .infinity)
    }

    private func send() async {
        let addr = email.trimmingCharacters(in: .whitespaces).lowercased()
        error = nil
        phase = .busy
        let started = Date()
        do {
            _ = try await API.shared.post("/api/auth/forgot", ["email": addr], as: JSONValue.self)
            let left = 0.9 - Date().timeIntervalSince(started)
            if left > 0 { try? await Task.sleep(for: .seconds(left)) }
            phase = .ok
            Haptic.success()
            try? await Task.sleep(for: .milliseconds(650))
            wait = 30
            sentTo = addr
            phase = .idle
        } catch {
            phase = .idle
            self.error = error.userMessage()
        }
    }

    private func resend(_ to: String) async {
        do { _ = try await API.shared.post("/api/auth/forgot", ["email": to], as: JSONValue.self); wait = 30; app.show("Отправили ещё одно письмо") } catch { app.fail(error) }
    }
}

/// Новый пароль по ссылке из письма: ссылка действует час и один раз; после смены — вход и выход на других устройствах.
struct ResetView: View {
    let token: String
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @State private var valid: Bool?
    @State private var password = ""
    @State private var again = ""
    @State private var phase: MorphButton.Phase = .idle
    @State private var error: String?
    @State private var changed = false

    private static let rules: [(String, (String) -> Bool)] = [
        ("Не меньше 8 символов", { $0.count >= 8 }),
        ("Заглавная буква", { $0.rangeOfCharacter(from: .uppercaseLetters) != nil }),
        ("Цифра", { $0.rangeOfCharacter(from: .decimalDigits) != nil }),
        ("Спецсимвол — желательно", { $0.rangeOfCharacter(from: CharacterSet.alphanumerics.inverted) != nil })]

    private var met: [Bool] { Self.rules.map { $0.1(password) } }
    private var ready: Bool { met[0] && met[1] && met[2] && !again.isEmpty && again == password }

    var body: some View {
        ForgotPage {
            AuthCard {
                if changed { done.transition(.step) } else { content.transition(.step) }
            }
            .animation(.easeInOut(duration: 0.3), value: changed)
        }
        .task {
            guard valid == nil else { return }
            let r: JSONValue? = try? await API.shared.get("/api/auth/reset", query: ["token": token])
            if case .bool(let ok) = r?["valid"] ?? .null { valid = ok } else { valid = false }
        }
    }

    @ViewBuilder private var content: some View {
        switch valid {
        case .none:
            AuthHead(title: "Новый пароль", sub: "Проверяем ссылку…")
            LoadingView()
        case .some(false):
            AuthHead(title: "Ссылка устарела", sub: "Она действует 1 час и срабатывает один раз. Запросите новую — это займёт минуту.")
            Button("Получить новую ссылку") { nav.push(.forgot) }.buttonStyle(AuthCTAStyle())
        case .some(true):
            AuthSteps(step: 3)
            AuthHead(title: "Новый пароль", sub: "Придумайте надёжный пароль. После смены мы выйдем из аккаунта на других устройствах.")
            Labeled("Новый пароль") {
                VStack(alignment: .leading, spacing: 10) {
                    PasswordFX(placeholder: "Придумайте пароль", text: $password, phase: .idle, content: .newPassword)
                    meter
                    checklist
                }
            }
            Labeled("Ещё раз") {
                VStack(alignment: .leading, spacing: 8) {
                    PasswordFX(placeholder: "Повторите пароль", text: $again, phase: .idle, content: .newPassword)
                    if !again.isEmpty && (again == password || again.count >= password.count) {
                        Label(again == password ? "Пароли совпадают" : "Пароли не совпадают", systemImage: again == password ? "checkmark" : "xmark")
                            .font(.on(13, .semibold)).foregroundStyle(again == password ? T.good : T.danger)
                    }
                }
            }
            if let error { Text(error).font(.on(14)).foregroundStyle(T.danger).fixedSize(horizontal: false, vertical: true) }
            MorphButton(title: "Сохранить пароль", phase: phase, enabled: ready) { Task { await save() } }
        }
    }

    /// Полоска из четырёх частей и слово справа: «Слабый · Средний · Хороший · Надёжный».
    private var meter: some View {
        let n = password.isEmpty ? 0 : met.filter { $0 }.count
        let color: Color = n <= 1 ? T.danger : n == 2 ? Color(hex: 0xD97706) : T.good
        return HStack(spacing: 10) {
            HStack(spacing: 6) { ForEach(0..<4, id: \.self) { i in Capsule().fill(i < n ? color : T.line).frame(height: 5) } }
            Text(["", "Слабый", "Средний", "Хороший", "Надёжный"][n]).font(.on(12.5, .bold)).foregroundStyle(color)
                .frame(width: 74, alignment: .trailing)
        }
        .animation(.easeOut(duration: 0.25), value: n)
    }

    private var checklist: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(Self.rules.enumerated()), id: \.offset) { i, rule in
                let on = met[i]
                HStack(spacing: 8) {
                    Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(.white)
                        .frame(width: 18, height: 18).background(Circle().fill(on ? T.good : T.line))
                        .scaleEffect(on ? 1 : 0.75)
                    Text(rule.0).font(.on(13.5)).foregroundStyle(on ? T.text : T.muted)
                }
                .animation(.spring(response: 0.35, dampingFraction: 0.55), value: on)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var done: some View {
        VStack(spacing: 0) {
            BigCheck().padding(.top, 8)
            Text("Пароль изменён").font(.on(26, .heavy)).foregroundStyle(T.text).padding(.top, 22)
            Text("Вы уже вошли с новым паролем. На других устройствах мы вышли из аккаунта — там войдите заново.")
                .font(.on(15)).foregroundStyle(T.muted).multilineTextAlignment(.center).padding(.top, 6)
            Button("Продолжить") {
                Task {
                    await app.withVeil { await AuthButtons.signedIn() }
                    nav.open(path: "/profile")
                }
            }
            .buttonStyle(AuthCTAStyle())
            .padding(.top, 22)
        }
        .frame(maxWidth: .infinity)
    }

    private func save() async {
        error = nil
        phase = .busy
        let started = Date()
        do {
            _ = try await API.shared.post("/api/auth/reset", ["token": token, "password": password], as: JSONValue.self)
            let left = 0.9 - Date().timeIntervalSince(started)
            if left > 0 { try? await Task.sleep(for: .seconds(left)) }
            phase = .ok
            Haptic.success()
            try? await Task.sleep(for: .milliseconds(650))
            changed = true
        } catch {
            phase = .idle
            self.error = error.userMessage()
        }
    }
}

/// Большой зелёный круг: появляется с отскоком, галочка рисуется, вокруг расходится кольцо.
private struct BigCheck: View {
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().strokeBorder(T.good.opacity(0.4), lineWidth: 2).frame(width: 112, height: 112)
                .scaleEffect(on ? 1.25 : 0.85).opacity(on ? 0 : 1)
                .animation(.easeOut(duration: 0.8).delay(0.35), value: on)
            Circle().fill(T.good).frame(width: 92, height: 92)
                .scaleEffect(on ? 1 : 0.3).opacity(on ? 1 : 0)
                .animation(.spring(response: 0.5, dampingFraction: 0.55), value: on)
            Path { p in p.move(to: CGPoint(x: 6, y: 12.5)); p.addLine(to: CGPoint(x: 10, y: 16.5)); p.addLine(to: CGPoint(x: 18, y: 8)) }
                .trim(from: 0, to: on ? 1 : 0)
                .stroke(.white, style: StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round))
                .frame(width: 24, height: 24).scaleEffect(46 / 24)
                .animation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.4).delay(0.3), value: on)
        }
        .frame(width: 112, height: 112)
        .accessibilityHidden(true)
        .onAppear { if reduceMotion { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { on = true } } else { on = true } }
    }
}

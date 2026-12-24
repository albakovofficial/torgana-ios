import SwiftUI

// Вход и регистрация 2.2 (23.12, выбор владельца по видео «The Softest Login UI», палитра Торганы, «максимально плавно»):
// мягкая карточка, «Вход / Регистрация», кольцо вокруг знака с крутящейся оранжевой полосой, одно поле за раз,
// круглая кнопка «дальше» с крутилкой, пока ждём сервер, точки шагов. Вход: почта → пароль (→ код, если почта не
// подтверждена). Регистрация: имя → почта → пароль с согласием → код из письма. Успех — полоса замыкается, галочка,
// «Вы вошли»; через секунду наша загрузка «Открываем Торгану» (вуаль, Design/Veil.swift) — и приложение открыто.
// Части — AuthFlowParts.swift. Шторки «Войдите, чтобы…» нет (1.3): гостю сразу этот экран.
struct LoginView: View {
    enum Mode { case login, register, code }
    enum Kind { case name, email, password, code }

    var start: Mode = .login
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @Environment(\.dismiss) private var dismiss
    @State private var register = false
    @State private var step = 0
    @State private var needCode = false
    @State private var dir: CGFloat = 1
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var code = ""
    @State private var consent = false
    @State private var busy = false
    @State private var doneAt: Date?
    @State private var errorAt: Date?
    @State private var error: String?
    @State private var shake: CGFloat = 0
    @State private var resendLeft = 0
    @State private var keyboard = false
    @State private var retryEnter = false   // вошли, но профиль не загрузился (нет сети) — кнопка «дальше» пробует снова
    @State private var doc: String?
    @FocusState private var focused: Bool
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private static let smooth = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.55)

    private var kinds: [Kind] { register ? [.name, .email, .password, .code] : needCode ? [.email, .password, .code] : [.email, .password] }
    private var kind: Kind { kinds[min(step, kinds.count - 1)] }

    var body: some View {
        GeometryReader { geo in
          ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 12)
                    card.padding(.horizontal, 18)
                    Color.clear.frame(height: 8).id("card-bottom")
                    if !keyboard && doneAt == nil {   // при клавиатуре — только карточка: поле, подсказки и кнопка помещаются над ней
                        VStack(spacing: 10) {
                            Text("или").font(.on(13, .semibold)).foregroundStyle(T.faint)
                            AuthButtons()
                        }
                        .padding(.horizontal, 18).padding(.top, 22)
                        .transition(.opacity)
                    }
                    Spacer(minLength: 24)
                }
                .frame(minHeight: geo.size.height - 70)
            }
            .scrollDismissesKeyboard(.interactively)
            .defaultScrollAnchor(.bottom)   // клавиатура или новые подсказки — низ карточки (кнопка) остаётся на виду
            .safeAreaInset(edge: .top) { topBar }
            // Клавиатура открылась (или сменился шаг при открытой) — карточку плавно приподнимаем так, чтобы поле,
            // подсказки, согласие и круглая кнопка были над клавиатурой; верх карточки уходит под край экрана.
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                withAnimation(.easeOut(duration: 0.25)) { keyboard = true }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
                withAnimation(Self.smooth) { proxy.scrollTo("card-bottom", anchor: .bottom) }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in withAnimation(.easeOut(duration: 0.25)) { keyboard = false } }
            .onChange(of: step) { _, _ in
                guard keyboard else { return }
                Task { try? await Task.sleep(for: .milliseconds(320)); withAnimation(Self.smooth) { proxy.scrollTo("card-bottom", anchor: .bottom) } }
            }
          }
        }
        .background(T.bg.ignoresSafeArea())
        // Загрузка «Открываем Торгану» — поверх экрана входа (он открыт поверх приложения, где вуаль своя, та же).
        .overlay { VeilOverlay() }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: Binding(get: { doc.map(DocLink.init) }, set: { doc = $0?.slug })) { d in
            DocView(slug: d.slug, close: { doc = nil }).presentationDragIndicator(.visible)
        }
        .onChange(of: app.me?.id) { _, id in if id != nil { app.loginFull = nil; dismiss() } }
        .onAppear { register = start == .register }   // клавиатура — с первого нажатия на поле: карточка видна целиком
        .onReceive(tick) { _ in if resendLeft > 0 { resendLeft -= 1 } }
        .task { await AppleSignIn.shared.prefetchNonce() }
        #if DEBUG
        .task { if UserDefaults.standard.bool(forKey: "autoAuth") { await autopilot() } }
        #endif
    }

    private var topBar: some View {
        HStack {
            Button { back() } label: {
                Image(systemName: step > 0 && doneAt == nil ? "chevron.left" : "xmark").font(.system(size: 16, weight: .bold)).foregroundStyle(T.text)
                    .frame(width: 42, height: 42).background(Circle().fill(T.raisedSm))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(AuthPressStyle())
            .accessibilityLabel(step > 0 ? "Назад" : "Закрыть")
            Spacer()
            AuthThemePill()
        }
        .padding(.horizontal, 18).padding(.top, 6).padding(.bottom, 4)
        .background(T.bg)
    }

    private var card: some View {
        VStack(spacing: 0) {
            AuthSeg(register: register) { r in pickMode(r) }
            AuthRing(doneAt: doneAt, errorAt: errorAt).padding(.top, 26).padding(.bottom, 18)
            ZStack {
                VStack(spacing: 4) {
                    Text(head.0).font(.on(27, .heavy)).foregroundStyle(T.text).kerning(-0.4)
                    Text(head.1).font(.on(14.5, .medium)).foregroundStyle(T.muted).lineLimit(1).minimumScaleFactor(0.8)
                }
                .id(head.0 + head.1)
                .transition(.asymmetric(insertion: .offset(y: 12).combined(with: .opacity), removal: .offset(y: -12).combined(with: .opacity)))
            }
            .frame(height: 62).clipped()
            ZStack {
                field(kind)
                    .id("\(register)-\(step)-\(kind)")
                    .transition(.asymmetric(insertion: .modifier(active: AuthSlide(x: 60 * dir, on: true), identity: AuthSlide(x: 0, on: false)),
                                            removal: .modifier(active: AuthSlide(x: -60 * dir, on: true), identity: AuthSlide(x: 0, on: false))))
            }
            .modifier(AuthShake(travel: shake))
            .padding(.top, 14)
            extra.padding(.top, 8)
            AuthDots(count: kinds.count, current: step).padding(.top, 12).padding(.bottom, 18)
            AuthGoButton(busy: busy) { Task { await next() } }
                .allowsHitTesting(!busy && (doneAt == nil || retryEnter))
        }
        .padding(.horizontal, 22).padding(.top, 18).padding(.bottom, 26)
        .background(RoundedRectangle(cornerRadius: 38, style: .continuous).fill(T.raised))
    }

    private var head: (String, String) {
        if doneAt != nil { return register ? ("Готово!", "Аккаунт создан") : ("Вы вошли", "Вход защищён") }
        if kind == .code { return (register ? "Создать аккаунт" : "Подтвердите почту", "Отправили код на \(email)") }
        return register ? ("Создать аккаунт", "Это займёт полминуты") : ("С возвращением", "Войдите в Торгану")
    }

    @ViewBuilder private func field(_ k: Kind) -> some View {
        switch k {
        case .name:
            AuthStepField(icon: "person", label: "Как вас зовут", placeholder: "Имя", text: $name, content: .givenName, focus: $focused, id: "auth-name") { go() }
        case .email:
            AuthStepField(icon: "envelope", label: "Почта", placeholder: "name@mail.ru", text: $email, keyboard: .emailAddress,
                          content: .username, focus: $focused, id: "auth-email") { go() }
        case .password:
            ZStack {
                // Связке ключей нужна почта рядом с паролем — тогда она предложит сохранить и подставить пароль.
                TextField("", text: .constant(email)).textContentType(.username).frame(width: 1, height: 1).opacity(0.01).accessibilityHidden(true)
                AuthStepField(icon: "lock", label: register ? "Придумайте пароль" : "Пароль", placeholder: register ? "Не короче 8 символов" : "Ваш пароль",
                              text: $password, content: register ? .newPassword : .password, secure: true, focus: $focused, id: "auth-password") { go() }
            }
        case .code:
            AuthCodeBoxes(code: $code, focus: $focused)
                .onChange(of: code) { _, v in if v.count == 6 && !busy { Task { try? await Task.sleep(for: .milliseconds(180)); await next() } } }
        }
    }

    /// Под полем: ошибка, «Забыли пароль?», правила пароля и согласие, «Отправить код ещё раз». Высота меняется плавно.
    private var extra: some View {
        VStack(spacing: 10) {
            if let error {
                Text(error).font(.on(13.5, .semibold)).foregroundStyle(T.danger).multilineTextAlignment(.center)
                    .transition(.opacity.combined(with: .offset(y: -4)))
            }
            if doneAt == nil { kindExtra }
        }
        .frame(minHeight: 30)
        .animation(Self.smooth, value: kind)
        .animation(.easeOut(duration: 0.25), value: error)
    }

    @ViewBuilder private var kindExtra: some View {
        Group {
            switch kind {
            case .password where register:
                HStack(spacing: 6) {
                    rule("8 символов", password.count >= 8)
                    rule("Заглавная", password.contains { $0.isUppercase })
                    rule("Цифра", password.contains { $0.isNumber })
                }
                consentRow
            case .password:
                Button("Забыли пароль?") { nav.push(.forgot); dismiss() }.font(.on(13.5, .semibold)).foregroundStyle(T.accent)
            case .code:
                Button(resendLeft > 0 ? "Отправить ещё раз через \(resendLeft) с" : "Отправить код ещё раз") { Task { await resend() } }
                    .font(.on(13.5, .semibold)).foregroundStyle(resendLeft > 0 ? T.faint : T.accent).disabled(resendLeft > 0)
            default: EmptyView()
            }
        }
    }

    private func rule(_ t: String, _ ok: Bool) -> some View {
        Text(t).font(.on(12.5, .bold)).foregroundStyle(ok ? T.good : T.faint)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Capsule().fill(T.surface))
            .animation(.easeOut(duration: 0.25), value: ok)
    }

    /// Согласие: квадратик — отдельная кнопка (нажатие по ссылке в тексте открывает документ, а не ставит галочку).
    private var consentRow: some View {
        HStack(alignment: .top, spacing: 10) {
            Button { consent.toggle(); Haptic.tap() } label: {
                Image(systemName: "checkmark").font(.system(size: 12, weight: .heavy)).foregroundStyle(.white)
                    .scaleEffect(consent ? 1 : 0.4).opacity(consent ? 1 : 0)
                    .frame(width: 22, height: 22)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(consent ? AnyShapeStyle(T.accentFill) : AnyShapeStyle(T.sunken)))
                    .frame(width: 44, height: 44).contentShape(Rectangle())   // палец попадает легко
                    .padding(-11)
                    .animation(.spring(response: 0.35, dampingFraction: 0.6), value: consent)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Согласен с правилами и на обработку персональных данных")
            .accessibilityValue(consent ? "отмечено" : "не отмечено")
            .accessibilityIdentifier("auth-consent")
            Text("Согласен с [правилами](torgana-doc://rules) и на [обработку персональных данных](torgana-doc://consent)")
                .font(.on(12.5, .medium)).foregroundStyle(T.muted).tint(T.accent).multilineTextAlignment(.leading)
                .environment(\.openURL, OpenURLAction { url in doc = url.host; return .handled })
        }
        .padding(.horizontal, 4)
    }

    // MARK: - Шаги

    private func go() { Task { await next() } }

    private func focusSoon(_ delay: Double = 0.42) {
        Task { try? await Task.sleep(for: .seconds(delay)); if doneAt == nil { focused = true } }
    }

    private func move(_ d: CGFloat, _ change: () -> Void) {
        dir = d
        error = nil
        withAnimation(Self.smooth) { change() }
        focusSoon()
    }

    private func pickMode(_ r: Bool) {
        guard r != register || doneAt != nil, !busy else { return }
        Haptic.select()
        doneAt = nil
        move(r ? 1 : -1) { register = r; step = 0; needCode = false; code = "" }
    }

    private func back() {
        guard doneAt == nil, !busy else { return }
        if step > 0 { move(-1) { step -= 1; if kind == .code { code = "" } } } else { dismiss() }
    }

    private func fail(_ text: String) {
        Haptic.error()
        errorAt = .now
        withAnimation(.easeOut(duration: 0.25)) { error = text }
        withAnimation(.linear(duration: 0.45)) { shake += 1 }
    }

    private func next() async {
        if doneAt != nil, retryEnter, !busy { await enter(); return }
        guard !busy, doneAt == nil else { return }
        switch kind {
        case .name:
            guard name.trimmingCharacters(in: .whitespaces).count >= 2 else { fail("Укажите имя"); return }
            move(1) { step += 1 }
        case .email:
            email = email.trimmingCharacters(in: .whitespaces)
            guard email.range(of: #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#, options: .regularExpression) != nil else { fail("Проверьте почту"); return }
            move(1) { step += 1 }
        case .password:
            if register {
                if let p = PasswordRule.problem(password) { fail(p); return }
                guard consent else { fail("Отметьте согласие с правилами и обработкой данных"); return }
            } else if password.isEmpty { fail("Введите пароль"); return }
            await call { register
                ? try await API.shared.post("/api/auth/register", RegisterBody(name: name.trimmingCharacters(in: .whitespaces), email: email, password: password, consent: true, src: "ios"))
                : try await API.shared.post("/api/auth/login", ["email": email, "password": password]) }
        case .code:
            guard code.count == 6 else { fail("Введите 6 цифр из письма"); return }
            await call { try await API.shared.post("/api/auth/code", ["email": email, "code": code]) }
        }
    }

    #if DEBUG
    /// Проверка на CI (-autoAuth YES, demo-server с AUTH_FLOW=1): экран сам проходит вход или регистрацию теми же шагами,
    /// что человек, — без виртуальной клавиатуры, которая на медленном Mac теряет буквы. Итог видно по запросам к серверу.
    private func autopilot() async {
        let pause = { try? await Task.sleep(for: .seconds(1.2)) }
        await pause()
        if start == .register {
            name = "Анна"; await next(); await pause()
            email = "anna.\(Int(Date().timeIntervalSince1970))@test.local"; await next(); await pause()
            password = "Password123"; await next(); await pause()   // без согласия дальше не пускает
            guard error != nil else { return }
            consent = true; await next(); await pause()
            if kind == .code { code = "123456" }                    // шесть цифр — дальше само
        } else {
            email = "ivan@example.com"; await next(); await pause()
            password = "wrong-pass"; await next(); await pause()
            guard error != nil else { return }
            password = "Password123"; await next()
        }
    }
    #endif

    private struct AuthResult: Decodable { let needCode: Bool?; let email: String? }
    private struct RegisterBody: Encodable { let name: String; let email: String; let password: String; let consent: Bool; let src: String }

    /// Запрос к серверу под крутилкой кнопки: нужен код — шаг кода, иначе — успех.
    private func call(_ request: () async throws -> AuthResult) async {
        busy = true
        let started = Date()
        do {
            let r = try await request()
            let left = 0.7 - Date().timeIntervalSince(started)   // крутилка видна хотя бы мгновение — без мигания
            if left > 0 { try? await Task.sleep(for: .seconds(left)) }
            busy = false
            if r.needCode == true {
                if let e = r.email { email = e }
                resendLeft = 60
                code = ""
                move(1) { needCode = true; step = kinds.firstIndex(of: .code) ?? step + 1 }
                return
            }
            await succeed()
        } catch {
            busy = false
            if kind == .code { code = "" }
            fail(error.userMessage("Нет связи с Торганой — попробуйте ещё раз"))
        }
    }

    /// Успех: полоса замыкается, галочка, «Вы вошли»; через секунду — «Открываем Торгану» и главная.
    private func succeed() async {
        focused = false
        withAnimation(.easeOut(duration: 0.3)) { error = nil }
        doneAt = .now
        try? await Task.sleep(for: .seconds(1.25))
        await enter()
    }

    /// Открыть приложение: сессия — страницам сайта, профиль — с сервера. Профиль не пришёл (сеть моргнула) — ещё
    /// три попытки; не вышло — понятная ошибка, кнопка «дальше» пробует снова (вход уже выполнен, пароль не нужен).
    private func enter() async {
        retryEnter = false
        withAnimation(.easeOut(duration: 0.25)) { error = nil }
        await app.withVeil("Открываем Торгану") {
            await AuthButtons.signedIn()
            var tries = 0
            while app.me == nil && tries < 3 {
                tries += 1
                try? await Task.sleep(for: .seconds(1))
                await app.refreshMe()
            }
        }
        if app.me == nil {
            retryEnter = true
            fail("Не получилось открыть Торгану — проверьте интернет и нажмите ещё раз")
        } else {
            app.loginFull = nil
            dismiss()
        }
    }

    private func resend() async {
        do {
            let _: JSONValue = try await API.shared.post("/api/auth/code/resend", ["email": email])
            resendLeft = 60
            app.show("Отправили код ещё раз")
        } catch { fail(error.userMessage("Не получилось отправить код")) }
    }
}

/// Документ (правила, согласие) — родной экран в окне поверх входа.
private struct DocLink: Identifiable {
    let slug: String
    var id: String { slug }
}

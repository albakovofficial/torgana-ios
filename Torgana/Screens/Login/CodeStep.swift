import SwiftUI

// MARK: - Код из письма

// По видео владельца (14 декабря, сверено кадр в кадр; на сайте — public/assets/js/code.js):
// по центру значок письма, «Проверьте почту», почта плашкой; шесть клеток с рамкой фокуса, кнопка
// «Подтвердить → Проверяем… → Подтверждено», «Отправить снова через 0:59». Анимация — CodeCells.swift,
// после подтверждения — экран «Почта подтверждена» (VerifiedView) и «Продолжить».

/// Код из письма. Вход и регистрация — код из /api/auth/code/resend; подтверждение почты из настроек —
/// resend: /api/me/verify, без «Изменить почту» и без экрана «Почта подтверждена».
struct CodeStep: View {
    let email: String
    let back: () -> Void
    let done: () async -> Void
    var resendCode: (() async throws -> Void)?
    var canChange: Bool
    /// Своя проверка кода (1.92.0, «Забыли пароль?»): ответ сервера — в passed, без экрана «Почта подтверждена».
    var check: ((String) async throws -> JSONValue)?
    var passed: ((JSONValue) async -> Void)?
    var title = "Проверьте почту"
    var text = "Введите 6 цифр из письма — так мы убедимся, что почта ваша. Код действует 15 минут."
    var resendGap = 60
    @EnvironmentObject private var app: AppState
    @State private var code = ""
    @State private var busy = false
    @State private var wait = 60
    @State private var fx = CodeFx()
    @State private var button: CodeButton.State = .idle
    @State private var error: String?
    @State private var verified: String??          // имя для «Добро пожаловать» (nil — экран кода)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    init(email: String, back: @escaping () -> Void, done: @escaping () async -> Void,
         resendCode: (() async throws -> Void)? = nil, canChange: Bool = true) {
        self.email = email
        self.back = back
        self.done = done
        self.resendCode = resendCode
        self.canChange = canChange
    }

    /// Код для нового пароля: своя проверка и свой текст; верный код — сразу дальше (passed).
    init(email: String, title: String, text: String, wait: Int, back: @escaping () -> Void,
         resend: @escaping () async throws -> Void, check: @escaping (String) async throws -> JSONValue,
         passed: @escaping (JSONValue) async -> Void) {
        self.init(email: email, back: back, done: {}, resendCode: resend, canChange: true)
        self.check = check
        self.passed = passed
        self.title = title
        self.text = text
        self.resendGap = wait
        _wait = State(initialValue: wait)
    }

    var body: some View {
        ZStack {
            if let name = verified {
                VerifiedView(email: email, name: name, next: done)
                    .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 1.02)), removal: .opacity))
            } else {
                form.transition(.opacity)
            }
        }
        .background(T.bg.ignoresSafeArea())
    }

    private var form: some View {
        ScrollView {
            VStack(spacing: 0) {
                BackButton(action: back).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "envelope").font(.system(size: 24, weight: .semibold)).foregroundStyle(T.accent)
                    .frame(width: 56, height: 56).background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.accentSoft))
                    .padding(.top, 8)
                Text(title).font(.on(28, .heavy)).foregroundStyle(T.text).padding(.top, 14)
                Text(text)
                    .font(.on(15)).foregroundStyle(T.muted).multilineTextAlignment(.center).padding(.top, 6).padding(.horizontal, 10)
                Label(email, systemImage: "envelope").font(.on(14, .semibold)).foregroundStyle(T.text)
                    .labelStyle(EmailChip()).padding(.top, 14)
                ZStack {
                    TextField("", text: $code)
                        .keyboardType(.numberPad).textContentType(.oneTimeCode)
                        .focused($focused).opacity(0.02)
                        .onChange(of: code) { _, v in
                            let d = String(v.filter(\.isNumber).prefix(6))
                            if d != v { code = d }
                            if fx.bad && !d.isEmpty { fx.bad = false }
                            if !busy { button = d.count == 6 ? .ready : .idle }
                            if d.count == 6 { Task { await submit() } }
                        }
                    CodeCells(code: code, focused: focused, fx: fx).allowsHitTesting(false)
                }
                .frame(height: 172)
                .contentShape(Rectangle())
                .onTapGesture { focused = true }
                .padding(.top, 6)
                if let error {
                    Text(error).font(.on(14, .semibold)).foregroundStyle(T.danger).multilineTextAlignment(.center)
                        .padding(.horizontal, 14).padding(.vertical, 10).frame(maxWidth: .infinity)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.dangerSoft))
                        .padding(.bottom, 14)
                        .transition(.opacity)
                }
                CodeButton(state: button) { if code.count == 6 { Task { await submit() } } }
                resendLine.padding(.top, 16)
                if canChange {
                    Button("Изменить почту", action: back).font(.on(14.5, .semibold)).foregroundStyle(T.accent).padding(.top, 10)
                }
            }
            .padding(.horizontal, 22).padding(.top, 12).padding(.bottom, 30)
        }
        .onAppear { focused = true }
        .onReceive(tick) { _ in if wait > 0 { wait -= 1 } }
    }

    private var resendLine: some View {
        HStack(spacing: 6) {
            Text("Не пришло письмо?").foregroundStyle(T.muted)
            Button { Task { await resend() } } label: {
                Label(wait > 0 ? String(format: "Отправить снова через %d:%02d", wait / 60, wait % 60) : "Отправить снова", systemImage: "arrow.clockwise")
                    .font(.on(14, .bold)).monospacedDigit()
                    .foregroundStyle(wait > 0 ? T.text : T.accent)
            }
            .disabled(wait > 0)
        }
        .font(.on(14))
        .frame(maxWidth: .infinity)
    }

    private func submit() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        withAnimation(.easeOut(duration: 0.2)) { error = nil }
        focused = false
        button = .busy
        let slow = !reduceMotion
        if slow { fx.phase = .hex }
        let started = Date()
        var failure: Error?
        var name: String?
        var reply: JSONValue = .null
        do {
            if let check { reply = try await check(code) }
            else { reply = try await API.shared.post("/api/auth/code", ["email": email, "code": code], as: JSONValue.self) }
            name = reply["user"]?["name"]?.string
        } catch { failure = error }
        if slow, Date().timeIntervalSince(started) < 0.95 { try? await Task.sleep(for: .seconds(0.95 - Date().timeIntervalSince(started))) }
        if let failure {
            fx.phase = .row
            try? await Task.sleep(for: .milliseconds(slow ? 340 : 0))
            withAnimation(.linear(duration: 0.3)) { fx.bad = true }
            Haptic.impact(.medium)
            withAnimation(.easeOut(duration: 0.2)) { error = (failure as? LocalizedError)?.errorDescription ?? "Неверный код — проверьте цифры" }
            button = .idle
            code = ""
            focused = true
            return
        }
        withAnimation(.easeOut(duration: 0.25)) { button = .ok }
        if slow { await play() }
        Haptic.success()
        if let passed { await passed(reply); return }
        guard canChange else { await done(); return }
        withAnimation(.easeInOut(duration: reduceMotion ? 0.15 : 0.3)) { verified = .some(name) }
    }

    /// Верный код: диагонали одна за другой красят клетки, линии втягиваются, клетки слетаются в плитку, галочка.
    /// Время — как на сайте (code.js), от вспышки зелёной кнопки.
    private func play() async {
        var t = 0
        func at(_ ms: Int, _ change: (inout CodeFx) -> Void) async {
            if ms > t { try? await Task.sleep(for: .milliseconds(ms - t)); t = ms }
            change(&fx)
        }
        await at(0) { $0.lines[0] = true; $0.greens.insert(0) }
        await at(130) { $0.lines[1] = true; $0.greens.insert(1) }
        await at(200) { $0.greens.insert(3) }
        await at(260) { $0.lines[2] = true; $0.greens.insert(2) }
        await at(330) { $0.greens.insert(4) }
        await at(460) { $0.greens.insert(5) }
        await at(840) { $0.phase = .pull }
        await at(950) { $0.phase = .gather }
        await at(1180) { $0.phase = .win }
        await at(1600) { $0.phase = .tick }
        await at(2750) { _ in }
    }

    private func resend() async {
        do {
            if let resendCode { try await resendCode() }
            else { _ = try await API.shared.post("/api/auth/code/resend", ["email": email], as: JSONValue.self) }
            wait = resendGap
            app.show("Отправили новый код")
        } catch { app.fail(error) }
    }
}

/// Почта плашкой по центру.
private struct EmailChip: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 7) {
            configuration.icon.font(.system(size: 13, weight: .semibold)).foregroundStyle(T.accent)
            configuration.title.lineLimit(1).truncationMode(.middle)
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(Capsule().fill(T.surface))
    }
}

/// Кнопка под клетками: «Подтвердить» → вспышка и «Проверяем…» (белая со спиннером) → зелёная «Подтверждено».
struct CodeButton: View {
    enum State { case idle, ready, busy, ok }
    let state: State
    let action: () -> Void
    @SwiftUI.State private var sweep: CGFloat = -1

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                switch state {
                case .busy: ProgressView().tint(T.bg).controlSize(.small); Text("Проверяем…")
                case .ok: Image(systemName: "checkmark").font(.system(size: 15, weight: .heavy)); Text("Подтверждено")
                default: Text("Подтвердить")
                }
            }
            .font(.on(16, .bold))
            .foregroundStyle(state == .idle ? T.muted : state == .ok ? Color.white : T.bg)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background {
                ZStack {
                    if state == .ok {
                        LinearGradient(colors: [Color(hex: 0x3FD47A), Color(hex: 0x22A858)], startPoint: .top, endPoint: .bottom)
                    } else {
                        state == .idle ? T.surface2 : T.text
                    }
                    GeometryReader { g in
                        LinearGradient(colors: [.clear, .white.opacity(0.7), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: g.size.width * 0.6)
                            .offset(x: sweep * g.size.width)
                    }
                }
            }
            .clipShape(Capsule())
            .shadow(color: state == .ok ? Color(hex: 0x22A858).opacity(0.35) : .clear, radius: 12, y: 8)
        }
        .buttonStyle(.plain)
        .disabled(state != .ready)
        .animation(.easeOut(duration: 0.25), value: state)
        .onChange(of: state) { _, s in
            guard s == .busy else { return }
            sweep = -0.7
            withAnimation(.easeOut(duration: 0.45)) { sweep = 1.1 }
        }
        .onAppear { sweep = -1 }
    }
}

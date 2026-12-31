import SwiftUI

// Изменение электронной почты (сайт 1.160.0, changeMail в sign-in.js; решение владельца 1 января 2027): код на текущую почту →
// новый адрес и пароль → код на новую. На прежний адрес сервер отправляет уведомление.
struct EmailChangeSheet: View {
    let current: String
    let done: () async -> Void

    private enum Step { case old, fresh, confirm, finish, lost }
    private enum Field { case mail, pass }
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var step = Step.old
    @State private var code = ""
    @State private var bad = false
    @State private var error: String?
    @State private var busy = false
    @State private var until: Date?
    @State private var next = ""
    @State private var password = ""
    @State private var open = false
    @FocusState private var typing: Bool
    @FocusState private var field: Field?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch step {
            case .old: old
            case .fresh: fresh
            case .confirm: confirm
            case .finish: finish
            case .lost: lost
            }
        }
        .modifier(FitSheet())
        .interactiveDismissDisabled(busy)
        .task { await start() }
        .onDisappear { if step == .finish { Task { await done() } } }
        #if DEBUG
        .task {   // снимки CI: «#sheet-mail2», «mail3», «mail4», «mail5»
            guard let s = UserDefaults.standard.string(forKey: "sheet"), s.hasPrefix("mail"), s.count > 4 else { return }
            try? await Task.sleep(for: .seconds(1))
            next = "name@yandex.ru"; until = Date().addingTimeInterval(42)
            switch s { case "mail2": password = "Password1"; go(.fresh); case "mail3": go(.confirm); code = "7051"; case "mail4": go(.finish); default: go(.lost) }
        }
        #endif
    }

    // MARK: шаги

    @ViewBuilder private var old: some View {
        steps(1)
        SheetTitle("Подтвердите текущую почту", Text("Чтобы изменить адрес, введите код из письма, отправленного на \(mail(current)). Код действует 15 минут."))
        codeBox("Продолжить") {
            _ = try await API.shared.post("/api/me/email/confirm", ["code": code], as: JSONValue.self)
            go(.fresh)
        }
        resend { try await API.shared.post("/api/me/email/start") }
        QuietButton("Нет доступа к этой почте", tint: T.accent) { go(.lost) }
    }

    @ViewBuilder private var fresh: some View {
        steps(2)
        SheetTitle("Укажите новую почту", "Текущая почта подтверждена. На новый адрес придёт ещё один код.")
        VStack(alignment: .leading, spacing: 7) {
            label("Новый адрес")
            TextField("", text: $next).keyboardType(.emailAddress).textContentType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                .focused($field, equals: .mail).submitLabel(.next).onSubmit { field = .pass }
                .modifier(SheetField(on: field == .mail)).accessibilityLabel("Новый адрес").accessibilityIdentifier("mail-new")
            label("Пароль от аккаунта").padding(.top, 7)
            HStack(spacing: 4) {
                Group { if open { TextField("", text: $password) } else { SecureField("", text: $password) } }
                    .textContentType(.password).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .focused($field, equals: .pass).submitLabel(.done).onSubmit { Task { await sendNew() } }
                    .accessibilityLabel("Пароль от аккаунта").accessibilityIdentifier("mail-pass")
                Button { open.toggle(); field = .pass } label: { Image(systemName: open ? "eye.slash" : "eye").font(.system(size: 17, weight: .medium)).foregroundStyle(T.muted).frame(width: 44, height: 44) }
                    .buttonStyle(.plain).accessibilityLabel(open ? "Скрыть пароль" : "Показать пароль").padding(.trailing, -10)
            }
            .modifier(SheetField(on: field == .pass))
        }
        .onChange(of: next) { _, _ in error = nil }
        .onChange(of: password) { _, _ in error = nil }
        problem
        Button { Task { await sendNew() } } label: { caption("Получить код") }
            .buttonStyle(TButton(kind: .accent, height: 54)).disabled(!canSend || busy).opacity(canSend ? 1 : 0.45).padding(.top, 4)
        QuietButton("Отмена") { dismiss() }
    }

    @ViewBuilder private var confirm: some View {
        steps(3)
        SheetTitle("Подтвердите новую почту", Text("Введите код из письма, отправленного на \(mail(next)). Код действует 15 минут."))
        codeBox("Изменить почту") {
            _ = try await API.shared.post("/api/me/email/finish", ["code": code], as: JSONValue.self)
            await app.refreshMe()
            Haptic.success()
            go(.finish)
        }
        resend { try await API.shared.post("/api/me/email/new", ["again": true], as: JSONValue.self) }
        QuietButton("Указать другой адрес", tint: T.accent) { go(.fresh) }
    }

    @ViewBuilder private var finish: some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark").font(.system(size: 34, weight: .bold)).foregroundStyle(Soft.mint.ink)
                .frame(width: 92, height: 92).background(Circle().fill(Soft.mint.fill)).padding(.bottom, 10).accessibilityHidden(true)
            Text("Электронная почта изменена").font(.on(24, .heavy)).foregroundStyle(T.text)
            Text("Для входа используйте адрес \(mail(next)). Пароль остался прежним. На прежний адрес отправлено уведомление.")
                .font(.on(15.5)).foregroundStyle(T.muted).lineSpacing(3)
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity).padding(.vertical, 6)
        Button("Готово") { dismiss() }.buttonStyle(TButton(kind: .accent, height: 54))
    }

    @ViewBuilder private var lost: some View {
        SheetTitle("Нет доступа к текущей почте", "Без подтверждения изменить адрес нельзя: так аккаунт защищён от посторонних.")
        SandNote("Обратитесь в поддержку Торганы. Сотрудник убедится, что аккаунт принадлежит вам, и поможет изменить адрес.")
        Button("Написать в поддержку") {
            ChatDrafts.opening = "Нет доступа к почте аккаунта. Прошу изменить её на: "
            dismiss()
            Nav.shared.open(path: "/messages/support?new=1")
        }
        .buttonStyle(TButton(kind: .accent, height: 54)).padding(.top, 4)
        QuietButton("Назад") { go(.old) }
    }

    // MARK: части

    private func mail(_ s: String) -> Text { Text(s).fontWeight(.semibold).foregroundStyle(T.text) }
    private func label(_ s: String) -> some View { Text(s).font(.on(14, .semibold)).foregroundStyle(T.text2).padding(.horizontal, 4).accessibilityHidden(true) }
    @ViewBuilder private func caption(_ s: String) -> some View { if busy { ProgressView().tint(.white) } else { Text(s) } }
    @ViewBuilder private var problem: some View { if let error { Text(error).font(.on(14.5, .semibold)).foregroundStyle(T.danger).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4) } }

    private func steps(_ n: Int) -> some View {
        HStack(spacing: 5) {
            ForEach(1...3, id: \.self) { i in Capsule().fill(i <= n ? T.accentFill : T.btn).frame(width: 34, height: 5) }
            Spacer()
            Text("Шаг \(n) из 3").font(.on(13.5, .semibold)).foregroundStyle(T.muted)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Шаг \(n) из 3")
    }

    @ViewBuilder private func codeBox(_ title: String, _ check: @escaping @MainActor () async throws -> Void) -> some View {
        CodeCells(code: $code, bad: bad, focus: $typing)
            .onChange(of: code) { _, v in if !v.isEmpty { bad = false; error = nil }; if v.count == 6 { Task { await send(check) } } }
            .onAppear { typing = true }
        problem
        Button { Task { await send(check) } } label: { caption(title) }
            .buttonStyle(TButton(kind: .accent, height: 54)).disabled(code.count < 6 || busy).opacity(code.count < 6 && !busy ? 0.45 : 1).padding(.top, 4)
    }

    private func resend(_ ask: @escaping @MainActor () async throws -> JSONValue) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { t in
            let left = until.map { Int($0.timeIntervalSince(t.date).rounded(.up)) } ?? 0
            QuietButton(left > 0 ? "Отправить код повторно через \(left / 60):\(String(format: "%02d", left % 60))" : "Отправить код повторно") {
                Task {
                    do { let r = try await ask(); wait(r); app.show("Отправили новый код") } catch { oops(error) }
                }
            }
            .monospacedDigit().disabled(left > 0)
        }
    }

    // MARK: ход

    private var canSend: Bool { next.contains(/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/) && !password.isEmpty }
    private func wait(_ r: JSONValue) { until = Date().addingTimeInterval(Double(r["wait"]?.int ?? 60)) }

    private func go(_ s: Step) {
        code = ""; bad = false; error = nil; typing = false
        withAnimation(.snappy(duration: 0.28)) { step = s }
        if s == .fresh { field = .mail }
    }

    /// Шторка открылась — код уже в пути.
    private func start() async {
        do { wait(try await API.shared.post("/api/me/email/start")) } catch { if !error.isCancellation { app.fail(error); dismiss() } }
    }

    private func send(_ check: @MainActor () async throws -> Void) async {
        guard code.count == 6, !busy else { return }
        busy = true; error = nil
        do { try await check() } catch { if !error.isCancellation { Haptic.error(); oops(error); if step == .old || step == .confirm { bad = true; code = "" } } }
        busy = false
    }

    private func sendNew() async {
        guard canSend, !busy else { return }
        busy = true; error = nil
        do {
            let r = try await API.shared.post("/api/me/email/new", ["email": next.trimmingCharacters(in: .whitespaces), "password": password], as: JSONValue.self)
            next = r["email"]?.string ?? next
            wait(r)
            password = ""
            go(.confirm)
        } catch { if !error.isCancellation { Haptic.error(); oops(error) } }
        busy = false
    }

    /// Подтверждение текущей почты живёт 15 минут (409 «подтвердите ещё раз») — возвращаем на первый шаг, а не держим там, где уже не выйдет.
    private func oops(_ e: Error) {
        let e2 = e as? APIError
        if e2?.status == 409, e2?.message.contains("текущую почту") == true {
            app.show(e2?.message ?? "", bad: true)
            go(.old)
            Task { await start() }
        } else { error = e.userMessage() }
    }
}

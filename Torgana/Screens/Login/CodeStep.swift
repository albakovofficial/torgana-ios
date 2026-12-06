import SwiftUI

// MARK: - Код из письма

/// Код из письма: шесть клеток, «Отправить ещё раз» через минуту. Вход и регистрация — код из /api/auth/code/resend;
/// подтверждение почты из настроек — resend: /api/me/verify, без «Изменить почту».
struct CodeStep: View {
    let email: String
    let back: () -> Void
    let done: () async -> Void
    var resendCode: (() async throws -> Void)? = nil
    var canChange = true
    @EnvironmentObject private var app: AppState
    @State private var code = ""
    @State private var busy = false
    @State private var wait = 60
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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackButton(action: back)
                Image(systemName: "envelope").font(.system(size: 28, weight: .medium)).foregroundStyle(T.accent)
                    .frame(width: 64, height: 64).background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.accentSoft))
                    .padding(.top, 28)
                Text("Подтвердите почту").font(.on(30, .heavy)).foregroundStyle(T.text).padding(.top, 18)
                (Text("Отправили код на ").foregroundStyle(T.muted) + Text(email).foregroundStyle(T.text).fontWeight(.bold))
                    .font(.on(15)).padding(.top, 8)
                ZStack {
                    TextField("", text: $code)
                        .keyboardType(.numberPad).textContentType(.oneTimeCode)
                        .focused($focused).opacity(0.02)
                        .onChange(of: code) { _, v in
                            let d = String(v.filter(\.isNumber).prefix(6))
                            if d != v { code = d }
                            if d.count == 6 { Task { await submit() } }
                        }
                    HStack(spacing: 8) {
                        ForEach(0..<6, id: \.self) { i in
                            let ch = i < code.count ? String(code[code.index(code.startIndex, offsetBy: i)]) : ""
                            let cur = focused && i == min(code.count, 5)
                            Text(ch).font(.on(26, .bold)).foregroundStyle(T.text)
                                .frame(maxWidth: .infinity).frame(height: 60)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(cur ? T.card : T.surface))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(cur ? T.accent : .clear, lineWidth: 2))
                        }
                    }
                    .allowsHitTesting(false)
                }
                .contentShape(Rectangle())
                .onTapGesture { focused = true }
                .padding(.top, 26)
                if busy { ProgressView().padding(.top, 16) }
                Group {
                    if wait > 0 {
                        (Text("Отправить ещё раз через ").foregroundStyle(T.muted) + Text(String(format: "0:%02d", wait)).foregroundStyle(T.text).fontWeight(.bold))
                    } else {
                        Text("Отправить код ещё раз").foregroundStyle(T.accent).fontWeight(.semibold)
                    }
                }
                .font(.on(14.5)).padding(.top, 18)
                .onTapGesture { if wait == 0 { Task { await resend() } } }
                if canChange {
                    Button("Изменить почту", action: back).font(.on(14.5, .semibold)).foregroundStyle(T.accent).padding(.top, 12)
                }
                Text("Письма нет? Проверьте папку «Спам» — код приходит в течение минуты.")
                    .font(.on(13)).foregroundStyle(T.muted).padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.surface))
                    .padding(.top, 28)
            }
            .padding(.horizontal, 22).padding(.top, 12)
        }
        .background(T.bg.ignoresSafeArea())
        .onAppear { focused = true }
        .onReceive(tick) { _ in if wait > 0 { wait -= 1 } }
    }

    private func submit() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            _ = try await API.shared.post("/api/auth/code", ["email": email, "code": code], as: JSONValue.self)
            await done()
        } catch {
            app.fail(error, "Неверный код")
            code = ""
        }
    }

    private func resend() async {
        do {
            if let resendCode { try await resendCode() }
            else { _ = try await API.shared.post("/api/auth/code/resend", ["email": email], as: JSONValue.self) }
            wait = 60
            app.show("Отправили новый код")
        } catch { app.fail(error) }
    }
}

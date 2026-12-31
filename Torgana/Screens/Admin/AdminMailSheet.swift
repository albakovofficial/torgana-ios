import SwiftUI

/// Модерация → человек → «Изменить почту» (сайт 1.160.0, adminMail; только администратор): у человека нет доступа к прежнему адресу.
/// На новый уходит письмо с кнопкой, на прежний — предупреждение. Пока ждём — можно отменить.
struct AdminMailSheet: View {
    let u: AdminUser
    let done: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var error: String?
    @State private var busy = false
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let p = u.emailPending {
                SheetTitle("Ждём подтверждения", "Письмо с кнопкой отправлено на \(p.email). Ссылка действует до \(Fmt.dayTime(p.until)).")
                Button { Task { await run("DELETE", nil, "Изменение отменено") } } label: { if busy { ProgressView().tint(.white) } else { Text("Отменить изменение") } }
                    .buttonStyle(TButton(kind: .red, height: 54)).disabled(busy)
            } else {
                SheetTitle("Изменить почту", "\(u.name), сейчас \(u.email ?? "почта не указана")")
                SandNote("Сначала убедитесь, что аккаунт принадлежит этому человеку: спросите о его объявлениях, переписке или оплатах.")
                Text("Новый адрес").font(.on(14, .semibold)).foregroundStyle(T.text2).padding(.horizontal, 4).accessibilityHidden(true)
                TextField("", text: $email).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled().focused($typing)
                    .modifier(SheetField(on: typing)).accessibilityLabel("Новый адрес").padding(.top, -5)
                    .onChange(of: email) { _, _ in error = nil }
                Text("На новый адрес придёт письмо с кнопкой подтверждения, на прежний — предупреждение.").font(.on(13.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4)
                if let error { Text(error).font(.on(14.5, .semibold)).foregroundStyle(T.danger).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4) }
                Button { Task { await run("POST", ["email": email.trimmingCharacters(in: .whitespaces)], "Письмо отправлено") } } label: { if busy { ProgressView().tint(.white) } else { Text("Отправить письмо") } }
                    .buttonStyle(TButton(kind: .accent, height: 54)).disabled(!email.contains("@") || busy).opacity(email.contains("@") ? 1 : 0.45)
            }
            QuietButton(u.emailPending == nil ? "Отмена" : "Закрыть") { dismiss() }
        }
        .modifier(FitSheet())
    }

    private func run(_ method: String, _ body: [String: String]?, _ ok: String) async {
        busy = true
        do {
            let _: JSONValue = try await API.shared.send(method, "/api/admin/users/\(u.id)/email", body: body)
            Haptic.success(); AppState.shared.show(ok)
            dismiss()
            await done()
        } catch { if !error.isCancellation { Haptic.error(); self.error = error.userMessage(); if u.emailPending != nil { AppState.shared.fail(error) } } }
        busy = false
    }
}

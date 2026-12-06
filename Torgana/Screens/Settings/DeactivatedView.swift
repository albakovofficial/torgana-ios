import SwiftUI

// Профиль временно удалён (viewDeactivated сайта): после входа открыт только этот экран — вернуть профиль,
// выйти или удалить навсегда. Объявления ждут в архиве «Моих объявлений».
struct DeactivatedView: View {
    let at: Double
    @EnvironmentObject private var app: AppState
    @State private var busy = false
    @State private var askErase = false

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Image(systemName: "person.crop.circle.badge.clock").font(.system(size: 32, weight: .medium)).foregroundStyle(T.accent)
                    .frame(width: 80, height: 80).background(Circle().fill(T.accentSoft))
                    .padding(.top, 60)
                Text("Профиль временно удалён").font(.on(26, .heavy)).foregroundStyle(T.text).multilineTextAlignment(.center).padding(.top, 20)
                Text("\(Fmt.day(at).capitalizedFirst) вы удалили профиль. Его и ваши объявления никто не видит. Восстановите профиль — объявления будут ждать в архиве, их можно опубликовать снова.")
                    .font(.on(15.5)).foregroundStyle(T.muted).multilineTextAlignment(.center).lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 10)
                VStack(spacing: 10) {
                    Button { Task { await restore() } } label: { if busy { ProgressView().tint(.white) } else { Text("Восстановить профиль") } }
                        .buttonStyle(TButton(kind: .accent, height: 54)).disabled(busy)
                    Button("Выйти") { Task { await app.logout() } }.buttonStyle(TButton(kind: .soft, height: 54))
                }
                .padding(.top, 28)
                Button("Удалить навсегда") { askErase = true }
                    .font(.on(15, .semibold)).foregroundStyle(T.danger).padding(.top, 22)
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .background(T.bg.ignoresSafeArea())
        .eraseAlert($askErase)
    }

    private func restore() async {
        busy = true
        defer { busy = false }
        do {
            _ = try await API.shared.post("/api/me/restore")
            await app.refreshMe()
            Haptics.play("success")
            app.show("С возвращением! Объявления — в архиве «Моих объявлений»")
            Nav.shared.open(path: "/profile?status=archived")
        } catch { app.fail(error) }
    }
}

extension AppState {
    /// Удалить профиль (временно или навсегда): сервер выходит на всех устройствах — аккаунт уходит из списка,
    /// приложение переходит в следующий сохранённый (Accounts.lost) или на главную гостем.
    func dropAccount(_ path: String, _ body: [String: String] = [:], done: String) async {
        do {
            _ = try await API.shared.post(path, body, as: JSONValue.self)
            await PushManager.shared.forget()
            await refreshMe()
            if me == nil { Nav.shared.open(path: "/") }
            show(done)
        } catch { fail(error) }
    }
}

/// «Удалить профиль навсегда?» — нужно написать слово УДАЛИТЬ (eraseModal сайта).
private struct EraseAlert: ViewModifier {
    @Binding var shown: Bool
    @EnvironmentObject private var app: AppState
    @State private var word = ""

    func body(content: Content) -> some View {
        content.alert("Удалить профиль навсегда?", isPresented: $shown) {
            TextField("Напишите УДАЛИТЬ", text: $word).textInputAutocapitalization(.characters)
            Button("Удалить навсегда", role: .destructive) {
                let w = word.trimmingCharacters(in: .whitespaces)
                word = ""
                guard w.uppercased() == "УДАЛИТЬ" else { app.show("Чтобы удалить, напишите слово УДАЛИТЬ", bad: true); return }
                Task { await app.dropAccount("/api/me/erase", ["confirm": w], done: "Профиль удалён") }
            }
            Button("Отмена", role: .cancel) { word = "" }
        } message: { Text("Объявления, фото, избранное, подписки и данные профиля удалятся. Восстановить их будет нельзя.") }
    }
}

extension View {
    func eraseAlert(_ shown: Binding<Bool>) -> some View { modifier(EraseAlert(shown: shown)) }
}

private extension String {
    /// «вчера» → «Вчера», «3 ноября» → «3 ноября».
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

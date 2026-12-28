import SwiftUI

// Аккаунт скрыт, удаляется или удалён модератором (viewDeactivated сайта): после входа открыт только этот экран —
// вернуть всё как было, выйти, а удалённому модератором — написать в поддержку.
struct DeactivatedView: View {
    let at: Double
    let off: AccountOff
    @EnvironmentObject private var app: AppState
    @State private var busy = false
    @State private var leaving = false
    @State private var desk = false

    private var title: String { off.moderator ? "Аккаунт удалён модератором" : off.deleteAt.map { "Аккаунт удалится \(Fmt.date($0))" } ?? "Профиль скрыт" }
    private var text: String {
        if off.moderator { return "Профиль и объявления никто не видит. Считаете это ошибкой — напишите в поддержку, вам ответит человек." }
        guard off.deleteAt != nil else { return "Вы скрыли профиль \(Fmt.day(at)). Вернётесь — профиль и объявления снова увидят все." }
        let n = off.daysLeft
        let left = n > 0 ? "\(Fmt.plural(n, "Остался", "Осталось", "Осталось")) **\(n) \(Fmt.plural(n, "день", "дня", "дней"))**, чтобы передумать." : "Сегодня последний день, чтобы передумать."
        return "\(left) Отмените удаление — профиль и объявления вернутся, как были."
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                mark.padding(.top, 60)
                Text(title).font(.on(26, .heavy)).foregroundStyle(T.text).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, 20)
                Text(AdminText.md(text)).font(.on(15.5)).foregroundStyle(T.muted).multilineTextAlignment(.center).lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 10)
                if off.moderator, !off.reason.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Причина").font(.on(13)).foregroundStyle(T.muted)
                        Text(off.reason).font(.on(15.5)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 18).padding(.vertical, 14).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.sunken)).padding(.top, 18)
                }
                VStack(spacing: 10) {
                    if off.moderator {
                        Button { desk = true } label: { Label("Написать в поддержку", systemImage: "bubble.left") }.buttonStyle(TButton(kind: .accent, height: 54))
                    } else {
                        Button { Task { await restore() } } label: { if busy { ProgressView().tint(.white) } else { Text(off.deleteAt == nil ? "Вернуть профиль" : "Отменить удаление") } }
                            .buttonStyle(TButton(kind: .accent, height: 54)).disabled(busy)
                    }
                    Button("Выйти") { Task { await app.logout() } }.buttonStyle(TButton(kind: .soft, height: 54))
                }
                .padding(.top, 28)
                if !off.moderator, off.deleteAt == nil {
                    Button("Удалить аккаунт") { leaving = true }.font(.on(15, .semibold)).foregroundStyle(T.danger).padding(.top, 22)
                }
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .background(T.bg.ignoresSafeArea())
        .sheet(isPresented: $leaving) { LeaveSheet(start: .why) }
        .sheet(isPresented: $desk) { ChatView(kind: .support).padding(.top, 10).presentationDragIndicator(.visible) }
    }

    @ViewBuilder private var mark: some View {
        if let day = off.deleteAt, !off.moderator {
            DayTile(at: day, size: 104)
        } else {
            Image(systemName: off.moderator ? "trash" : "eye.slash").font(.system(size: 32, weight: .medium)).foregroundStyle(off.moderator ? T.danger : T.text2)
                .frame(width: 84, height: 84).background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(off.moderator ? AnyShapeStyle(T.dangerSoft) : AnyShapeStyle(T.sunken)))
        }
    }

    private func restore() async {
        busy = true
        defer { busy = false }
        do {
            let r = try await API.shared.post("/api/me/restore", [String: String](), as: JSONValue.self)
            await app.refreshMe()
            Haptic.success()
            let n = r["listings"]?.int ?? 0
            app.show(n > 0 ? "С возвращением! Вернули \(n) \(Fmt.plural(n, "объявление", "объявления", "объявлений"))" : "С возвращением!")
            Nav.shared.open(path: "/profile")
        } catch { app.fail(error) }
    }
}

import SwiftUI

// «Вход и безопасность» (#sp сайта, sign-in.js; макет владельца 1 января 2027): почта, пароль и активные сеансы.
// Пароль меняется карточкой с фигурой (FigureSteps.passwordCard), почта — шторкой EmailChangeSheet. Кто раньше входил через
// Apple, своего пароля мог не задавать: ему — «Задать пароль», код придёт на почту.
struct SignInSettings: View {
    @EnvironmentObject private var app: AppState
    @State private var info: SignInInfo?
    @State private var error: String?
    @State private var password: Card?
    @State private var verify: Card?
    @State private var mail = false
    @State private var session: SignInSession?
    @State private var ending = false

    private struct Card: Identifiable { let id = UUID(); var email = "" }

    @MainActor private static func noPassword(_ me: Me?) -> Bool { me?.oauth?.contains("apple") == true }

    /// Подпись раздела в настройках.
    @MainActor static func summary(_ me: Me) -> String { noPassword(me) ? "Задайте пароль для входа" : "Почта, пароль, активные сеансы" }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            part("Данные для входа") {
                mailRow
                SoftDivider()
                if Self.noPassword(app.me) {
                    row("Пароль", "Задать пароль для входа") { Nav.shared.push(.forgot) }
                } else {
                    row("Пароль", "Изменить пароль для входа") { figureOpen { password = Card() } }
                }
            }
            if let info {
                VStack(alignment: .leading, spacing: 12) {
                    part("Активные сеансы") {
                        ForEach(info.sessions) { s in
                            if s.id != info.sessions.first?.id { SoftDivider() }
                            sessionRow(s)
                        }
                        if info.sessions.contains(where: { !$0.current }) {
                            SoftDivider()
                            Button("Завершить все другие сеансы") { ending = true }
                                .font(.on(15.5, .bold)).foregroundStyle(T.danger).frame(maxWidth: .infinity, minHeight: 54).buttonStyle(.plain)
                        }
                    }
                    if info.mail {
                        Text("О входе с нового устройства сообщим письмом на вашу электронную почту.").font(.on(13.5)).foregroundStyle(T.muted).lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6)
                    }
                }
            } else if let error { LoadFailed(error: error) { await load() } } else { ProgressView().frame(maxWidth: .infinity).padding(.top, 20) }
        }
        .task { await load() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in Task { await load() } }
        .figureSheet(item: $password) { _, close in FigureSteps.passwordCard { close(); Task { await load() } } }
        .figureSheet(item: $verify) { c, close in FigureSteps.verifyCard(email: c.email) { close(); Task { await load() } } }
        .sheet(isPresented: $mail) { EmailChangeSheet(current: info?.email ?? "") { await load() } }
        .sheet(item: $session) { s in SessionSheet(session: s) { await load() } }
        .alert("Завершить все другие сеансы?", isPresented: $ending) {
            Button("Отмена", role: .cancel) {}
            Button("Завершить", role: .destructive) { Task { await endOthers() } }
        } message: { Text("На всех устройствах, кроме этого, нужно будет войти заново.") }
        #if DEBUG
        .task(id: info == nil) {   // снимки CI: «#sheet-pass», «#sheet-mail…», «#sheet-session»
            guard let info, let s = UserDefaults.standard.string(forKey: "sheet") else { return }
            try? await Task.sleep(for: .seconds(1))
            if s == "pass" { figureOpen { password = Card() } }
            if s.hasPrefix("mail") { mail = true }
            if s == "session" { session = info.sessions.first { !$0.current } }
        }
        #endif
    }

    // MARK: строки

    private func part<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        let rows = content()
        return VStack(alignment: .leading, spacing: 9) {
            Text(title).font(.on(15, .bold)).foregroundStyle(T.text2).padding(.horizontal, 4).accessibilityAddTraits(.isHeader)
            SoftGroup { rows }
        }
    }

    @ViewBuilder private var mailRow: some View {
        let email = info?.email ?? app.me?.email ?? ""
        if info?.emailFixed == true {
            two("Электронная почта", "\(email)\nПочта модератора задана в настройках сервера").frame(maxWidth: .infinity, minHeight: 66, alignment: .leading).padding(.vertical, 8)
        } else {
            row("Электронная почта", info?.mail == true ? "\(email), \(info?.emailVerified == true ? "подтверждена" : "не подтверждена")" : email) { Task { await changeMail() } }
        }
    }

    private func two(_ title: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.on(16, .bold)).foregroundStyle(T.text)
            Text(sub).font(.on(13.8)).foregroundStyle(T.muted)
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
    }

    private var chevron: some View { Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(T.faint) }

    private func row(_ title: String, _ sub: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 13) { two(title, sub); Spacer(minLength: 0); chevron }
                .padding(.vertical, 8).frame(minHeight: 66).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func sessionRow(_ s: SignInSession) -> some View {
        let line = HStack(spacing: 13) {
            Image(systemName: s.phone ? "iphone" : "desktopcomputer").font(.system(size: 18, weight: .medium))
                .foregroundStyle(s.current ? Soft.mint.ink : T.text2).frame(width: 42, height: 42)
                .background(Circle().fill(s.current ? Soft.mint.fill : T.surface)).accessibilityHidden(true)
            two(s.device, s.note)
            Spacer(minLength: 0)
            if s.current {
                Text("Этот сеанс").font(.on(13, .bold)).foregroundStyle(Soft.mint.ink).fixedSize()
                    .padding(.horizontal, 11).padding(.vertical, 5).background(Capsule().fill(Soft.mint.fill))
            } else { chevron }
        }
        .padding(.vertical, 8).frame(minHeight: 66).contentShape(Rectangle())
        if s.current { line.accessibilityElement(children: .combine) } else { Button { session = s } label: { line }.buttonStyle(.plain) }
    }

    // MARK: запросы

    private func load() async {
        do { info = try await API.shared.get("/api/me/security"); error = nil }
        catch { if !error.isCancellation, info == nil { self.error = error.userMessage("Не получилось загрузить сеансы") } }
    }

    private func changeMail() async {
        guard let info else { return }
        if !info.mail { app.show("Отправка писем временно не работает. Попробуйте позже.", bad: true); return }
        if Self.noPassword(app.me) { app.show("Сначала задайте пароль для входа", bad: true); return }
        if info.emailVerified { mail = true; return }
        do {
            let r: JSONValue = try await API.shared.post("/api/me/verify")
            if r["already"] != nil { await app.refreshMe(); await load(); return }
            let to = r["email"]?.string ?? info.email
            figureOpen { verify = Card(email: to) }
        } catch { app.fail(error) }
    }

    private func endOthers() async {
        do {
            let r: JSONValue = try await API.shared.post("/api/me/sessions/end-others")
            let n = r["ended"]?.int ?? 0
            Haptic.success()
            app.show("\(Fmt.plural(n, "Завершён", "Завершено", "Завершено")) \(n) \(Fmt.plural(n, "сеанс", "сеанса", "сеансов"))")
        } catch { app.fail(error) }
        await load()
    }
}

/// Сведения о сеансе на другом устройстве: когда вошли, когда были, «Завершить сеанс».
struct SessionSheet: View {
    let session: SignInSession
    let done: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SheetTitle(session.device, session.app ? "Приложение Торгана" : "Сеанс на другом устройстве")
            SoftGroup {
                fact("Вход выполнен", Fmt.dayTime(session.createdAt))
                SoftDivider()
                fact("Последняя активность", SignInSession.time(session.seenAt))
            }
            SandNote("Не узнаёте это устройство? Завершите сеанс и измените пароль.")
            Button { Task { await end() } } label: { if busy { ProgressView() } else { Text("Завершить сеанс") } }
                .font(.on(16, .bold)).foregroundStyle(T.danger).frame(maxWidth: .infinity, minHeight: 54)
                .background(Capsule().fill(T.dangerSoft)).contentShape(Capsule()).buttonStyle(PressStyle()).disabled(busy).padding(.top, 4)
            QuietButton("Отмена") { dismiss() }
        }
        .modifier(FitSheet())
    }

    private func fact(_ k: String, _ v: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { Text(k).foregroundStyle(T.muted); Spacer(minLength: 8); Text(v).fontWeight(.semibold).foregroundStyle(T.text) }.lineLimit(1)
            VStack(alignment: .leading, spacing: 2) { Text(k).foregroundStyle(T.muted); Text(v).fontWeight(.semibold).foregroundStyle(T.text) }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.on(15)).padding(.vertical, 13).accessibilityElement(children: .combine)
    }

    private func end() async {
        busy = true
        do { let _: JSONValue = try await API.shared.send("DELETE", "/api/me/sessions/\(session.id)", body: Optional<[String: String]>.none); Haptic.success(); AppState.shared.show("Сеанс завершён") }
        catch { AppState.shared.fail(error) }
        dismiss()
        await done()
    }
}

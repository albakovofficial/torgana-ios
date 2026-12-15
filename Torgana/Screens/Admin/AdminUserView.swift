import SwiftUI

// Карточка пользователя в модерации (viewAdminUser сайта): кто это, плашки, проверки бизнеса и бренда, тариф,
// предупреждения, факты, действия плитками и зона удаления, вкладки «Объявления / Жалобы / История».
struct AdminUserView: View {
    let id: Int
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var app: AppState
    @State private var d: AdminUserData?
    @State private var error: String?
    @State private var ask: ReasonAsk?
    @State private var erase = false
    @State private var confirm: Confirm?
    @State private var pane = 0

    private struct Confirm: Identifiable {
        let id = UUID()
        let title: String
        let text: String
        let button: String
        var destructive = false
        let run: () async -> Void
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageCover(title: "Пользователь", icon: "person.2.fill", tone: .blue)
                if let d {
                    card(d)
                    tabs(d)
                    panes(d)
                } else if let error {
                    LoadFailed(error: error) { await load() }
                } else {
                    SkeletonProfile()
                }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .sitePage()
        .refreshable { await load() }
        .task { await load() }
        .sheet(item: $ask) { a in ReasonSheet(ask: a) { await load() } }
        .sheet(isPresented: $erase) {
            if let u = d?.user {
                AdminEraseSheet(name: u.name) { word in
                    _ = try await API.shared.post("/api/admin/users/\(u.id)/erase", ["confirm": word], as: JSONValue.self)
                    app.show("Профиль удалён навсегда"); await load()
                }
            }
        }
        .alert(confirm?.title ?? "", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }), presenting: confirm) { c in
            Button(c.button, role: c.destructive ? .destructive : nil) { Task { await c.run() } }
            Button("Отмена", role: .cancel) {}
        } message: { c in Text(c.text) }
    }

    private func load() async {
        do { d = try await API.shared.get("/api/admin/users/\(id)"); error = nil }
        catch { if !error.isCancellation { self.error = error.userMessage("Не получилось загрузить пользователя") } }
    }

    // MARK: карточка

    private func card(_ d: AdminUserData) -> some View {
        let u = d.user
        let blockedBy = d.log.first { $0.action == "user-blocked" }?.admin?.name
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                Avatar(name: u.name, url: u.avatar, size: 64)
                VStack(alignment: .leading, spacing: 5) {
                    Text(u.name).font(.on(24, .heavy)).foregroundStyle(T.text).lineLimit(2)
                    Text("№ \(u.id)").font(.on(14)).foregroundStyle(T.muted)
                    if let r = u.rep {
                        Button { nav.push(.user(u.id)) } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "rosette").font(.system(size: 15, weight: .semibold)).foregroundStyle(T.accent)
                                Text(r.levelName ?? "Новичок").font(.on(14, .bold)).foregroundStyle(T.text)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    AdminBadges(isAdmin: u.isAdmin == true, isOwner: u.isOwner == true, blocked: u.blocked == true,
                                reports: d.reports.against.filter { $0.resolvedAt == nil }.count, mailOk: u.emailVerified)
                }
            }
            AdminUserTrust(d: d, reload: { await load() }, ask: $ask)
            if let r = u.repReset {
                AdminBanner(title: "Репутация сброшена до «Новичка» до \(Fmt.day(r.until)).", text: r.note)
            }
            if u.blocked == true {
                AdminBanner(title: "Заблокирован\(u.blockedAt.map { " \(Fmt.dayTime($0))" } ?? "")\(blockedBy.map { " · \($0)" } ?? "").",
                            text: u.blockReason?.isEmpty == false ? u.blockReason : "Причина не указана.")
            }
            AdminFacts(items: facts(d))
            AdminUserActions(d: d) { act($0, d) }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(T.card))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(T.line, lineWidth: 1))
    }

    private func facts(_ d: AdminUserData) -> [(String, String)] {
        let u = d.user
        let names = ["active": "активные", "pending": "на проверке", "rejected": "на исправлении", "sold": "проданные", "archived": "архив"]
        let listings = ["active", "pending", "rejected", "sold", "archived"].compactMap { k in d.counts[k].flatMap { $0 > 0 ? "\(names[k]!) \($0)" : nil } }
        let support = d.support.map { "\($0.messages) \(Fmt.plural($0.messages, "сообщение", "сообщения", "сообщений"))\($0.waiting ? " · ждёт ответа" : "")" } ?? "не писал"
        return [("Email", u.email ?? "—"), ("Телефон", u.phone ?? "—"), ("Объявления", listings.isEmpty ? "нет" : listings.joined(separator: " · ")), ("Поддержка", support)]
    }

    // MARK: действия

    private func act(_ a: AdminUserAction, _ d: AdminUserData) {
        let u = d.user
        switch a {
        case .write:
            Task {
                do {
                    let r: JSONValue = try await API.shared.post("/api/admin/users/\(u.id)/support", [String: String](), as: JSONValue.self)
                    nav.open(path: "/admin?status=support&t=\(r["thread"]?.int ?? 0)")
                } catch { if !error.isCancellation { app.show(error.userMessage(), bad: true) } }
            }
        case .profile: nav.push(.user(u.id))
        case .removePhoto:
            confirm = Confirm(title: "Убрать фото профиля?", text: "Фото удалится, вместо него будет буква имени. Пользователь сможет загрузить другое.", button: "Убрать", destructive: true) {
                await AdminAct.post("/api/admin/users/\(u.id)/avatar/remove", ok: "Фото убрано") { await load() }
            }
        case .repReset:
            if u.repReset != nil {
                confirm = Confirm(title: "Снять сброс репутации?", text: "Уровень сразу пересчитается по засчитанным сделкам.", button: "Снять") {
                    await AdminAct.post("/api/admin/users/\(u.id)/rep-reset", ["undo": .bool(true)], ok: "Сброс снят") { await load() }
                }
            } else {
                ask = ReasonAsk(title: "Сбросить репутацию до «Новичка»?",
                                hint: "На 6 месяцев уровень не растёт. Сначала не засчитайте накрученные сделки в разделе «Репутация» — их число попадёт в пояснение. Пояснение увидит продавец; покупатели увидят просто «Новичок».",
                                url: "/api/admin/users/\(u.id)/rep-reset", ok: "Сбросить",
                                reasons: ["Сделки со своих аккаунтов", "Сделки с аккаунтами из одной сети", "Встречные сделки ради уровня"], placeholder: "Что нашли — для продавца")
            }
        case .block:
            if u.blocked == true {
                confirm = Confirm(title: "Разблокировать?", text: "Объявления снова будут видны, войти можно будет как обычно. Пользователь получит письмо.", button: "Разблокировать") {
                    await AdminAct.post("/api/admin/users/\(u.id)/block", ["blocked": .bool(false)], ok: "Разблокирован") { await load() }
                }
            } else { ask = AdminAsk.block(u.id) }
        case .deactivate:
            ask = ReasonAsk(title: "Удалить профиль \(u.name) временно?",
                            hint: "Профиль и объявления скроются, пользователь выйдет на всех устройствах. Вернуть можно здесь же или сам пользователь — войдя и нажав «Восстановить».",
                            url: "/api/admin/users/\(u.id)/deactivate", ok: "Удалить временно", reasons: ["Просьба пользователя", "Нарушение правил площадки", "Подозрение на мошенничество"],
                            minText: 0, placeholder: "Причина — для журнала (необязательно)", done: "Профиль временно удалён")
        case .restore:
            confirm = Confirm(title: "Восстановить профиль?", text: "Профиль снова будет виден. Объявления останутся в архиве — пользователь опубликует их сам.", button: "Восстановить") {
                await AdminAct.post("/api/admin/users/\(u.id)/restore", ok: "Профиль восстановлен") { await load() }
            }
        case .erase: erase = true
        }
    }

    // MARK: вкладки

    private func tabs(_ d: AdminUserData) -> some View {
        let titles = ["Объявления · \(d.counts["total"] ?? d.listings.count)", "Жалобы · \(d.reports.against.count + d.reports.by.count)", "История · \(d.log.count)"]
        return HStack(spacing: 4) {
            ForEach(titles.indices, id: \.self) { i in
                Button { withAnimation(.snappy(duration: 0.25)) { pane = i }; Haptic.select() } label: {
                    Text(titles[i]).font(.on(14, .semibold)).foregroundStyle(pane == i ? T.text : T.muted).lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity).frame(height: 40)
                        .background(Capsule().fill(pane == i ? T.card : .clear).shadow(color: .black.opacity(pane == i ? 0.06 : 0), radius: 4, y: 1))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4).background(Capsule().fill(T.surface))
    }

    @ViewBuilder private func panes(_ d: AdminUserData) -> some View {
        switch pane {
        case 0: AdminUserListings(items: d.listings)
        case 1: AdminUserReports(d: d)
        default: AdminLogList(items: d.log)
        }
    }
}

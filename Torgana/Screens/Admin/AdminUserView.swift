import SwiftUI

// Карточка пользователя в модерации (viewAdminUser сайта, вариант «Б» 25.12): кто это и цифры, предупреждения,
// проверки бизнеса, бренда и витрины, контакты, реклама, действия плитками, вкладки «Объявления / Жалобы / История».
struct AdminUserView: View {
    let id: Int
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var app: AppState
    @State private var d: AdminUserData?
    @State private var error: String?
    @State private var ask: ReasonAsk?
    @State private var erase = false
    @State private var deleting = false
    @State private var chosen: AdminUserAction?   // что выбрали в окне «Удалить» — откроем, когда оно закроется
    @State private var confirm: AdminConfirm?
    @State private var mailing = false
    @State private var pane = 0

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                AdminHead(title: "Пользователь")
                if let d {
                    card(d)
                    tabs(d).id("adm-tabs")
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
        #if DEBUG
        .task(id: d == nil) {   // снимок «/admin/u/…#bottom» — контакты, действия и вкладки
            guard d != nil, UserDefaults.standard.bool(forKey: "bottom") || UserDefaults.standard.string(forKey: "sheet") == "mail" else { return }
            try? await Task.sleep(for: .seconds(1))
            proxy.scrollTo("adm-tabs", anchor: .bottom)
            if UserDefaults.standard.string(forKey: "sheet") == "mail" { mailing = true }
        }
        #endif
        }
        .sitePage()
        .refreshable { await load() }
        .task { await load() }
        .sheet(item: $ask) { a in ReasonSheet(ask: a) { await load() } }
        .sheet(isPresented: $deleting, onDismiss: { if let a = chosen, let d { chosen = nil; act(a, d) } }) {
            if let u = d?.user { AdminDeleteSheet(name: u.name) { chosen = $0; deleting = false } }
        }
        .sheet(isPresented: $mailing) { if let u = d?.user { AdminMailSheet(u: u) { await load() } } }
        .sheet(isPresented: $erase) {
            if let u = d?.user {
                AdminEraseSheet(name: u.name) { word in
                    _ = try await API.shared.post("/api/admin/users/\(u.id)/erase", ["confirm": word], as: JSONValue.self)
                    app.show("Аккаунт стёрт навсегда"); await load()
                }
            }
        }
        .adminConfirm($confirm)
    }

    private func load() async {
        do { d = try await API.shared.get("/api/admin/users/\(id)"); error = nil }
        catch { if !error.isCancellation { self.error = error.userMessage("Не получилось загрузить пользователя") } }
    }

    // MARK: карточка

    @ViewBuilder private func card(_ d: AdminUserData) -> some View {
        let u = d.user
        AdminUserHead(d: d) { act($0, d) }
        AdminUserAlerts(d: d)
        if u.business != nil || u.trademark != nil || u.shopReview != nil || u.plan != nil {
            AdminUserTrust(d: d, reload: { await load() }, ask: $ask)
        }
        ForEach(u.serviceDocs ?? []) { x in AdminDocCard(rule: x.rule, doc: x.doc, ask: $ask) { await load() } }
        AdminUserInfo(d: d)
        AdminUserActions(d: d) { act($0, d) }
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
            confirm = .removePhoto(u.id) { await load() }
        case .fraud:
            if u.fraud != nil {
                confirm = AdminConfirm(title: "Вернуть оценку?", text: "Оценка по отзывам снова будет видна покупателям.", button: "Вернуть") {
                    await AdminAct.post("/api/admin/users/\(u.id)/fraud", ["undo": .bool(true)], ok: "Сброс снят") { await load() }
                }
            } else {
                ask = ReasonAsk(title: "Скрыть оценку за накрутку?",
                                hint: "На 6 месяцев оценка по отзывам скрыта — покупатели увидят «Пока без отзывов». Сначала не засчитайте накрученные сделки в разделе «Сделки и отзывы» — отзывы по ним выпадут из оценки. Пояснение увидит продавец.",
                                url: "/api/admin/users/\(u.id)/fraud", ok: "Скрыть",
                                reasons: ["Сделки со своих аккаунтов", "Сделки с аккаунтами из одной сети", "Встречные сделки ради отзывов"], placeholder: "Что нашли — для продавца")
            }
        case .block:
            if u.blocked == true {
                confirm = .unblock(u.id) { await load() }
            } else { ask = AdminAsk.block(u.id) }
        case .mail: mailing = true
        case .delete: deleting = true
        case .deactivate:
            ask = ReasonAsk(title: "Удалить аккаунт «\(u.name)»?",
                            hint: "Профиль и объявления скроются от всех, человек выйдет на всех устройствах. У вас всё останется, вернуть можно в любой день. Причину он увидит в письме и при входе.",
                            url: "/api/admin/users/\(u.id)/deactivate", ok: "Удалить аккаунт", reasons: ["Просьба пользователя", "Нарушение правил площадки", "Подозрение на мошенничество"],
                            minText: 0, placeholder: "Причина (необязательно)", done: "Аккаунт удалён")
        case .restore:
            confirm = AdminConfirm(title: "Восстановить аккаунт?", text: "Профиль и объявления вернутся, как были до удаления. Человеку придёт письмо.", button: "Восстановить") {
                await AdminAct.post("/api/admin/users/\(u.id)/restore", ok: "Аккаунт восстановлен") { await load() }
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
        .padding(4).background(Capsule().fill(T.sunken))
    }

    @ViewBuilder private func panes(_ d: AdminUserData) -> some View {
        switch pane {
        case 0: AdminUserListings(items: d.listings)
        case 1: AdminUserReports(d: d)
        default: AdminLogList(items: d.log)
        }
    }
}

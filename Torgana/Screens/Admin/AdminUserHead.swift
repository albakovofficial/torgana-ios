import SwiftUI

// Карточка пользователя в модерации, вариант «Б» владельца (25.12, admin-user-card.js сайта): кто это и три цифры,
// «Написать», позвонить и профиль; ниже — контакты с копированием, «Реклама и тариф».

/// Белая карточка-блок этой страницы.
struct AdminCard: ViewModifier {
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.raised))
    }
}

struct AdminUserHead: View {
    let d: AdminUserData
    let run: (AdminUserAction) -> Void
    @Environment(\.openURL) private var openURL
    private var u: AdminUser { d.user }

    var body: some View {
        VStack(spacing: 13) {
            HStack(spacing: 14) {
                AdminAvatar(name: u.name, url: u.avatar, size: 64, seen: u.seen)
                VStack(alignment: .leading, spacing: 4) {
                    Text(u.name).font(.on(22, .heavy)).foregroundStyle(T.text).lineLimit(2)
                    (Text("№ \(String(u.id))").foregroundStyle(T.muted) + Text(u.deletedAt == nil ? " · \(AdminSeen.text(u.seen))" : "").foregroundStyle(u.seen?.online == true ? T.good : T.muted)).font(.on(14))
                    AdminBadges(isAdmin: u.isAdmin == true, isOwner: u.isOwner == true, blocked: u.blocked == true,
                                reports: d.reports.against.filter { $0.resolvedAt == nil }.count, mailOk: u.emailVerified, off: u.off, deleted: u.deletedAt != nil)
                }
                Spacer(minLength: 0)
            }
            stats
            if !byStatus.isEmpty { Text(byStatus).font(.on(13)).foregroundStyle(T.muted).multilineTextAlignment(.center) }
            HStack(spacing: 9) {
                Button { run(.write) } label: {
                    if u.phone?.isEmpty == false { Text("Написать").lineLimit(1).fixedSize() } else { Label("Написать", systemImage: "bubble.left") }   // с телефоном в ряду три кнопки — без значка
                }.buttonStyle(TButton(kind: .accent, height: 50))
                if let p = u.phone, let url = URL(string: "tel:\(p.filter { $0.isNumber || $0 == "+" })") {
                    round("phone", "Позвонить") { openURL(url) }
                }
                Button { run(.profile) } label: {
                    Label("Профиль", systemImage: "eye").labelStyle(TightLabel()).font(.on(16, .bold)).foregroundStyle(T.accent).fixedSize()
                        .padding(.horizontal, 16).frame(height: 50).background(Capsule().fill(T.btnTint))
                }
                .buttonStyle(PressStyle())
            }
        }
        .modifier(AdminCard())
    }

    private var byStatus: String {
        let names = ["active": "активные", "pending": "на проверке", "rejected": "на исправлении", "declined": "отклонённые", "sold": "проданные", "archived": "сняты"]
        let own = d.counts["deleted"] ?? 0   // удалённые автором в число объявлений не входят
        return (["active", "pending", "rejected", "declined", "sold", "archived"].compactMap { k in d.counts[k].flatMap { $0 > 0 ? "\(names[k] ?? k) \($0)" : nil } }
            + (own > 0 ? ["удалил сам \(own)"] : [])).joined(separator: " · ")
    }

    private var stats: some View {
        let n = d.counts["total"] ?? d.listings.count
        let r = u.rep?.rating
        let waiting = d.support?.waiting == true
        return HStack(spacing: 0) {
            stat("\(n)", Fmt.plural(n, "объявление", "объявления", "объявлений"))
            line
            if let avg = r?.avg { stat(Stars.avg(avg), Stars.count(r?.n ?? 0), star: true) } else { stat("\(r?.n ?? 0)", Fmt.plural(r?.n ?? 0, "отзыв", "отзыва", "отзывов")) }
            line
            stat("\(d.support?.messages ?? 0)", waiting ? "ждёт ответа" : "в поддержку", tone: waiting ? T.accent : nil)
        }
        .padding(.vertical, 11)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.surface))
    }

    private var line: some View { Rectangle().fill(T.line).frame(width: 1, height: 36) }

    private func stat(_ value: String, _ label: String, star: Bool = false, tone: Color? = nil) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 4) {
                if star { Image(systemName: "star.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(Stars.gold) }
                Text(value).font(.on(18, .heavy)).foregroundStyle(tone ?? T.text)
            }
            Text(label).font(.on(12.5)).foregroundStyle(tone ?? T.muted).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func round(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(T.accent)
                .frame(width: 50, height: 50).background(Circle().fill(T.accentSoft))
        }
        .buttonStyle(PressStyle()).accessibilityLabel(label)
    }
}

/// Важное сразу под именем: удалён, заблокирован, оценка скрыта.
struct AdminUserAlerts: View {
    let d: AdminUserData
    private var u: AdminUser { d.user }
    private var mod: Bool { u.off?.moderator == true }
    private var why: String { u.off.map { $0.reason.isEmpty ? "" : "Причина: \($0.reason). " } ?? "" }
    private func who(_ action: String) -> String { d.log.first { $0.action == action }?.admin.map { " · \($0.name)" } ?? "" }

    var body: some View {
        if let at = u.deletedAt {
            AdminBanner(title: mod ? "Стёрт навсегда модератором \(Fmt.dayTime(at))\(who("user-erased"))." : "Человек удалил аккаунт — стёрт навсегда \(Fmt.dayTime(at)).",
                        text: "Личных данных и объявлений больше нет; платежи сохранены без имени.")
        } else if let at = u.deactivatedAt {
            if mod {
                AdminBanner(title: "Удалён модератором \(Fmt.dayTime(at))\(who("user-deactivated")).", text: "\(why)Для других профиля нет, вам видно всё. Восстановить можно в любой день.")
            } else if let day = u.off?.deleteAt {
                AdminBanner(text: "**Человек удаляет аккаунт: \(Fmt.day(day)) сотрётся навсегда.** \(why)До этого дня он может передумать сам, а вы — восстановить.")
            } else {
                AdminBanner(text: "**Человек скрыл профиль \(Fmt.dayTime(at)).** Вернётся сам, когда войдёт.")
            }
        }
        if u.blocked == true {
            let by = d.log.first { $0.action == "user-blocked" }?.admin?.name
            AdminBanner(title: "Заблокирован\(u.blockedAt.map { " \(Fmt.dayTime($0))" } ?? "")\(by.map { " · \($0)" } ?? "").",
                        text: u.blockReason?.isEmpty == false ? u.blockReason : "Причина не указана.")
        }
        if let r = u.fraud { AdminBanner(title: "Оценка скрыта за накрутку до \(Fmt.day(r.until)).", text: r.note) }
    }
}

/// Контакты с копированием и «Реклама и тариф».
struct AdminUserInfo: View {
    let d: AdminUserData
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var app: AppState
    private var u: AdminUser { d.user }

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 0) {
                contact("envelope", u.email, "Почта не указана")
                Rectangle().fill(T.line).frame(height: 1).padding(.leading, 34).padding(.trailing, 10)
                contact("phone", u.phone, "Телефон не указан", show: Self.phone(u.phone))
            }
            .padding(.leading, 16).padding(.trailing, 4).padding(.vertical, 4)
            .modifier(AdminCard(padding: 0))
            ads.modifier(AdminCard(padding: 14))
        }
    }

    static func phone(_ p: String?) -> String? {
        guard let p else { return nil }
        let a = Array(p.filter(\.isNumber))
        return a.count == 11 ? "+7 \(String(a[1...3])) \(String(a[4...6]))-\(String(a[7...8]))-\(String(a[9...10]))" : p
    }

    private func contact(_ icon: String, _ value: String?, _ empty: String, show: String? = nil) -> some View {
        let has = value?.isEmpty == false
        return HStack(spacing: 13) {
            Image(systemName: icon).font(.system(size: 17, weight: .semibold)).foregroundStyle(T.accent).frame(width: 22)
            Text(has ? show ?? value ?? "" : empty).font(.on(15, .semibold)).foregroundStyle(has ? T.text : T.muted).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            if has {
                Button { UIPasteboard.general.string = value; Haptic.success(); app.show("Скопировано") } label: {
                    Image(systemName: "doc.on.doc").font(.system(size: 15, weight: .semibold)).foregroundStyle(T.muted).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("Скопировать")
            }
        }
        .frame(minHeight: 48)
    }

    private var ads: some View {
        let sv = d.services
        let parts = [u.plan.map { "\($0.trial == true ? "бесплатный тариф" : "тариф") «\($0.name)» до \(Fmt.day($0.until))" },
                     (sv?.promos.isEmpty == false) ? "реклама над поиском: \(sv?.promos.count ?? 0)" : nil,
                     (sv?.boosts.isEmpty == false) ? "продвижение: \(sv?.boosts.count ?? 0)" : nil].compactMap { $0 }
        return HStack(spacing: 12) {
            ToneTile(icon: "megaphone.fill", tone: .purple, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text("Реклама и тариф").font(.on(15, .bold)).foregroundStyle(T.text)
                Text(parts.isEmpty ? "Ничего не подключено" : parts.joined(separator: " · ")).font(.on(13)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if u.deletedAt == nil {
                Button { nav.open(path: "/admin?status=ads&u=\(u.id)") } label: {
                    Text(parts.isEmpty && u.blocked != true ? "Подарить" : "Изменить").font(.on(13.5, .bold)).foregroundStyle(T.accent)
                        .padding(.horizontal, 15).frame(height: 38).background(Capsule().fill(T.accentSoft)).fixedSize()
                }
                .buttonStyle(PressStyle())
            }
        }
    }
}

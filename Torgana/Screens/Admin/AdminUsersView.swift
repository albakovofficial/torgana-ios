import SwiftUI

// «Люди» модерации (renderUsersAdmin сайта): крупные числа-фильтры, поиск по имени, почте, телефону и №, редкие списки кнопками,
// «Показать ещё» по 30. Нажали — карточка пользователя (AdminUserView).
struct AdminUsersView: View {
    var initial: AdminUserFilter = .all
    @EnvironmentObject private var nav: Nav
    @State private var filter: AdminUserFilter = .all
    @State private var query = ""
    @State private var page: AdminUsersPage?
    @State private var items: [AdminUserRow] = []
    @State private var signups: AdminSignupsPage?   // «Не закончили регистрацию» — свой список
    @State private var error: String?
    @State private var more = false
    /// Запрос, по которому показан список (поле уже может быть другим).
    @State private var found = ""
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                PageCover(title: filter == .biz ? "Проверка бизнеса" : "Люди", icon: "person.2.fill", tone: .blue)
                tabs
                if filter != .biz, let page { tiles(page) }
                search
                if filter != .biz, let page { chips(page) }
                if filter == .signups, let s = signups {
                    AdminSignupList(page: s).id("\(found)-\(s.total)")
                } else if page != nil {
                    if items.isEmpty {
                        EmptyState(icon: "person.crop.circle.badge.questionmark", title: found.isEmpty ? (filter == .biz ? "Заявок нет" : "Здесь пусто") : "Никого не нашли",
                                   text: found.isEmpty ? (filter == .biz ? "Новые заявки появятся здесь и в «Ждут решения»." : "В этом списке пока никого.") : "Проверьте написание или сбросьте поиск.")
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { i, u in
                                if i > 0 { Divider().overlay(T.line) }
                                Button { nav.push(.admin(.user(u.id))) } label: { AdminUserRowView(u: u) }.buttonStyle(.plain)
                            }
                        }
                        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raised))
                        if let page, items.count < page.total {
                            Button { Task { await loadMore() } } label: { if more { ProgressView() } else { Text("Показать ещё — осталось \(Fmt.number(page.total - items.count))") } }
                                .buttonStyle(TButton(kind: .soft)).disabled(more)
                        }
                    }
                } else if let error {
                    LoadFailed(error: error) { await load() }
                } else {
                    SkeletonRows(count: 6, image: 46)
                }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .sitePage()
        .refreshable { await load() }
        .task { filter = initial; await load() }
    }

    private var search: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium)).foregroundStyle(T.muted)
            TextField("Имя, почта, телефон или №", text: $query)
                .font(.on(16)).focused($focused).submitLabel(.search)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .onSubmit { Task { await load() } }
            if !query.isEmpty {
                Button { query = ""; Task { await load() } } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(T.faint) }.buttonStyle(QuietStyle()).accessibilityLabel("Очистить")
            }
        }
        .padding(.horizontal, 16).frame(height: 50)
        .background(Capsule().fill(T.raised))
        .overlay(Capsule().strokeBorder(focused ? T.accent : T.line, lineWidth: focused ? 1.5 : 1))
    }

    /// Вкладки раздела «Люди»: «Люди» и «Бизнес» — фильтр этого экрана, остальные — свои экраны.
    private var tabs: some View {
        AdminPeopleTabs(current: filter == .biz ? "biz" : "users") { k in
            filter = k == "biz" ? .biz : .all
            Task { await load() }
        }
    }

    /// Главные числа — крупно, плитка сразу и фильтр. С поиском первая плитка — «Найдено».
    private func tiles(_ page: AdminUsersPage) -> some View {
        let list = AdminUserFilter.tiles.filter { f in
            guard let n = page.counts[f.rawValue] else { return f == filter }   // старый сервер таких чисел не присылает
            return f == filter || f != .signups || n > 0
        }
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
            ForEach(list) { f in
                let on = filter == f
                Button { pick(f) } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(Fmt.number(page.counts[f.rawValue] ?? 0)).font(.on(28, .heavy)).monospacedDigit().foregroundStyle(on ? T.accent : T.text)
                        Text(f == .all && !found.isEmpty ? "Найдено" : f.title).font(.on(14, .bold)).foregroundStyle(T.text).lineLimit(1).minimumScaleFactor(0.85)
                        Text(f == .all && !found.isEmpty ? "по запросу «\(found)»" : f.sub).font(.on(13)).foregroundStyle(T.muted).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14).padding(.vertical, 11)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raisedSm))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(on ? T.accent : .clear, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    /// Редкие списки — кнопками с числом, только если там кто-то есть.
    @ViewBuilder private func chips(_ page: AdminUsersPage) -> some View {
        let list = AdminUserFilter.chips.filter { $0 == filter || (page.counts[$0.rawValue] ?? 0) > 0 }
        if !list.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) { ForEach(list) { chip($0, count: page.counts[$0.rawValue] ?? 0) } }.padding(.vertical, 2)
            }
            .scrollClipDisabled()
        }
    }

    private func chip(_ f: AdminUserFilter, count: Int) -> some View {
        let on = filter == f
        return Button { pick(on ? .all : f) } label: {
            HStack(spacing: 8) {
                Text(f.title).font(.on(14, on ? .semibold : .medium)).foregroundStyle(on ? .white : T.text2)
                Text(Fmt.number(count)).font(.on(13.5, .bold)).monospacedDigit().foregroundStyle(on ? Color(hex: 0x2A47C9) : T.text)
                    .padding(.horizontal, 7).frame(minWidth: 24, minHeight: 24).background(Capsule().fill(on ? .white : T.btn))
            }
            .padding(.leading, 16).padding(.trailing, 8).frame(height: 40)
            .background(Capsule().fill(on ? AnyShapeStyle(T.grad) : AnyShapeStyle(T.card)))
            .overlay(Capsule().strokeBorder(on ? .clear : T.line, lineWidth: 1))
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func pick(_ f: AdminUserFilter) { filter = f; Haptic.select(); Task { await load() } }

    private func params(_ offset: Int) -> [String: String] {
        ["f": filter.rawValue, "q": query.trimmingCharacters(in: .whitespaces), "offset": String(offset)]
    }

    private func load() async {
        do {
            if filter == .signups { signups = try await API.shared.get("/api/admin/signups", query: params(0)) }
            let p: AdminUsersPage = try await API.shared.get("/api/admin/users", query: params(0))
            page = p; items = p.items; error = nil; found = params(0)["q"] ?? ""
        } catch { if !error.isCancellation { self.error = error.userMessage("Не получилось загрузить людей") } }
    }

    private func loadMore() async {
        more = true; defer { more = false }
        do {
            let p: AdminUsersPage = try await API.shared.get("/api/admin/users", query: params(items.count))
            items += p.items.filter { n in !items.contains { $0.id == n.id } }
        } catch { if !error.isCancellation { AppState.shared.show(error.userMessage(), bad: true) } }
    }
}

/// Начали регистрацию, но не ввели код: когда удалится и ушло ли напоминание.
struct AdminSignupList: View {
    @State var page: AdminSignupsPage
    @State private var more = false

    var body: some View {
        Text("Начали регистрацию, но не закончили: не ввели код из письма или не указали имя и пароль. Войти они не могут. Через час напоминаем письмом, один раз. Через 7 дней запись удаляется сама.")
            .font(.on(14)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
        if page.items.isEmpty {
            EmptyState(icon: "envelope", title: "Здесь пусто", text: "Все, кто начал регистрацию, её закончили.")
        } else {
            VStack(spacing: 0) {
                ForEach(Array(page.items.enumerated()), id: \.element.id) { i, s in
                    if i > 0 { Divider().overlay(T.line) }
                    row(s)
                }
            }
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raised))
            if page.items.count < page.total {
                Button { Task { await load() } } label: { if more { ProgressView() } else { Text("Показать ещё — осталось \(Fmt.number(page.total - page.items.count))") } }
                    .buttonStyle(TButton(kind: .soft)).disabled(more)
            }
        }
    }

    private func row(_ s: AdminSignup) -> some View {
        let left = max(1, Int((((s.expiresAt ?? 0) / 1000 - Date().timeIntervalSince1970) / 86400).rounded(.up)))
        let bad = s.letterError?.isEmpty == false, stage = s.stage ?? ""
        let state: String = bad ? "Письмо не ушло" : stage == "password" ? "Код ввели, нет имени и пароля" : "Не ввели код"
        let tone: Color = bad ? T.danger : stage == "password" ? T.warn : T.text2
        return HStack(alignment: .top, spacing: 12) {
            Avatar(name: s.name.isEmpty ? s.email : s.name, url: nil, size: 44)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(s.name.isEmpty ? s.email : s.name).font(.on(15, .bold)).foregroundStyle(T.text).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 4)
                    Text(Fmt.day(s.startedAt)).font(.on(13)).foregroundStyle(T.muted)
                }
                Text(s.name.isEmpty ? "имя ещё не указано" : s.email).font(.on(13)).foregroundStyle(T.muted).lineLimit(1).truncationMode(.middle)
                FlowLayout(spacing: 6) {
                    chip(state, tone)
                    if s.remindedAt != nil { chip("Напомнили письмом", T.good) }
                    chip("Удалится через \(left) \(Fmt.plural(left, "день", "дня", "дней"))", T.text2)
                }
                .padding(.top, 3)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private func chip(_ t: String, _ tone: Color) -> some View {
        Text(t).font(.on(11.5, .bold)).foregroundStyle(tone).padding(.horizontal, 8).frame(height: 22).background(Capsule().fill(tone.opacity(0.12)))
    }

    private func load() async {
        more = true; defer { more = false }
        if let p: AdminSignupsPage = try? await API.shared.get("/api/admin/signups", query: ["offset": String(page.items.count)]) {
            page = AdminSignupsPage(total: p.total, items: page.items + p.items.filter { n in !page.items.contains { $0.id == n.id } })
        }
    }
}

/// Строка человека: аватар, имя и почта, что с объявлениями, плашки (модератор, блок, жалобы, заявки, удалён).
struct AdminUserRowView: View {
    let u: AdminUserRow
    private var gone: Bool { u.deletedAt != nil }
    var body: some View {
        HStack(spacing: 12) {
            AdminAvatar(name: u.name, url: u.avatar, size: 44, seen: u.seen).saturation(gone ? 0 : 1).opacity(gone ? 0.5 : 1)
            VStack(alignment: .leading, spacing: 3) {
                Text(u.name).font(.on(15, .bold)).foregroundStyle(gone ? T.muted : T.text).lineLimit(1)
                if let e = gone ? "данные стёрты" : u.email { Text(e).font(.on(13)).foregroundStyle(T.muted).lineLimit(1) }
                ads
                AdminBadges(isAdmin: u.isAdmin == true, isOwner: u.isOwner == true, blocked: u.blocked == true, reports: u.reports ?? 0,
                            biz: u.bizPending == true, tm: u.tmPending == true, shop: u.shopPending == true, mailOk: u.emailVerified == false ? false : nil,
                            off: u.off, deleted: gone).padding(.top, 3)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.faint)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    /// «2 активных объявления · 2 на проверке · всего 5» — как userAds сайта; не помещается — вторая часть ниже.
    @ViewBuilder private var ads: some View {
        let all = u.listings ?? 0, live = u.active ?? 0, wait = u.pending ?? 0
        if all == 0 {
            Text("Нет объявлений").font(.on(13)).foregroundStyle(T.muted)
        } else {
            let more = [wait > 0 ? "\(wait) на проверке" : nil, all > live + wait ? "всего \(Fmt.number(all))" : nil].compactMap { $0 }.joined(separator: " · ")
            FlowLayout(spacing: 8) {
                Text(live > 0 ? "\(Fmt.number(live)) \(Fmt.plural(live, "активное объявление", "активных объявления", "активных объявлений"))" : "Нет активных объявлений").font(.on(13.5, .semibold)).foregroundStyle(live > 0 ? T.good : T.text)
                if !more.isEmpty { Text(more).font(.on(13)).foregroundStyle(T.muted) }
            }
            .lineLimit(1)
        }
    }
}

/// Плашки человека — как userBadges сайта.
struct AdminBadges: View {
    var isAdmin = false, isOwner = false, blocked = false
    var reports = 0
    var biz = false, tm = false, shop = false
    var mailOk: Bool? = nil
    var off: AccountOff? = nil
    var deleted = false

    var body: some View {
        let list = items
        if !list.isEmpty {
            FlowLayout(spacing: 6) { ForEach(list, id: \.text) { b in badge(b) } }
        }
    }

    private struct B { let text: String; let icon: String; let tone: Color }
    private var items: [B] {
        var b: [B] = []
        // Кто удалил или скрыл аккаунт — первым (offBadge сайта).
        if let off {
            if off.moderator { b.append(B(text: deleted ? "Стёрт модератором" : "Удалён модератором", icon: "trash.fill", tone: T.danger)) }
            else if deleted { b.append(B(text: "Удалил аккаунт", icon: "trash.fill", tone: T.text2)) }
            else if let at = off.deleteAt { b.append(B(text: "Удалится \(Fmt.date(at))", icon: "trash.fill", tone: T.warn)) }
            else { b.append(B(text: "Скрыл профиль", icon: "eye.slash.fill", tone: T.text2)) }
        } else if deleted { b.append(B(text: "Удалён", icon: "trash.fill", tone: T.text2)) }
        if isAdmin { b.append(B(text: isOwner ? "Владелец" : "Модератор", icon: "shield", tone: T.text2)) }
        if blocked { b.append(B(text: "Заблокирован", icon: "lock.fill", tone: T.danger)) }
        if reports > 0 { b.append(B(text: "Жалоб: \(reports)", icon: "flag.fill", tone: T.warn)) }
        if biz { b.append(B(text: "Заявка бизнеса", icon: "building.2.fill", tone: T.warn)) }
        if tm { b.append(B(text: "Заявка на бренд", icon: "checkmark.seal.fill", tone: T.warn)) }
        if shop { b.append(B(text: "Витрина на проверке", icon: "storefront.fill", tone: T.warn)) }
        if mailOk == false, !deleted, AppState.shared.config?.mail == true { b.append(B(text: "Почта не подтверждена", icon: "envelope", tone: T.text2)) }
        if mailOk == true { b.append(B(text: "Почта подтверждена", icon: "checkmark", tone: T.good)) }
        return b
    }

    private func badge(_ b: B) -> some View {
        Label(b.text, systemImage: b.icon).labelStyle(TightLabel())
            .font(.on(11.5, .bold)).foregroundStyle(b.tone)
            .padding(.horizontal, 8).frame(height: 22)
            .background(Capsule().fill(b.tone.opacity(0.12)))
    }
}

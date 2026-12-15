import SwiftUI

// «Люди» модерации (renderUsersAdmin сайта): поиск по имени, почте, телефону и №, фильтры с числами, список,
// «Показать ещё» по 30. Нажали — карточка пользователя (AdminUserView).
struct AdminUsersView: View {
    var initial: AdminUserFilter = .all
    @EnvironmentObject private var nav: Nav
    @State private var filter: AdminUserFilter = .all
    @State private var query = ""
    @State private var page: AdminUsersPage?
    @State private var items: [AdminUserRow] = []
    @State private var error: String?
    @State private var more = false
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                PageCover(title: filter == .biz ? "Проверка бизнеса" : "Люди", icon: "person.2.fill", tone: .blue)
                if let page {
                    Text("\(Fmt.number(page.total)) \(Fmt.plural(page.total, "человек", "человека", "человек"))").font(.on(14)).foregroundStyle(T.muted)
                }
                tabs
                search
                filters
                if page != nil {
                    if items.isEmpty {
                        EmptyState(icon: "person.crop.circle.badge.questionmark", title: "Никого не нашли", text: "Проверьте написание или уберите фильтр.")
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { i, u in
                                if i > 0 { Divider().overlay(T.line) }
                                Button { nav.push(.admin(.user(u.id))) } label: { AdminUserRowView(u: u) }.buttonStyle(.plain)
                            }
                        }
                        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.card))
                        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(T.line, lineWidth: 1))
                        if let page, items.count < page.total {
                            Button { Task { await loadMore() } } label: { if more { ProgressView() } else { Text("Показать ещё") } }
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
            TextField("Имя, email, телефон или № пользователя", text: $query)
                .font(.on(16)).focused($focused).submitLabel(.search)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .onSubmit { Task { await load() } }
            if !query.isEmpty {
                Button { query = ""; Task { await load() } } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(T.faint) }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16).frame(height: 50)
        .background(Capsule().fill(T.card))
        .overlay(Capsule().strokeBorder(focused ? T.accent : T.line, lineWidth: focused ? 1.5 : 1))
    }

    /// Вкладки раздела «Люди» — как у сайта; кроме «Люди», пока страницы сайта.
    private var tabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach([("Люди", ""), ("Сделки", "rep"), ("Чаты", "chats"), ("Поддержка", "support"), ("Бизнес", "biz")], id: \.0) { t, k in
                    let on = k.isEmpty ? filter != .biz : (k == "biz" && filter == .biz)
                    Button {
                        if k.isEmpty { filter = .all; Task { await load() } }
                        else if k == "biz" { filter = .biz; Task { await load() } }
                        else { nav.open(path: "/admin?status=\(k)") }
                    } label: {
                        Text(t).font(.on(14, .semibold)).foregroundStyle(on ? T.text : T.text2)
                            .padding(.horizontal, 16).frame(height: 38)
                            .background(Capsule().fill(on ? T.card : .clear).shadow(color: .black.opacity(on ? 0.08 : 0), radius: 5, y: 2))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
        }
        .background(Capsule().fill(T.surface))
    }

    /// Фильтры — капсулы с числом (chip сайта): выбранный — синий градиент.
    private var filters: some View {
        FlowLayout(spacing: 8) {
            ForEach(AdminUserFilter.allCases) { f in
                let on = filter == f
                Button { filter = f; Haptic.select(); Task { await load() } } label: {
                    HStack(spacing: 6) {
                        Text(f.title).font(.on(14, on ? .semibold : .medium))
                        if let n = page?.counts[f.rawValue] { Text("\(n)").font(.on(12, .bold)).opacity(0.65) }
                    }
                    .foregroundStyle(on ? .white : T.text2)
                    .padding(.horizontal, 16).frame(height: 40)
                    .background(Capsule().fill(on ? AnyShapeStyle(T.grad) : AnyShapeStyle(T.card)))
                    .overlay(Capsule().strokeBorder(on ? .clear : T.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func params(_ offset: Int) -> [String: String] {
        ["f": filter.rawValue, "q": query.trimmingCharacters(in: .whitespaces), "offset": String(offset)]
    }

    private func load() async {
        do {
            let p: AdminUsersPage = try await API.shared.get("/api/admin/users", query: params(0))
            page = p; items = p.items; error = nil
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

/// Строка человека: аватар, имя и почта, сколько объявлений, плашки (модератор, блок, жалобы, заявки).
struct AdminUserRowView: View {
    let u: AdminUserRow
    var body: some View {
        HStack(spacing: 12) {
            Avatar(name: u.name, url: u.avatar, size: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(u.name).font(.on(15, .bold)).foregroundStyle(T.text).lineLimit(1)
                if let e = u.email { Text(e).font(.on(13)).foregroundStyle(T.muted).lineLimit(1) }
                AdminBadges(isAdmin: u.isAdmin == true, isOwner: u.isOwner == true, blocked: u.blocked == true, reports: u.reports ?? 0,
                            biz: u.bizPending == true, tm: u.tmPending == true).padding(.top, 3)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.faint)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

/// Плашки человека — как userBadges сайта.
struct AdminBadges: View {
    var isAdmin = false, isOwner = false, blocked = false
    var reports = 0
    var biz = false, tm = false
    var mailOk: Bool? = nil

    var body: some View {
        let list = items
        if !list.isEmpty {
            FlowLayout(spacing: 6) { ForEach(list, id: \.text) { b in badge(b) } }
        }
    }

    private struct B { let text: String; let icon: String; let tone: Color }
    private var items: [B] {
        var b: [B] = []
        if isAdmin { b.append(B(text: isOwner ? "Владелец" : "Модератор", icon: "shield", tone: T.text2)) }
        if blocked { b.append(B(text: "Заблокирован", icon: "lock.fill", tone: T.danger)) }
        if reports > 0 { b.append(B(text: "Жалоб: \(reports)", icon: "flag.fill", tone: T.warn)) }
        if biz { b.append(B(text: "Заявка бизнеса", icon: "building.2.fill", tone: T.warn)) }
        if tm { b.append(B(text: "Заявка на бренд", icon: "checkmark.seal.fill", tone: T.warn)) }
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

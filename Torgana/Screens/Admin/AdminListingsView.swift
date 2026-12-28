import SwiftUI

// Модерация → «Объявления» (renderListingsAdmin сайта на телефоне): вкладки-капсулы со счётчиками очередей,
// поиск по тексту и почте автора, строки с автопроверкой, жалобами и апелляцией, решение прямо в строке.
struct AdminListingsView: View {
    var initial: AdminListingTab = .pending
    @EnvironmentObject private var nav: Nav
    @State private var tab: AdminListingTab = .pending
    @State private var query = ""
    @State private var items: [AdminQueueItem]?
    @State private var counts: [String: Int] = [:]
    @State private var error: String?
    @State private var ask: ReasonAsk?
    @State private var started = false
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                PageCover(title: "Объявления", icon: "tag.fill", tone: .blue)
                tabs
                search
                if let items {
                    if items.isEmpty {
                        EmptyState(icon: "tray", title: tab.empty.0, text: tab.empty.1)
                    } else {
                        let batches = AdminBatch.of(items.filter { $0.status == "pending" && ($0.reports ?? 0) == 0 && $0.appealAt == nil }.map { (id: $0.id, uid: $0.user.id, name: $0.user.name) })
                        ForEach(items) { i in
                            if i.status == "pending" && (i.reports ?? 0) == 0 && i.appealAt == nil {   // вариант B 16.12 — как в пульте
                                if let b = batches[i.id] { AdminBatchCard(batch: b, ask: $ask) }   // 1.106.0: пачка от одного автора
                                AdminPendingRow(id: i.id, title: i.title, photo: i.photo, price: Fmt.price(i.price, unit: i.priceUnit),
                                                meta: [i.user.name, i.city, adminAgo(i.updatedAt ?? 0)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
                                                flags: i.flags, checks: (i.checks ?? []).map(\.text), edited: i.edited, ask: $ask) { await load() }
                            } else { row(i) }
                        }
                    }
                } else if let error {
                    LoadFailed(error: error) { await load() }
                } else {
                    SkeletonRows(count: 5, image: 64)
                }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .sitePage()
        .refreshable { await load() }
        .task { if !started { started = true; tab = initial }; await load() }
        .sheet(item: $ask) { a in ReasonSheet(ask: a) { await load() } }
    }

    /// Вкладки — как seg adm-tabs сайта: выбранная белая, у очередей число.
    private var tabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(AdminListingTab.allCases) { t in
                    let on = t == tab
                    Button { tab = t; items = nil; Haptic.select(); Task { await load() } } label: {
                        HStack(spacing: 6) {
                            Text(t.title).font(.on(14, .semibold))
                            if t.counted, let n = counts[t.rawValue], n > 0 { Text("\(n)").font(.on(13, .heavy)).foregroundStyle(T.muted) }
                        }
                        .foregroundStyle(on ? T.text : T.text2)
                        .padding(.horizontal, 14).frame(height: 38)
                        .background(Capsule().fill(on ? T.card : .clear).shadow(color: .black.opacity(on ? 0.08 : 0), radius: 5, y: 2))
                    }
                    .buttonStyle(.plain)
                }
                Button { nav.push(.admin(.works)) } label: {   // портфолио мастеров (сайт 1.147.0)
                    HStack(spacing: 6) {
                        Text("Работы").font(.on(14, .semibold))
                        if let n = counts["works"], n > 0 { Text("\(n)").font(.on(13, .heavy)).foregroundStyle(T.muted) }
                    }
                    .foregroundStyle(T.text2).padding(.horizontal, 14).frame(height: 38)
                }
                .buttonStyle(.plain)
            }
            .padding(4)
        }
        .background(Capsule().fill(T.sunken))
    }

    private var search: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium)).foregroundStyle(T.muted)
            TextField("Текст объявления или email автора", text: $query)
                .font(.on(16)).focused($focused).submitLabel(.search)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .onSubmit { Task { await load() } }
            if !query.isEmpty {
                Button { query = ""; Task { await load() } } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(T.faint) }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16).frame(height: 50)
        .background(Capsule().fill(T.raised))
        .overlay(Capsule().strokeBorder(focused ? T.accent : T.line, lineWidth: focused ? 1.5 : 1))
    }

    /// Строка: фото, название, цена · раздел · город, автор (почта) и когда; автопроверка, жалобы, апелляция; решение.
    private func row(_ i: AdminQueueItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { nav.push(.admin(.listing(i.id))) } label: {
                HStack(alignment: .top, spacing: 12) {
                    RemoteImage(url: API.shared.media(i.photo)).frame(width: 72, height: 72)
                        .background(T.surface).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(i.title).font(.on(15.5, .bold)).foregroundStyle(T.text).multilineTextAlignment(.leading).lineLimit(2)
                        Text("\(Fmt.price(i.price, unit: i.priceUnit)) · \(AdminNames.category(i.category)) · \(i.city ?? "")")
                            .font(.on(13.5, .semibold)).foregroundStyle(T.text2).lineLimit(1)
                        Text("\(i.user.name)\(i.user.email.map { " (\($0))" } ?? "")\(i.user.blocked == true ? " · заблокирован" : "") · \(Fmt.dayTime(i.updatedAt))")
                            .font(.on(12.5)).foregroundStyle(T.muted).lineLimit(2).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(.plain)
            AdminCheckChips(flags: i.flags, checks: i.checks ?? [])
            if let n = i.reports, n > 0 { note("Жалоб:", "\(n)") }
            if i.appealAt != nil { note("Апелляция:", i.appealText ?? "") }
            AdminActionsView(list: AdminDecision.actions(id: i.id, status: i.status, rejectFinal: i.rejectFinal, appealAt: i.appealAt, reports: i.reports ?? 0, open: true),
                             ask: $ask) { await load() }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raised))
    }

    private func note(_ k: String, _ v: String) -> some View {
        (Text(k + " ").font(.on(14, .bold)) + Text(v).font(.on(14)))
            .foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(T.warnSoft))
    }

    private func load() async {
        do {
            async let page: AdminQueuePage = API.shared.get("/api/admin/listings", query: ["status": tab.rawValue, "q": query.trimmingCharacters(in: .whitespaces)])
            async let stats: [String: Int] = API.shared.get("/api/admin/stats")
            let (p, s) = try await (page, stats)
            items = p.items; counts = s; error = nil
        } catch { if !error.isCancellation { self.error = error.userMessage("Не получилось загрузить объявления") } }
    }
}

/// Плашки автопроверки: «Похоже на запрещённое» красным, остальное — серым со значком (checkChips сайта).
struct AdminCheckChips: View {
    let flags: String?
    let checks: [AdminCheck]
    var body: some View {
        if flags?.isEmpty == false || !checks.isEmpty {
            FlowLayout(spacing: 6) {
                if let f = flags, !f.isEmpty { chip("exclamationmark.triangle", "Похоже на запрещённое: \(f)", T.danger, T.dangerSoft) }
                ForEach(checks, id: \.self) { c in chip(c.icon, c.text, T.text2, T.surface) }
            }
        }
    }
    private func chip(_ icon: String, _ t: String, _ fg: Color, _ bg: Color) -> some View {
        Label(t, systemImage: icon).labelStyle(TightLabel())
            .font(.on(12.5, .semibold)).foregroundStyle(fg)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Capsule().fill(bg))
    }
}

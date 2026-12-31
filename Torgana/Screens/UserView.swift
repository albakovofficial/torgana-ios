import SwiftUI

// Страница продавца (1.100.0, дизайн «Воздух» — утверждён 16.12, как viewUser сайта): шапка с обложкой, под именем —
// коралловая «+ Подписаться» (тариф продавца покупателю не показываем), в углу «⋯» (поделиться, ссылка, пожаловаться,
// чёрный список), снизу шапки — белая «Написать продавцу». Ниже карточка «О магазине» с числами и уровнем (по нему —
// «Отзывы»), затем объявления: у магазина — «Главное в магазине», поиск, разделы и порядок витрины.
// Своя страница не открывается: свой профиль — ProfileView.
struct UserView: View {
    let id: Int
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @StateObject private var feed = Feed()
    @State private var scrolled = false   // шапку прокрутили — под часами снова матовая полоса
    @State private var moreOpen = false   // меню «⋯»
    @State private var user: PublicUser?
    @State private var sections: [ShopSection] = []
    @State private var pinned: [ListingCard] = []
    @State private var error: String?
    @State private var confirmBlock = false
    @State private var pick: [ListingCard]?
    @State private var tab = "ads"
    /// 21.12: открыть сразу вкладку «Отзывы» (кнопка «Отзывы о продавце», ссылка /u/1?tab=reviews).
    @MainActor static var reviewsFor: Int?
    @State private var q = ""
    @State private var section = ""
    @State private var sort = ""

    /// «Написать» — о любом его объявлении; примеру, официальному аккаунту и заблокированному — нельзя (1.67.0).
    private func canWrite(_ u: PublicUser) -> Bool {
        (u.activeCount ?? 0) > 0 && u.demo != true && u.block != "me" && u.shop?.official != true
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let u = user {
                        // Стрелка «Назад» — на самой обложке, в левом углу (как на холсте); обложка заходит под часы.
                        AirHero(name: u.shop?.name ?? u.name, avatar: u.avatar, cover: u.shop?.cover, shop: u.shop != nil,
                                verified: u.badges?.sealed == true, bleed: true,
                                side: canWrite(u) ? AnyView(AirWriteCircle(label: u.shop != nil ? "Написать магазину" : "Написать продавцу") { write(u) }) : nil, style: u.style) {
                            if u.demo != true { AirFollow(on: u.following == true, dark: u.shop?.cover != nil || u.style?.coverId != nil) { follow(u) } }
                        } corner: {
                            HStack { BackButton(onCover: true); Spacer(); more(u) }
                        } actions: { EmptyView() }
                        .padding(.horizontal, -20)   // шапка во всю ширину экрана
                        .onGeometryChange(for: Bool.self) { $0.frame(in: .global).maxY < 140 } action: { scrolled = $0 }
                        if u.demo == true {
                            Label("Пример продавца — так выглядит профиль на Торгане", systemImage: "info.circle")
                                .font(.on(13.5, .medium)).foregroundStyle(T.text2).padding(.top, 12)
                        }
                        if let off = u.off {
                            VStack(alignment: .leading, spacing: 6) {
                                AdminBadges(off: off)
                                Text("Профиль видно только модераторам").font(.on(13)).foregroundStyle(T.muted)
                            }
                            .padding(.top, 12)
                        }
                        if u.block == "me" { blocked(u).padding(.top, 12) }
                        if u.status != nil || u.docs != nil { SellerPlates(status: u.status, docs: u.docs).padding(.top, 16) }
                        let active = u.activeCount ?? 0, fans = u.followers ?? 0
                        AirInfoCard(shop: u.shop, nums: [(active, u.sales?.deals == true ? Fmt.plural(active, "объявление", "объявления", "объявлений") : "в продаже"), (fans, Fmt.plural(fans, "подписчик", "подписчика", "подписчиков"))],
                                    sales: u.sales, rep: u.shop?.official == true ? nil : u.rep, onReviews: { tab = "reviews" }) {
                            if let since = AirFmt.since(u.joinedAt) { Text(since).font(.on(12.5)).foregroundStyle(T.muted).frame(maxWidth: .infinity) }
                        }
                        .padding(.top, 16)
                        if let a = u.awards, !a.got.isEmpty { ShelfCard(got: a.got, of: a.of).padding(.top, 16) }
                        HStack(spacing: 10) {
                            Text(tab == "reviews" ? "Отзывы" : u.shop != nil ? "Витрина" : "Объявления").font(.on(22, .heavy)).foregroundStyle(T.text)
                            Spacer()
                            if tab == "reviews" {
                                Button { tab = "ads" } label: { Label("К объявлениям", systemImage: "chevron.left").font(.on(14, .bold)) }
                                    .foregroundStyle(T.text).padding(.horizontal, 14).frame(height: 38).background(Capsule().fill(T.sunken)).buttonStyle(.plain)
                            }
                        }
                        .padding(.top, 20)
                        .id("tabs")
                        if tab == "reviews" {
                            ReviewsPanel(userId: u.id).padding(.top, 14)   // 21.12: отзывы вместо уровня
                        } else {
                            ads(u).padding(.top, 14)
                        }
                    } else if let error {
                        PageHeader().padding(.bottom, 14)
                        LoadFailed(title: "Не открылось", error: error) { await load() }
                    } else {
                        PageHeader().padding(.bottom, 14)
                        SkeletonProfile()
                    }
                }
                .padding(.horizontal, 20)
                TabBarSpace()
            }
            .ignoresSafeArea(.container, edges: user == nil ? [] : .top)   // обложка — под часами (AirHero bleed)
            #if DEBUG
            .task {   // снимок «/u/4#bottom» — витрина магазина
                guard UserDefaults.standard.bool(forKey: "bottom") else { return }
                try? await Task.sleep(nanoseconds: 3_000_000_000)   // медленный симулятор CI: дождаться данных
                proxy.scrollTo("tabs", anchor: .top)
            }
            #endif
        }
        .scrollDismissesKeyboard(.interactively)
        .sitePage(glass: scrolled || user == nil)
        .overlay { moreMenu }
        .sheet(isPresented: $confirmBlock) {
            if let u = user { BlockSheet(name: u.name, avatar: u.avatar, blocked: u.block == "me") { await toggleBlock() } }
        }
        .sheet(item: Binding(get: { pick.map(PickList.init) }, set: { pick = $0?.items })) { p in
            WritePicker(name: user?.shop?.name ?? user?.name ?? "", shop: user?.shop != nil, items: p.items) { lid in pick = nil; Task { await app.openChat(listingId: lid) } }
        }
        .refreshable { await load(); await feed.reload(query) }
        .task {
            if user == nil { await load() }
            // снимки CI: «-sheet write» — профиль с открытым выбором «О каком объявлении написать»
            if UserDefaults.standard.string(forKey: "sheet") == "write", let u = user { write(u) }
        }
        .onAppear { if Self.reviewsFor == id { Self.reviewsFor = nil; tab = "reviews" } }
        .task(id: [q, section, sort]) {
            // Поиск по витрине — после паузы в наборе (как на сайте, 0,4 с).
            if !q.isEmpty { try? await Task.sleep(nanoseconds: 400_000_000) }
            guard !Task.isCancelled else { return }
            await feed.reload(query)
        }
    }

    private var query: SearchQuery {
        var s = SearchQuery()
        s.user = String(id)
        s.q = q.trimmingCharacters(in: .whitespaces)
        s.sort = sort
        if section.hasPrefix("sub:") { s.sub = String(section.dropFirst(4)) }
        if section.hasPrefix("category:") { s.category = String(section.dropFirst(9)) }
        return s
    }

    // Объявления: закреплённые, инструменты витрины, лента («О магазине» — в карточке выше).
    @ViewBuilder private func ads(_ u: PublicUser) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if !pinned.isEmpty {
                Label("Главное в магазине", systemImage: "pin.fill").font(.on(18, .heavy)).foregroundStyle(T.text)
                ListingGrid(items: pinned, seller: false)
            }
            if u.shop != nil && (u.activeCount ?? 0) > 0 { shopTools(u) }
            FeedView(feed: feed, emptyTitle: q.isEmpty && section.isEmpty ? "Активных объявлений нет" : "Ничего не нашлось",
                     emptyText: q.isEmpty && section.isEmpty ? "Загляните позже." : "Попробуйте другие слова или раздел.", seller: false)
        }
    }

    // Поиск в магазине, порядок, разделы (.shop-tools).
    private func shopTools(_ u: PublicUser) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .semibold)).foregroundStyle(T.muted)
                    TextField("Поиск в магазине", text: $q).font(.on(15.5)).submitLabel(.search)
                    if !q.isEmpty { Button { q = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(T.faint) }.buttonStyle(QuietStyle()).accessibilityLabel("Очистить") }
                }
                .padding(.horizontal, 14).frame(height: 44)
                .background(Capsule().fill(T.sunken))
                Menu {
                    Picker("Порядок", selection: $sort) {
                        Text("Сначала новые").tag("")
                        Text("Сначала дешевле").tag("cheap")
                        Text("Сначала дороже").tag("expensive")
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down").font(.system(size: 15, weight: .semibold)).foregroundStyle(sort.isEmpty ? T.text : T.accent)
                        .frame(width: 44, height: 44).background(Circle().fill(sort.isEmpty ? T.surface : T.accentSoft))
                }
                .accessibilityLabel("Порядок")
            }
            if sections.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Chip(title: "Все \(u.activeCount ?? 0)", on: section.isEmpty) { section = "" }
                        ForEach(sections, id: \.key) { x in Chip(title: "\(x.name) \(x.n)", on: section == x.key) { section = x.key } }
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.horizontal, -20)
            }
        }
    }

    // «Вы заблокировали …» — с кнопкой «Разблокировать» (.pub-blocked); кнопка — под текстом.
    private func blocked(_ u: PublicUser) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "nosign").font(.system(size: 16, weight: .semibold)).foregroundStyle(T.danger)
                    .frame(width: 36, height: 36).background(Circle().fill(T.raised))
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(u.name) — в чёрном списке").font(.on(14.5, .bold)).foregroundStyle(T.text)
                    Text("Писать вам нельзя, объявлений этого продавца нет в вашей ленте и поиске.").font(.on(13)).foregroundStyle(T.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            Button("Разблокировать") { confirmBlock = true }
                .font(.on(14, .semibold)).foregroundStyle(T.text)
                .padding(.horizontal, 16).frame(height: 36).background(Capsule().fill(T.raised))
                .buttonStyle(.plain)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.dangerSoft))
    }

    private func follow(_ u: PublicUser) {
        Task { if let r = await app.follow(u.id, !(u.following ?? false)) { user?.following = r.following; if let n = r.followers { user?.followers = n } } }
    }

    /// «⋯» — открывает меню-карточку (вариант C «Капсулы», 16.12): поделиться, ссылка, написать; красным — пожаловаться и чёрный список.
    private func more(_ u: PublicUser) -> some View {
        Button { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { moreOpen = true }; Haptic.select() } label: { AirCircle(icon: "ellipsis") }
            .buttonStyle(.plain)
            .accessibilityLabel("Ещё")
    }

    private func writeAction(_ u: PublicUser) -> @MainActor () -> Void { { write(u) } }

    @ViewBuilder private var moreMenu: some View {
        if moreOpen, let u = user {
            AirCapsMenu(url: API.shared.url("/u/\(u.id)"), title: u.shop?.name ?? u.name,
                        write: canWrite(u) ? writeAction(u) : nil,
                        danger: app.me == nil ? [] : [
                            .init(id: "report", icon: "flag", title: "Пожаловаться") { nav.push(.supportNew(about: "u\(u.id)")) },
                            .init(id: "block", icon: u.block == "me" ? "hand.raised.slash" : "nosign", title: u.block == "me" ? "Убрать из чёрного списка" : "В чёрный список") { confirmBlock = true }
                        ]) { withAnimation(.easeOut(duration: 0.2)) { moreOpen = false } }
        }
    }

    /// Переписка всегда об объявлении: одно — сразу в чат, несколько — выбрать (как writePicker сайта).
    private func write(_ u: PublicUser) {
        guard app.me != nil else { app.requireLogin(); return }
        Task {
            do {
                let page: ListingsPage = try await API.shared.get("/api/listings", query: ["user": String(id), "limit": "60"])
                if page.items.isEmpty { app.show("Сейчас у продавца нет объявлений", bad: true) }
                else if page.items.count == 1 { await app.openChat(listingId: page.items[0].id) }
                else { pick = page.items }
            } catch { app.fail(error) }
        }
    }

    private func load() async {
        do {
            let r: UserResponse = try await API.shared.get("/api/users/\(id)")
            user = r.user
            sections = r.sections ?? []
            pinned = r.pinned ?? []
            error = nil
        } catch is CancellationError {} catch { if user == nil { self.error = error.userMessage() } }
    }

    private func toggleBlock() async {
        do {
            if user?.block == "me" {
                _ = try await API.shared.send("DELETE", "/api/blocks/\(id)", body: Optional<[String: String]>.none) as JSONValue
                user?.block = nil
            } else {
                _ = try await API.shared.post("/api/blocks", ["userId": id], as: JSONValue.self)
                user?.block = "me"
            }
            Haptic.success()
        } catch { app.fail(error) }
    }
}

private struct PickList: Identifiable {
    let items: [ListingCard]
    var id: Int { items.first?.id ?? 0 }
}

/// «Написать продавцу»: о каком объявлении переписка.
struct WritePicker: View {
    let name: String
    var shop = false
    let items: [ListingCard]
    let choose: (Int) -> Void
    @State private var q = ""

    // 21.12: мягкий стиль — шапка, вдавленный поиск, объявления в приподнятой панели.
    var body: some View {
        let shown = items.filter { q.isEmpty || $0.title.lowercased().contains(q.lowercased()) }
        VStack(spacing: 0) {
            SoftSheetHeader(title: shop ? "Написать магазину" : "Написать продавцу")
            Text("\(name) · выберите объявление — переписка будет о нём, так проще ответить.")
                .font(.on(13.5)).foregroundStyle(T.muted).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 22).padding(.bottom, 10)
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .semibold)).foregroundStyle(T.muted)
                TextField("Найти по названию", text: $q).font(.on(16)).autocorrectionDisabled()
            }
            .modifier(InputBox())
            .padding(.horizontal, 16).padding(.bottom, 12)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { n, i in
                        if n > 0 { SoftDivider() }
                        Button { choose(i.id) } label: {
                            HStack(spacing: 12) {
                                RemoteImage(url: API.shared.media(i.photo)).frame(width: 52, height: 52).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(i.title).font(.on(15, .semibold)).foregroundStyle(T.text).lineLimit(2).multilineTextAlignment(.leading)
                                    Text(Fmt.price(i.price, unit: i.priceUnit)).font(.on(14)).foregroundStyle(T.muted)
                                }
                                Spacer(minLength: 6)
                                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(T.faint)
                            }
                            .padding(.vertical, 10).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    if shown.isEmpty { Text("Ничего не нашлось").font(.on(15)).foregroundStyle(T.muted).padding(.vertical, 18) }
                }
                .padding(.horizontal, 16).panel(radius: 22, padding: 0)
                .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(T.bg.ignoresSafeArea())
        .presentationBackground(T.bg)
        .presentationDragIndicator(.visible)
    }
}

import SwiftUI

// Профиль (1.100.0, дизайн «Воздух» — утверждён 16.12, как /profile сайта): шапка с обложкой (у магазина — своя),
// карточка с тремя числами и оценкой по отзывам, инструменты тарифа (свёрнуты), плитки разделов, «Мои объявления» или «Репутация».
// В правом углу шапки — «Поделиться», «Изменить» и меню ≡ (16.12: колокольчика нет, разделы и инструменты тарифа — в ≡).
// Обложка заходит под строку состояния; матовая полоса под часами появляется, когда шапку прокрутили.
struct ProfileView: View {
    @AppStorage("theme") private var theme = ""   // подпись «Оформление» меняется сразу
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @StateObject private var store = MyListingsStore()
    @ObservedObject private var style = StyleStore.shared
    @State private var pub: PublicUser?
    @State private var scrolled = false   // шапку прокрутили — под часами снова матовая полоса

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {   // без промежутка над шапкой: обложка начинается сразу под часами
                    Color.clear.frame(height: 0).id("tab-top")
                    if let me = app.me {
                        let shop = pub?.shop, dark = shop?.cover != nil || style.mine?.coverId != nil
                        AirHero(name: shop?.name ?? me.name, avatar: me.avatar, cover: shop?.cover, shop: shop != nil,
                                verified: me.badges?.sealed == true, onAvatar: { nav.push(.settings(.profile)) }, bleed: true, style: style.mine) {
                            if let plan = me.plan { AirPlanPill(pro: plan.id == "pro", dark: dark) }
                            else if shop?.official == true { AirPlanPill(pro: false, official: true, dark: dark) }
                        } corner: {
                            HStack(spacing: 8) {
                                Spacer()
                                ShareButton(url: API.shared.url("/u/\(me.id)"), title: "\(shop?.name ?? me.name) на Торгане", photo: me.avatar) { AirCircle(icon: "square.and.arrow.up") }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Поделиться профилем")
                                Button { nav.push(shop != nil ? .business(.shop) : .settings(.profile)) } label: { AirCircle(icon: "pencil") }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(shop != nil ? "Изменить витрину" : "Изменить профиль")
                                // ≡ — в правом углу (16.12): разделы, инструменты тарифа, помощь, выход — в шторке SiteMenu
                                Button { app.menuOpen = true } label: { AirCircle(icon: "line.3.horizontal") }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Меню")
                            }
                        } actions: { EmptyView() }
                        .onGeometryChange(for: Bool.self) { $0.frame(in: .global).maxY < 140 } action: { scrolled = $0 }
                        VStack(alignment: .leading, spacing: 16) {
                            if pub == nil && store.items.isEmpty && store.loading { SkeletonProfile() }
                            AirInfoCard(shop: shop, nums: numbers(me), sales: pub?.sales, onSales: { nav.profileTab = "ads"; if let p = MyPlace(key: "sold") { nav.my = p } }, rep: shop?.official == true ? nil : (pub?.rep ?? me.rep), onReviews: { nav.profileTab = "reviews" }) {
                                if let plan = me.plan, let until = plan.until {
                                    Text("Тариф «\(plan.name ?? "Магазин")» \(plan.trial == true ? "бесплатно " : "")до \(Fmt.day(until))")
                                        .font(.on(12.5)).foregroundStyle(T.muted).frame(maxWidth: .infinity)
                                }
                            }
                            if !style.failed {   // сервер ещё без коллекции или нет связи — не показываем пустую полку
                                ShelfCard(got: style.got.sorted { ($0.at ?? 0) < ($1.at ?? 0) }.map(\.id), of: style.my == nil ? 0 : Award.all.count) { nav.push(.style(.win)) }
                                SeasonBanner()
                            }
                            head(me).id("tabs")
                            switch nav.profileTab {
                            case "reviews": MyTradesPanel()
                            default: MyListingsSection(store: store)
                            }
                        }
                        .padding(.horizontal, 20).padding(.top, 24)
                    }
                    TabBarSpace()
                }
            }
            .ignoresSafeArea(.container, edges: app.me == nil ? [] : .top)   // обложка — под часами (AirHero bleed)
            .onChange(of: nav.toTop[.profile]) { _, _ in withAnimation(.spring(response: 0.45, dampingFraction: 0.9)) { proxy.scrollTo("tab-top", anchor: .top) } }
            .onChange(of: nav.profileTab) { _, _ in withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo("tabs", anchor: .top) } }
            #if DEBUG
            .task {   // снимок «/profile?status=…#bottom» — сразу к своим объявлениям
                guard UserDefaults.standard.bool(forKey: "bottom") else { return }
                try? await Task.sleep(nanoseconds: 3_000_000_000)   // медленный симулятор CI: дождаться данных
                proxy.scrollTo("tabs", anchor: .top)
            }
            #endif
        }
        .sitePage(glass: scrolled || app.me == nil)
        .refreshable { await app.refreshMe(); await reload() }
        .task(id: app.me?.id) { await reload() }
        .onAppear(perform: openList)
        .onChange(of: nav.profileList) { _, _ in openList() }
        .onChange(of: nav.tab) { _, t in if t == .profile && app.me != nil { Task { await store.load() } } }   // подали объявление, оставили черновик — уже в списке
        .onChange(of: app.me?.id) { _, _ in openList() }
    }

    // «Мои объявления» и «+ Разместить»; на вкладке «Отзывы и сделки» — «‹ К объявлениям».
    private func head(_ me: Me) -> some View {
        HStack(spacing: 10) {
            Text(nav.profileTab == "reviews" ? "Отзывы и сделки" : "Мои объявления").font(.on(22, .heavy)).foregroundStyle(T.text)
            Spacer()
            if nav.profileTab == "reviews" {
                Button { nav.profileTab = "ads" } label: { Label("К объявлениям", systemImage: "chevron.left").font(.on(14, .bold)) }
                    .foregroundStyle(T.text).padding(.horizontal, 14).frame(height: 38).background(Capsule().fill(T.raisedSm)).buttonStyle(.plain)
            } else if !store.items.isEmpty || !store.drafts.isEmpty || store.loading {   // пока пусто — кнопка только в карточке «Ваше первое объявление»
                Button { nav.open(path: "/new") } label: { Label("Разместить", systemImage: "plus").font(.on(14, .bold)) }
                    .foregroundStyle(T.accent).padding(.horizontal, 14).frame(height: 38).background(Capsule().fill(T.raisedSm)).buttonStyle(.plain)
            }
        }
        .padding(.top, 4)
    }

    private func numbers(_ me: Me) -> [(Int, String)] {
        let a = store.count(MyStatus.active), f = pub?.followers ?? me.followers ?? 0
        return [(a, Fmt.plural(a, "активное", "активных", "активных")), (f, Fmt.plural(f, "подписчик", "подписчика", "подписчиков"))]
    }

    /// Открыли профиль из push или по ссылке — сразу на нужной вкладке. Вкладка хранится в Nav: после загрузки профиля
    /// экраны собираются заново (.id(app.session)), и выбранная в самом экране «Отзывы и сделки» терялась.
    private func openList() {
        guard let t = nav.profileList, app.me != nil else { return }
        if t == "reviews" || t == "rep" { nav.profileTab = "reviews" } else if let p = MyPlace(key: t) { nav.profileTab = "ads"; nav.my = p }
        nav.profileList = nil
    }

    private func reload() async {
        guard let me = app.me else { return }
        async let looks: Void = style.load()
        if let r: UserResponse = try? await API.shared.get("/api/users/\(me.id)") { pub = r.user }
        await store.load()
        await looks
    }
}

// Push на этом iPhone: включить, проверить, выключить — в Настройках → Уведомления. То же, что на странице настроек сайта (через PushManager).
struct PushCard: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var push = PushManager.shared
    @Environment(\.scenePhase) private var phase
    @State private var perm: PushManager.Permission = .granted
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: push.on ? "bell.badge.fill" : "bell.slash")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(push.on ? .white : T.accent)
                    .frame(width: 44, height: 44)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(push.on ? AnyShapeStyle(T.grad) : AnyShapeStyle(T.accentSoft)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(push.on ? "Push включены на этом iPhone" : perm == .denied ? "Уведомления запрещены" : "Push выключены")
                        .font(.on(16, .bold)).foregroundStyle(T.text)
                    Text(push.on ? "Сообщения, модерация, снижение цен и новое в подписках"
                         : perm == .denied ? "Разрешите их в Настройках iPhone → Торгана → Уведомления"
                         : "Сообщим о новых сообщениях, решениях модерации и снижении цен")
                        .font(.on(13)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                if push.on {
                    Button("Проверить") { run("Отправили проверочное уведомление") { try await push.test() } }
                        .buttonStyle(TButton(kind: .soft, height: 42))
                    Button("Выключить") { run("Уведомления на этом iPhone выключены") { await push.turnOff() } }
                        .buttonStyle(TButton(kind: .line, height: 42))
                } else if perm == .denied {
                    Button("Открыть настройки") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }
                        .buttonStyle(TButton(kind: .accent, height: 42))
                } else {
                    Button { run("Уведомления включены") { try await push.turnOn() } } label: { Label("Включить уведомления", systemImage: "bell") }
                        .buttonStyle(TButton(kind: .accent, height: 42))
                }
            }
            .disabled(busy)
            .opacity(busy ? 0.6 : 1)
        }
        .panel(radius: 24, padding: 16)
        .padding(.vertical, 4)
        .task { await reload() }
        .onChange(of: phase) { _, p in if p == .active { Task { await reload() } } }   // вернулись из Настроек iPhone
    }

    private func reload() async {
        perm = await push.permission()
        await push.refresh()
    }

    private func run(_ ok: String, _ work: @escaping () async throws -> Void) {
        busy = true
        Task {
            do { try await work(); app.show(ok) } catch { app.fail(error) }
            await reload()
            busy = false
        }
    }
}

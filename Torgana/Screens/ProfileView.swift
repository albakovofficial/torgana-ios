import SwiftUI

// Профиль = ваша витрина (решение 25.11, «вариант 2»): сверху та же карточка, что видят покупатели (SellerCard), —
// с «Изменить профиль» и «Поделиться»; под ней вкладки «Объявления» (свои, шесть статусов — Screens/MyListings)
// и «Репутация» (своя: задания до уровня и жалобы — MyReputation). Остальное — в меню ≡ (SiteMenu).
struct ProfileView: View {
    @AppStorage("theme") private var theme = ""   // подпись «Оформление» меняется сразу
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @Environment(\.dynamicTypeSize) private var typeSize
    @StateObject private var store = MyListingsStore()
    @State private var pub: PublicUser?
    @State private var tab = "ads"

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                Color.clear.frame(height: 0).id("tab-top")
                VStack(alignment: .leading, spacing: 0) {
                    if let me = app.me {
                        if let u = pub {
                            SellerCard(user: u, count: active, own: true) { ownActions(u) }
                                .padding(.horizontal, -20)   // шапка во всю ширину экрана (решение 7.12)
                        } else {
                            SkeletonProfile().padding(.top, 12)
                        }
                        // 1.66.0: только «Объявления» и «Репутация»; всё из бывшего «Ещё» — в меню ≡ (SiteMenu, вариант A «Плитки»).
                        Seg(items: [("ads", "Объявления"), ("rep", "Репутация")], value: $tab,
                            level: ("rep", pub?.rep?.level ?? me.rep?.level ?? 0))
                            .padding(.top, 18)
                            .id("tabs")
                        switch tab {
                        case "rep": MyReputationPanel().padding(.top, 14)
                        default: MyListingsSection(store: store).padding(.top, 14)
                        }
                    }
                }
                .padding(.horizontal, 20)
                TabBarSpace()
            }
            .onChange(of: nav.toTop[.profile]) { _, _ in withAnimation(.spring(response: 0.45, dampingFraction: 0.9)) { proxy.scrollTo("tab-top", anchor: .top) } }
            #if DEBUG
            .task {   // снимок «/profile?status=…#bottom» — сразу к своим объявлениям
                guard UserDefaults.standard.bool(forKey: "bottom") else { return }
                try? await Task.sleep(nanoseconds: 3_000_000_000)   // медленный симулятор CI: дождаться данных
                proxy.scrollTo("tabs", anchor: .top)
            }
            #endif
        }
        // Шапки нет (решение 7.12): колокольчик и меню ≡ — кругами в правом верхнем углу профиля, на месте при прокрутке.
        .overlay(alignment: .topTrailing) {
            if app.me != nil {
                HStack(spacing: 8) { BellButton(size: 44); MenuButton(size: 44) }.padding(.top, 10).padding(.trailing, 16)
            }
        }
        .sitePage()
        .refreshable { await app.refreshMe(); await reload() }
        .task(id: app.me?.id) { await reload() }
        .onAppear(perform: openList)
        .onChange(of: nav.profileList) { _, _ in openList() }
        .onChange(of: app.me?.id) { _, _ in openList() }
    }

    /// Открыли профиль из push — сразу на нужной вкладке своих объявлений. Пока профиль не загрузился, вкладку не трогаем:
    /// после входа экраны собираются заново (.id(app.session)), и выбранная до этого «Репутация» терялась.
    private func openList() {
        guard let t = nav.profileList, app.me != nil else { return }
        if t == "rep" { tab = "rep" } else if let s = MyStatus(rawValue: t) { tab = "ads"; store.tab = s }
        nav.profileList = nil
    }

    private func reload() async {
        guard let me = app.me else { return }
        if let r: UserResponse = try? await API.shared.get("/api/users/\(me.id)") { pub = r.user }
        await store.load()
    }

    private var active: Int { store.count(.active) }

    // «Изменить профиль» — тёмная, «Поделиться» — круглая рядом (решение 7.12); крупный шрифт — друг под другом, с подписью.
    private func ownActions(_ u: PublicUser) -> some View {
        let big = typeSize.isAccessibilitySize
        let layout = big ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button { nav.push(.settings(.profile)) } label: { Text("Изменить профиль") }
                .buttonStyle(TButton(kind: .dark, height: 48))
            ShareLink(item: API.shared.url("/u/\(u.id)"), subject: Text(u.name)) {
                Group {
                    if big { Label("Поделиться", systemImage: "square.and.arrow.up").font(.on(15, .semibold)).frame(maxWidth: .infinity) }
                    else { Image(systemName: "square.and.arrow.up").font(.system(size: 17, weight: .semibold)).frame(width: 48) }
                }
                .foregroundStyle(T.text).frame(height: 48).background(Capsule().fill(T.surface))
            }
            .accessibilityLabel("Поделиться")
        }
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

import SwiftUI

// Настройки — родные экраны (запросы те же, что у страницы настроек сайта: PATCH /api/me, /api/blocks, /api/me/password…).
// 27.11 (вариант A): всё о самом профиле — фото, имя, телефон, почта и удаление — один экран «Профиль» (ProfileEditForm);
// «Вход и безопасность» — SignInSettings; «Для бизнеса» — Screens/Business.
enum SettingsSection: String, Hashable {
    case profile, notify, password, look, blocks, docs, status

    /// Якорь раздела на странице настроек сайта (#s-photo — старая ссылка на фото).
    init?(hash: String) {
        switch hash {
        case "sf", "s-acc", "s-photo": self = .profile
        case "sn": self = .notify
        case "sp": self = .password
        case "s-look": self = .look
        case "s-block": self = .blocks
        case "s-docs": self = .docs
        case "s-biz": self = .status
        default: return nil
        }
    }

    var title: String {
        switch self {
        case .profile: return "Профиль"
        case .notify: return "Уведомления"
        case .password: return "Вход и безопасность"
        case .look: return "Оформление"
        case .blocks: return "Чёрный список"
        case .docs: return "Документы"
        case .status: return "Статус продавца"
        }
    }

    /// Значок, тон и подпись — одни для строки в «Профиле» и для шапки раздела (PageCover).
    var icon: String {
        switch self {
        case .profile: return "person.fill"
        case .notify: return "bell.fill"
        case .password: return "lock.fill"
        case .look: return "moon.fill"
        case .blocks: return "nosign"
        case .docs: return "doc.text.fill"
        case .status: return "checkmark.shield.fill"
        }
    }

    var tone: Tone {
        switch self {
        case .profile: return .blue
        case .notify: return .red
        case .password: return .teal
        case .look: return .purple
        case .blocks: return .gray
        case .docs: return .green
        case .status: return .blue
        }
    }

    @MainActor var sub: String {
        switch self {
        case .profile: return "Фото, имя, телефон и вход"
        case .notify: return "Push на этом iPhone и письма"
        case .password: return "Данные для входа и активные сеансы"
        case .look: return LookSettings.title
        case .blocks: return "Кому нельзя вам писать"
        case .docs: return "Лицензии на услуги"
        case .status: return "Кто вы как продавец. Это увидят в профиле и объявлениях"
        }
    }
}

struct SettingsScreen: View {
    let section: SettingsSection

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageCover(title: section.title, sub: section.sub, icon: section == .password ? nil : section.icon, tone: section.tone).padding(.bottom, 18)
                switch section {
                case .profile: ProfileEditForm()
                case .notify: NotifySettings()
                case .password: SignInSettings()
                case .look: LookSettings()
                case .blocks: BlocksSettings()
                case .docs: DocsSettings()
                case .status: StatusSettings()
                }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .scrollDismissesKeyboard(.interactively)
        .sitePage()
    }
}

/// Сохранить поля профиля: PATCH /api/me, в ответ — обновлённый пользователь.
@MainActor
func patchMe(_ body: [String: JSONValue]) async throws {
    let r: MeResponse = try await API.shared.send("PATCH", "/api/me", body: body)
    if let u = r.user { AppState.shared.me = u }
}

// MARK: - Уведомления: push на этом iPhone и что присылать

private struct NotifySettings: View {
    @EnvironmentObject private var app: AppState

    // Как NOTIFY_ROWS сайта: название, пояснение, поле push, поле письма.
    private static let rows: [(String, String, String?, String?)] = [
        ("Сообщения", "Чаты с покупателями и продавцами, ответы поддержки. Письмо — если не прочитали за 5 минут", "pushMessages", "notifyMessages"),
        ("Мои объявления", "Проверка модератором, апелляции, срок публикации", "pushModeration", "notifyModeration"),
        ("Сделки и отзывы", "Подтверждение сделок, отзывы, жалобы", "pushDeals", nil),
        ("Бизнес и оплата", "Оплаты и возвраты, тариф, продвижение, проверка бизнеса", "pushMoney", nil),
        ("Подписки", "Новые объявления продавцов, на которых вы подписаны", "pushSearches", nil),
        ("Снижение цены", "Подешевело то, что у вас в избранном", "pushPrices", nil),
        ("Подсказки", "Черновик ждёт, покупателю не ответили, пора оставить отзыв. Не чаще раза в день", "pushHints", nil),
        ("Подборка за день", "Новое у продавцов и снижение цен — одним письмом", nil, "notifyDigest")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            PushCard()
            SettingsGroup(title: "Что присылать") {
                ForEach(Array(Self.rows.enumerated()), id: \.offset) { i, r in
                    if r.2 != nil || (r.3 != nil && app.config?.mail == true) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(r.0).font(.on(15.5, .semibold)).foregroundStyle(T.text)
                            Text(r.1).font(.on(13)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                            HStack(spacing: 16) {
                                if let k = r.2 { toggle("Push", k) }
                                if let k = r.3, app.config?.mail == true { toggle("Почта", k) }
                                Spacer()
                            }
                        }
                        .padding(14)
                        .overlay(alignment: .bottom) { if i < Self.rows.count - 1 { T.line.opacity(0.6).frame(height: 1) } }
                    }
                }
            }
        }
    }

    private func value(_ key: String) -> Bool {
        guard let me = app.me else { return false }
        switch key {
        case "pushMessages": return me.pushMessages ?? false
        case "pushSearches": return me.pushSearches ?? false
        case "pushPrices": return me.pushPrices ?? false
        case "pushHints": return me.pushHints ?? true
        case "pushModeration": return me.pushModeration ?? false
        case "pushDeals": return me.pushDeals ?? false
        case "pushMoney": return me.pushMoney ?? false
        case "notifyMessages": return me.notifyMessages ?? false
        case "notifyDigest": return me.notifyDigest ?? false
        case "notifyModeration": return me.notifyModeration ?? false
        default: return false
        }
    }

    private func toggle(_ label: String, _ key: String) -> some View {
        Toggle(isOn: Binding(get: { value(key) }, set: { on in
            Task {
                do { try await patchMe([key: .bool(on)]) } catch { app.fail(error) }
            }
        })) { Text(label).font(.on(14, .medium)).foregroundStyle(T.text2) }
        .toggleStyle(SoftToggle())
        .fixedSize()
    }
}

// MARK: - Оформление: как на устройстве, светлое, тёмное

struct LookSettings: View {
    @AppStorage("theme") private var theme = ""

    static var title: String {
        switch UserDefaults.standard.string(forKey: "theme") ?? "" {
        case "light": return "Светлое"
        case "dark": return "Тёмное"
        default: return "Как на устройстве"
        }
    }

    /// Тема на всё приложение — через окна (preferredColorScheme(nil) не возвращает «как на устройстве» без перезапуска).
    static func apply() {
        let style: UIUserInterfaceStyle = switch UserDefaults.standard.string(forKey: "theme") ?? "" {
        case "light": .light
        case "dark": .dark
        default: .unspecified
        }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for w in scene.windows { w.overrideUserInterfaceStyle = style }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Seg(items: [("", "Как на iPhone"), ("light", "Светлое"), ("dark", "Тёмное")], value: $theme)
                .onChange(of: theme) { _, _ in LookSettings.apply() }
            Text("«Как на iPhone» — тема меняется вместе с настройкой устройства.").font(.on(13)).foregroundStyle(T.muted)
        }
    }
}

// MARK: - Чёрный список

private struct BlocksSettings: View {
    @EnvironmentObject private var app: AppState
    @State private var items: [BlockedUser] = []
    @State private var loading = true
    @State private var error: String?

    var body: some View {
        Group {
            if loading && items.isEmpty {
                LoadingView()
            } else if let error, items.isEmpty {
                LoadFailed(error: error, retry: load)
            } else if items.isEmpty {
                EmptyState(icon: "hand.raised", title: "Список пуст", text: "Заблокировать можно в переписке или на странице продавца: он не сможет вам писать, а его объявления пропадут из выдачи.")
            } else {
                SettingsGroup {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, u in
                        HStack(spacing: 12) {
                            Avatar(name: u.name ?? "?", url: u.avatar, size: 40)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(u.name ?? "Удалённый профиль").font(.on(15.5, .medium)).foregroundStyle(T.text)
                                if let at = u.at { Text("с \(Fmt.day(at))").font(.on(12.5)).foregroundStyle(T.muted) }
                            }
                            Spacer()
                            Button("Разблокировать") { Task { await unblock(u) } }
                                .font(.on(14, .semibold)).foregroundStyle(T.accent).buttonStyle(.plain)
                        }
                        .padding(.horizontal, 14).frame(minHeight: 60)
                        .overlay(alignment: .bottom) { if i < items.count - 1 { T.line.opacity(0.6).frame(height: 1).padding(.leading, 66) } }
                    }
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        do { items = (try await API.shared.get("/api/blocks") as BlockList).items; error = nil }
        catch is CancellationError {} catch { self.error = error.userMessage() }
        loading = false
    }

    private func unblock(_ u: BlockedUser) async {
        do {
            _ = try await API.shared.send("DELETE", "/api/blocks/\(u.id)", body: Optional<[String: String]>.none) as JSONValue
            items.removeAll { $0.id == u.id }
            app.show("Разблокирован")
        } catch { app.fail(error) }
    }
}


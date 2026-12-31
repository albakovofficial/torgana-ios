import SwiftUI

// Уведомления (решение 7.12, вариант 2 «Карточки с действием»): каждое — отдельной карточкой; новые обведены синим
// и стоят первыми, ниже — «Прочитанные». Значок — яркая плитка по смыслу (опубликовано — зелёная, подешевело —
// коралловая, медаль — золотая, отказ — красная); у объявления с фото — его фото. «Подешевело в избранном» —
// с кнопками «Написать продавцу» и «Открыть» прямо в карточке. Push на этом iPhone — в Настройках → Уведомления.
struct NoticesView: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @State private var items: [Notice] = []
    @State private var loading = true
    @State private var error: String?
    // 1.3: капсулы «Мои | Торгана» — новости Торганы отдельно от уведомлений (NewsPane.swift)
    @State private var showNews = false
    @State private var news: [NewsItem] = []
    @State private var freshNews = false
    @State private var unreadAtOpen = 0

    private var fresh: [Notice] { items.filter { $0.read != true } }
    private var seen: [Notice] { items.filter { $0.read == true } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageCover(title: "Уведомления", sub: fresh.isEmpty ? "Модерация, цены в избранном, новое в подписках"
                          : "\(fresh.count) \(Fmt.plural(fresh.count, "новое", "новых", "новых"))", icon: "bell.fill", tone: .red)
                NoticeCaps(news: $showNews, unread: unreadAtOpen, freshNews: freshNews).padding(.top, 16)
                if showNews {
                    NewsPane(items: news).padding(.top, 14)
                } else if loading && items.isEmpty {
                    SkeletonRows(count: 5, image: 44).padding(.top, 16)
                } else if let error, items.isEmpty {
                    LoadFailed(error: error, retry: load).padding(.top, 16)
                } else if items.isEmpty {
                    EmptyState(icon: "bell", title: "Уведомлений нет", text: "Здесь появятся решения модерации, снижение цен в избранном и новое у продавцов из подписок.").padding(.top, 16)
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(fresh) { card($0) }
                        if !fresh.isEmpty && !seen.isEmpty {
                            Text("Прочитанные").font(.on(13.5, .bold)).foregroundStyle(T.muted).padding(.top, 8).padding(.leading, 4)
                        }
                        ForEach(seen) { card($0) }
                    }
                    .padding(.top, 16)
                }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .sitePage()
        .refreshable { await load() }
        .onChange(of: showNews) { _, on in if on && freshNews { freshNews = false; Task { _ = try? await API.shared.post("/api/news/seen", [String: Int](), as: JSONValue.self) } } }
        .task {
            await load()
            unreadAtOpen = fresh.count
            let waits = app.notices > 0
            await loadNews()
            if waits && unreadAtOpen == 0 && freshNews { showNews = true }   // цифру на колокольчике дала новость — сразу её и открываем
            // Открыли список — всё прочитано (на экране новые остаются обведёнными до следующего открытия).
            _ = try? await API.shared.post("/api/notices/read", [String: Int](), as: JSONValue.self)
            await app.refreshMe()
        }
    }

    private func card(_ n: Notice) -> some View {
        NoticeCard(n: n, open: { open(n) }, write: listingId(n).map { id in { Task { await app.openChat(listingId: id) } } })
    }

    private func open(_ n: Notice) {
        guard let u = n.url, !u.isEmpty else { return }
        // Новость Торганы среди своих уведомлений (/notices?news=18) — тем же окном, что при входе.
        if let id = Greet.newsId(u) {
            if let x = news.first(where: { $0.id == id }) { app.greet = NewsPopup(id: x.id, title: x.title, body: x.body, image: x.image, button: nil) } else { showNews = true }
            return
        }
        nav.open(path: u)
    }

    /// «Подешевело в избранном» ведёт на объявление (/l/123-…) — тогда в карточке есть «Написать продавцу».
    private func listingId(_ n: Notice) -> Int? {
        guard n.kind == "price" || n.icon == "price", let u = n.url, u.hasPrefix("/l/") else { return nil }
        return Int(u.dropFirst(3).prefix { $0.isNumber })
    }

    private func loadNews() async {
        guard let r = try? await API.shared.get("/api/news") as NewsList else { return }
        news = r.items; freshNews = (r.fresh ?? 0) > 0
    }

    private func load() async {
        do { items = (try await API.shared.get("/api/notices") as NoticeList).items; error = nil }
        catch is CancellationError {} catch { self.error = error.userMessage() }
        loading = false
    }
}

/// Одна карточка уведомления. write — «Написать продавцу» (только у «подешевело»).
private struct NoticeCard: View {
    let n: Notice
    let open: () -> Void
    let write: (() -> Void)?

    private var unread: Bool { n.read != true }
    private var hasLink: Bool { !(n.url ?? "").isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: open) {
                HStack(spacing: 12) {
                    badge
                    VStack(alignment: .leading, spacing: 3) {
                        Text(n.title).font(.on(15.5, unread ? .bold : .semibold)).foregroundStyle(T.text)
                            .fixedSize(horizontal: false, vertical: true)
                        if let b = n.body, !b.isEmpty {
                            Text(b).font(.on(14)).foregroundStyle(T.text2).lineSpacing(1).fixedSize(horizontal: false, vertical: true)
                        }
                        Text(Fmt.dayTime(n.at)).font(.on(12.5)).foregroundStyle(T.muted)
                    }
                    Spacer(minLength: 0)
                    if hasLink && write == nil {
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(T.faint)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .allowsHitTesting(hasLink)   // не disabled: он рисовал карточку без ссылки бледной
            if let write {
                HStack(spacing: 8) {
                    Button("Написать продавцу", action: write).buttonStyle(TButton(kind: .accent, height: 44))
                    Button("Открыть", action: open).buttonStyle(TButton(kind: .soft, height: 44, full: false))
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raised))
        // 21.12: новое — не синей рамкой, а коралловой точкой в углу (мягче, рамка «кричала» на всю карточку)
        .overlay(alignment: .topTrailing) { if unread { Circle().fill(T.hot).frame(width: 9, height: 9).padding(14).accessibilityLabel("Новое") } }
        .accessibilityElement(children: .contain)
        .accessibilityHint(unread ? "Новое" : "")
    }

    // Фото объявления (если есть) или яркая плитка со значком.
    @ViewBuilder private var badge: some View {
        if let url = API.shared.media(n.photo) {
            RemoteImage(url: url).frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.sunken))
                .overlay(alignment: .bottomTrailing) { glyph(size: 11).frame(width: 22, height: 22).background(Circle().fill(tint)).overlay(Circle().strokeBorder(T.card, lineWidth: 2)).offset(x: 4, y: 4) }
                .accessibilityHidden(true)
        } else {
            glyph(size: 17).frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(tint))
                .accessibilityHidden(true)
        }
    }

    private func glyph(size: CGFloat) -> some View {
        Glyph(name: symbol, size: size).foregroundStyle(.white)
    }

    /// Цвет плитки по смыслу: отказ — красный, медаль — золото, цена — коралл, одобрено — зелёный, остальное — синий.
    private var tint: Color {
        if n.tone == "bad" { return Color(hex: 0xE5483D) }
        switch n.icon {
        case "medal": return Color(hex: 0xE0A10E)
        case "price", "tag": return T.brandSmile
        default: return n.tone == "ok" ? Color(hex: 0x1E8A4C) : T.accentFill
        }
    }

    private var symbol: String {
        switch n.icon {
        case "check": return "checkmark"
        case "warn": return "exclamationmark.triangle"
        case "medal": return "rosette"
        case "price", "tag": return "tag"
        case "clock": return "clock"
        case "handshake": return "asset:Handshake"
        case "star": return "star.fill"   // 21.12: отзывы
        case "edit": return "square.and.pencil"   // подсказки: черновик
        case "eye": return "eye"
        case "user", "follow": return "person"
        default: return "bell"
        }
    }
}

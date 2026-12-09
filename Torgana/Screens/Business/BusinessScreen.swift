import SwiftUI

// «Для бизнеса» — родные экраны (решение 26.11: хаб с карточками, сверху чек-лист запуска, пока магазин не настроен).
// Запросы те же, что у сайта: /api/my/business, /api/my/shop, /api/me/business, /api/me/trademark, /api/my/shop/stats.
// Купить тариф или продвижение в приложении нельзя (правила App Store) — только посмотреть, что подключено;
// тарифы — для информации (TariffCards.swift).
enum BizSection: String, Hashable {
    case hub, shop, trust, brand, stats, promo, payments, staff, replies

    var title: String {
        switch self {
        case .hub: return "Для бизнеса"
        case .shop: return "Витрина"
        case .trust: return "Доверие"
        case .brand: return "Галочка бренда"
        case .stats: return "Статистика"
        case .promo: return "Продвижение"
        case .payments: return "Платежи и чеки"
        case .staff: return "Сотрудники"
        case .replies: return "Быстрые ответы"
        }
    }

    /// Значок и тон — одни для строки или плитки в хабе и для шапки раздела (PageCover).
    var icon: String {
        switch self {
        case .hub: return "briefcase.fill"
        case .shop: return "storefront.fill"
        case .trust: return "checkmark.shield.fill"
        case .brand: return "checkmark.seal.fill"
        case .stats: return "chart.bar.fill"
        case .promo: return "megaphone.fill"
        case .payments: return "doc.text.fill"
        case .staff: return "person.2.fill"
        case .replies: return "bolt.fill"
        }
    }

    var tone: Tone {
        switch self {
        case .hub, .promo: return .yellow
        case .shop: return .blue
        case .trust: return .green
        case .brand: return .teal
        case .stats: return .purple
        case .payments: return .gray
        case .staff: return .green
        case .replies: return .teal
        }
    }
}

/// Данные раздела: один запрос на все экраны, после сохранения — обновить.
@MainActor
final class BizStore: ObservableObject {
    static let shared = BizStore()
    @Published var hub: BizHub?
    @Published var error: String?

    func load() async {
        do { hub = try await API.shared.get("/api/my/business"); error = nil }
        catch is CancellationError {}
        catch { if hub == nil { self.error = error.userMessage() } }
    }

    var open: Bool { hub?.plan != nil || hub?.shop.official == true }

    /// Другой аккаунт — данные прошлого не показывать.
    func reset() { hub = nil; error = nil }
}

struct BusinessScreen: View {
    let section: BizSection
    @ObservedObject private var store = BizStore.shared
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageCover(title: section.title, icon: section.icon, tone: section.tone).padding(.bottom, 16)
                if let h = store.hub {
                    switch section {
                    case .hub: BizHubView(h: h)
                    case .shop: ShopEditView(h: h)
                    case .trust: TrustView(h: h)
                    case .brand: BrandView(h: h)
                    case .stats: StatsView()
                    case .promo: PromoList(items: h.promotions ?? [])
                    case .payments: PaymentList(items: h.payments ?? [])
                    case .staff: StaffView()
                    case .replies: RepliesView(pro: h.shop.official == true || h.plan?.id == "pro")
                    }
                } else if let error = store.error {
                    LoadFailed(error: error, retry: store.load)
                } else { LoadingView() }
            }
            .padding(.horizontal, 20)
            TabBarSpace().id("biz-bottom")
        }
        .scrollDismissesKeyboard(.interactively)
        #if DEBUG
        .task {   // снимок «/profile/business#bottom» — низ раздела (тарифы)
            guard UserDefaults.standard.bool(forKey: "bottom") else { return }
            try? await Task.sleep(for: .seconds(3))
            proxy.scrollTo("biz-bottom", anchor: .bottom)
        }
        #endif
        }
        .refreshable { await store.load() }
        .task { await store.load() }
        // Вернулись в приложение — тариф могли подключить или продлить на сайте: статус сразу, без «потянуть вниз».
        .onChange(of: phase) { _, p in if p == .active { Task { await store.load() } } }
        .sitePage()
    }
}

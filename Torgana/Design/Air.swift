import SwiftUI

// Дизайн «Воздух» (утверждён владельцем на холсте 16.12; сайт 1.100.0 — air.js, .air-* в app.css): общие части
// своего профиля и страницы продавца. Шапка с обложкой (у магазина — своя картинка, иначе мягкий градиент), фото и имя,
// под именем — плашка тарифа (только владельцу) или коралловая «+ Подписаться» (покупателю). Карточка «О магазине»
// с продажами, числами и оценкой, плитки разделов профиля, инструменты тарифа (свёрнуты в строку со стрелкой).
// В приложении ничего не продаём (правило App Store 3.1.1): ни «Продлить», ни «Подключить», ни «Продвинуть».

extension T {
    /// Мягкий градиент шапки без обложки — как .air-hero сайта.
    // 21.12 «чётко»: шапка профиля — ровный тёплый материал, без сиреневого и рыжего отсвета
    static let airHero = LinearGradient(colors: [Color.dyn(0xEDEFF3, 0x26282D), Color.dyn(0xF5F6F8, 0x1E1F23)],
                                        startPoint: .top, endPoint: .bottom)
    /// Коралловая «Подписаться» — второй цвет логотипа.
    static let coral = LinearGradient(colors: [Color(hex: 0xEC6A55), Color(hex: 0xE5533D)], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let gold = LinearGradient(colors: [Color(hex: 0xFFF6E2), Color(hex: 0xFFEBD0)], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let goldInk = Color(hex: 0x8A5300)
}

// MARK: - Шапка

struct AirHero<Chips: View, Corner: View, Actions: View>: View {
    let name: String
    let avatar: String?
    var cover: String? = nil
    var shop = false
    var verified = false
    /// Своя страница: камера на фото — в настройки профиля.
    var onAvatar: (() -> Void)? = nil
    /// Обложка заходит под строку состояния (как на холсте): экран ставит прокрутке .ignoresSafeArea(edges: .top),
    /// а шапка сама опускает углы и имя на высоту строки состояния.
    var bleed = false
    /// Справа от имени (страница продавца — синий круг «Написать», вариант A 16.12).
    var side: AnyView? = nil
    /// Из коллекции: аватарка, рамка, живая обложка (у магазина — своя) и имя.
    var style: PersonStyle? = nil
    @ViewBuilder let chips: () -> Chips
    @ViewBuilder let corner: () -> Corner
    @ViewBuilder let actions: () -> Actions

    /// Видна обложка, выбранная последней (28.12): живая, если она надета, иначе своя картинка магазина. Поставил новую
    /// картинку — сервер снимает живую.
    private var live: String? { style?.coverId }
    private var own: String? { live == nil ? cover : nil }
    private var dark: Bool { own != nil || live != nil }
    private var framed: Bool { style?.frameId != nil }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: (framed ? 104 : 150) + (bleed ? AirFmt.topInset : 0))
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 0) {
                    photo.padding(.leading, framed ? 26 : 0).padding(.vertical, framed ? 18 : 0)
                        .padding(.trailing, framed ? 32 : style?.avatarId != nil ? 16 : 12)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            if let n = style?.nameId { ShinyName(text: name, id: n, size: 26, onDark: dark).minimumScaleFactor(0.7) }
                            else { Text(name).font(.on(26, .heavy)).foregroundStyle(dark ? .white : T.text).lineLimit(2).minimumScaleFactor(0.8).shadow(color: .black.opacity(live == nil ? 0 : 0.45), radius: 2, y: 1) }
                            if verified { Verified(size: 20) }
                        }
                        chips()
                    }
                    Spacer(minLength: side == nil ? 0 : 10)
                    if let side { side }
                }
                actions()
            }
            .padding(.horizontal, 16).padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity)
        .background { GeometryReader { g in
            // Потянули профиль вниз — обложка растягивается вслед за пальцем, а не отрывается от верха (28.12).
            let pull: CGFloat = bleed ? max(0, g.frame(in: .scrollView(axis: .vertical)).minY) : 0
            let spin: Double = min(1, max(0, Double(pull) / 50 - 0.5))
            ZStack {
                if let url = API.shared.media(own) {
                    Color(hex: 0x3A4060)
                    RemoteImage(url: url)
                    LinearGradient(colors: [Color(hex: 0x1C1B19).opacity(0), Color(hex: 0x1C1B19).opacity(0.62)], startPoint: .center, endPoint: .bottom)
                } else if let live {
                    StyleCover(id: live)
                    LinearGradient(colors: [Color(hex: 0x16161E).opacity(0), Color(hex: 0x16161E).opacity(0.66)], startPoint: UnitPoint(x: 0.5, y: 0.3), endPoint: UnitPoint(x: 0.5, y: 0.9))
                } else {
                    T.airHero
                }
            }
            .frame(width: g.size.width, height: g.size.height + pull)
            .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 28, bottomTrailingRadius: 28, style: .continuous))
            .overlay(alignment: .top) {   // системный кружок обновления остаётся под обложкой — показываем свой
                ProgressView().tint(dark ? .white : T.muted).padding(.top, 14 + AirFmt.topInset).opacity(spin)
            }
            .offset(y: -pull)
        } }
        .overlay(alignment: .top) { corner().padding(.horizontal, 16).padding(.top, 12 + (bleed ? AirFmt.topInset : 0)) }
    }

    private var photo: some View {
        let big = framed || style?.avatarId != nil
        let pic = Avatar(name: name, url: avatar, size: big ? 84 : 64, style: style)
            .overlay(Circle().strokeBorder(.white, lineWidth: framed ? 0 : 3))
            .shadow(color: Color(hex: 0x8A8378).opacity(0.18), radius: 10, y: 6)
        return Group {
            if let onAvatar {
                Button(action: onAvatar) {
                    pic.overlay(alignment: .bottomTrailing) {
                        Image(systemName: "camera.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(T.accent)
                            .frame(width: 26, height: 26).background(Circle().fill(T.raised))
                            .overlay(Circle().strokeBorder(T.bg, lineWidth: 2)).offset(x: 4, y: 4)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(avatar == nil ? "Добавить фото профиля" : "Сменить фото профиля")
            } else {
                pic
            }
        }
    }
}

/// Белый круг на обложке: «⋯», «Поделиться», «Изменить», колокольчик.
struct AirCircle: View {
    let icon: String
    var size: CGFloat = 40
    var body: some View {
        Image(systemName: icon).font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(Color(hex: 0x1C1B19))
            .frame(width: size, height: size)
            .background(Circle().fill(.white))
            .shadow(color: Color(hex: 0x1C1B19).opacity(0.16), radius: 7, y: 4)
    }
}

/// Плашка тарифа у имени — только владельцу.
struct AirPlanPill: View {
    let pro: Bool
    var official = false
    var dark = false
    var body: some View {
        HStack(spacing: 6) {
            ToneTile(icon: official ? "checkmark.shield.fill" : pro ? "crown.fill" : "storefront.fill", tone: official ? .blue : pro ? .purple : .yellow, size: 20)
            Text(official ? "Официальный аккаунт" : pro ? "Магазин Про" : "Магазин").font(.on(13, .bold))
        }
        .foregroundStyle(dark ? .white : Color(hex: 0x1C1B19))
        .padding(.leading, 4).padding(.trailing, 11).frame(height: 28)
        .background(Capsule().fill(.white.opacity(dark ? 0.2 : 0.75)))
    }
}

/// Коралловая «+ Подписаться» под именем; подписан — «✓ Вы подписаны».
struct AirFollow: View {
    let on: Bool
    var dark = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(on ? "Вы подписаны" : "Подписаться", systemImage: on ? "checkmark" : "plus")
                .labelStyle(TightLabel())
                .font(.on(13, .bold))
                .foregroundStyle(on ? (dark ? .white : Color(hex: 0xE0483C)) : .white)
                .padding(.leading, 10).padding(.trailing, 13).frame(height: 30)
                .background(Capsule().fill(on ? AnyShapeStyle(Color.white.opacity(dark ? 0.22 : 1)) : AnyShapeStyle(T.coral)))
                .shadow(color: Color(hex: 0xFF5A4E).opacity(on ? 0 : 0.3), radius: 6, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Карточка «О магазине», числа, оценка по отзывам (21.12)

struct AirInfoCard<Tail: View>: View {
    var shop: PublicShop? = nil
    let nums: [(Int, String)]
    /// Продано на Торгане — первой строкой карточки (сайт 1.159.0); нажали на свою — раздел «Проданные».
    var sales: Sales? = nil
    var onSales: (() -> Void)? = nil
    var rep: SellerFacts? = nil
    var onReviews: (() -> Void)? = nil
    @ViewBuilder let tail: () -> Tail

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let sales, sales.total > 0 {
                if let onSales { Button(action: onSales) { SalesPlate(sales: sales) }.buttonStyle(PressStyle()) } else { SalesPlate(sales: sales) }
            }
            if let shop, hasAbout(shop) { about(shop) }
            HStack(spacing: 0) {
                ForEach(Array(nums.enumerated()), id: \.offset) { _, n in
                    VStack(spacing: 4) {
                        Text(Fmt.number(n.0)).font(.on(28, .bold)).foregroundStyle(T.text)
                        Text(n.1).font(.on(12.5)).foregroundStyle(T.muted).lineLimit(1).minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.vertical, 6)
            if let rep {
                Button { onReviews?() } label: {
                    HStack(spacing: 10) {
                        RatingLine(rating: rep.rating, size: 15.5, empty: true)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).foregroundStyle(T.faint)
                    }
                    .padding(.horizontal, 14).frame(minHeight: 48)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.sunken))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Отзывы")
            }
            tail()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.raised))
        .shadow(color: Color(hex: 0x8A8378).opacity(0.06), radius: 14, y: 8)
    }

    private func hasAbout(_ s: PublicShop) -> Bool {
        [s.about, s.address, s.hours, s.delivery, s.site].contains { !($0 ?? "").isEmpty }
    }

    private func about(_ s: PublicShop) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s.official == true ? "О ТОРГАНЕ" : "О МАГАЗИНЕ").font(.on(12, .bold)).tracking(0.6).foregroundStyle(T.muted)
            if let a = s.about, !a.isEmpty { AirAboutText(text: a) }   // 16.12: длинное — свёрнуто до 4 строк
            if let a = s.address, !a.isEmpty {
                if let url = URL(string: "https://yandex.ru/maps/?text=" + (a.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")) {
                    Link(destination: url) { meta("mappin", a, link: false) }
                }
            }
            if let h = s.hours, !h.isEmpty { meta("clock", h) }
            if let d = s.delivery, !d.isEmpty { meta("shippingbox", d) }
            if let site = s.site, let u = URL(string: site), let host = u.host {
                Link(destination: u) { meta("link", host.replacingOccurrences(of: "www.", with: ""), link: true) }
            }
        }
        .padding(.horizontal, 4).padding(.bottom, 12)
        .overlay(alignment: .bottom) { T.line.frame(height: 1) }
    }

    private func meta(_ icon: String, _ text: String, link: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(T.muted)
            Text(text).font(.on(13, link ? .semibold : .regular)).foregroundStyle(link ? T.accent : T.text2).multilineTextAlignment(.leading)
        }
    }
}

// MARK: - Плитки разделов профиля

struct AirNavTiles: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    var active = ""
    /// Как выполнить переход: в меню ≡ (шторка) — сначала закрыть её, потом открыть (SiteMenu.then).
    var run: @MainActor (@escaping @MainActor () -> Void) -> Void = { $0() }

    private struct Item: Identifiable { let id: String; let icon: String; let tone: Tone; let title: String; let open: @MainActor () -> Void }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            cap("ПРОДАЖИ")
            grid([Item(id: "listings", icon: "tag.fill", tone: .blue, title: "Мои объявления") { nav.open(path: "/profile"); nav.profileTab = "ads" },
                  Item(id: "deals", icon: "list.bullet", tone: .green, title: "Мои сделки") { nav.open(path: "/profile/deals") },
                  Item(id: "reviews", icon: "star", tone: .teal, title: "Отзывы") { nav.open(path: "/profile/reviews") },
                  Item(id: "biz", icon: BizSection.hub.icon, tone: .yellow, title: "Для бизнеса") { nav.open(path: "/profile/business") }])
            // «Мой стиль» (28.12, владелец) — на месте «Чёрного списка»: тот остаётся в «Настройках».
            cap("АККАУНТ")
            grid([Item(id: "following", icon: "person.2.fill", tone: .purple, title: "Подписки") { nav.open(path: "/profile/following") },
                  Item(id: "style", icon: "wand.and.stars", tone: .red, title: "Мой стиль") { nav.open(path: "/style/my") },
                  Item(id: "settings", icon: "gearshape.fill", tone: .gray, title: "Настройки") { nav.open(path: "/profile/settings") },
                  Item(id: "support", icon: "headphones", tone: .blue, title: "Поддержка") { nav.open(path: "/messages/support") }])
            VStack(spacing: 0) {
                link("Помощь и безопасность") { run { nav.open(path: "/page/help") } }
                T.line.frame(height: 1)
                link("Правила и документы") { run { nav.open(path: "/page/rules") } }
            }
            .padding(.top, 4)
            .overlay(alignment: .top) { T.line.frame(height: 1) }
            HStack(spacing: 8) {
                pill("Сменить аккаунт", "arrow.left.arrow.right", T.text) { run { app.accountsOpen = true } }
                pill("Выйти", "rectangle.portrait.and.arrow.right", T.danger) { run { app.askLogout = true } }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.raised))
        .shadow(color: Color(hex: 0x8A8378).opacity(0.06), radius: 14, y: 8)
    }

    private func cap(_ t: String) -> some View {
        Text(t).font(.on(12, .bold)).tracking(0.6).foregroundStyle(T.muted).padding(.horizontal, 4).padding(.top, 2)
    }

    private func grid(_ items: [Item]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(items) { t in
                let on = t.id == active
                Button { Haptic.select(); run(t.open) } label: {
                    HStack(spacing: 10) {
                        ToneTile(icon: t.icon, tone: t.tone, size: 36)
                        Text(t.title).font(.on(14, .bold)).foregroundStyle(on ? T.accent : T.text).lineLimit(2).minimumScaleFactor(0.85)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        if t.id == "following", app.freshFollow > 0 {
                            Text("\(app.freshFollow)").font(.on(11.5, .heavy)).foregroundStyle(.white)
                                .padding(.horizontal, 6).frame(minWidth: 20, minHeight: 20).background(Capsule().fill(T.hot))
                        }
                    }
                    .padding(10).frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(on ? T.accentSoft : T.card))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(on ? T.accentFill : T.line, lineWidth: on ? 2 : 1.5))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private func link(_ t: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(t).font(.on(14, .semibold)).foregroundStyle(T.text)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.faint)
            }
            .padding(.horizontal, 4).frame(height: 46).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func pill(_ title: String, _ icon: String, _ color: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(.on(14, .bold)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity).frame(height: 42)
                .background(Capsule().fill(T.sunken))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Инструменты тарифа (свёрнуты в строку со стрелкой; «Про» включает всё из «Магазина»)

struct AirTools: View {
    let pro: Bool
    var run: @MainActor (@escaping @MainActor () -> Void) -> Void = { $0() }
    @EnvironmentObject private var nav: Nav
    @AppStorage("toolsOpen") private var open = false

    private struct Tool: Identifiable { let id: String; let icon: String; let tone: Tone; let title: String; let sub: String; let path: String }
    private var proTools: [Tool] {
        [Tool(id: "staff", icon: "person.2.fill", tone: .purple, title: "Сотрудники", sub: "до 3 в чатах", path: "/profile/business/staff"),
         Tool(id: "auto", icon: "moon.fill", tone: .teal, title: "Автоответ", sub: "когда магазин закрыт", path: "/profile/business/replies"),
         Tool(id: "path", icon: "chart.line.uptrend.xyaxis", tone: .blue, title: "Путь покупателя", sub: "просмотры → сделки", path: "/profile/business/stats"),
         Tool(id: "pins", icon: "pin.fill", tone: .green, title: "Закреплённые", sub: "до 3 на витрине", path: "/profile/business/shop")]
    }
    private var shopTools: [Tool] {
        [Tool(id: "stats", icon: "chart.line.uptrend.xyaxis", tone: .green, title: "Статистика", sub: "и выгрузка в Excel", path: "/profile/business/stats"),
         Tool(id: "replies", icon: "text.bubble.fill", tone: .purple, title: "Шаблоны ответов", sub: "до 30 в чатах", path: "/profile/business/replies"),
         Tool(id: "sale", icon: "percent", tone: .red, title: "Скидки на товары", sub: "на любой товар и срок", path: "/profile/business")]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { withAnimation(.easeOut(duration: 0.2)) { open.toggle() }; Haptic.select() } label: {
                HStack(spacing: 12) {
                    ToneTile(icon: pro ? "crown.fill" : "storefront.fill", tone: pro ? .purple : .yellow, size: 38)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(pro ? "Инструменты «Про»" : "Инструменты «Магазина»").font(.on(15, .bold)).foregroundStyle(T.text)
                        Text(open ? (pro ? "Поддержка отвечает первыми" : "Поддержка на связи")
                             : pro ? "8 инструментов: бюджет, сотрудники, статистика…" : "Статистика, шаблоны ответов, скидки")
                            .font(.on(12.5)).foregroundStyle(T.muted).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down").font(.system(size: 15, weight: .bold)).foregroundStyle(T.text)
                        .rotationEffect(.degrees(open ? 180 : 0))
                        .frame(width: 34, height: 34).background(Circle().fill(T.sunken))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(open ? "Свернуть" : "Показать инструменты")
            if open {
                VStack(alignment: .leading, spacing: 10) {
                    if pro {
                        Button { run { nav.open(path: "/profile/business") } } label: {
                            HStack(spacing: 12) {
                                ToneTile(icon: "wallet.pass.fill", tone: .yellow, size: 34)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Бюджет").font(.on(14, .bold)).foregroundStyle(Color(hex: 0x1C1B19))
                                    Text("на продвижение · каждый месяц").font(.on(12.5)).foregroundStyle(T.goldInk)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(T.goldInk)
                            }
                            .padding(.horizontal, 14).padding(.vertical, 12)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: 0xFFF6E2)))
                        }
                        .buttonStyle(.plain)
                        rows(proTools)
                        Label("Тоже ваши — из «Магазина»", systemImage: "storefront.fill").labelStyle(TightLabel())
                            .font(.on(12, .bold)).foregroundStyle(T.goldInk).padding(.top, 4)
                    }
                    rows(shopTools)
                }
                .transition(.opacity)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.raised))
        .shadow(color: Color(hex: 0x8A8378).opacity(0.06), radius: 14, y: 8)
    }

    private func rows(_ list: [Tool]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, t in
                Button { run { nav.open(path: t.path) } } label: {
                    HStack(spacing: 12) {
                        ToneTile(icon: t.icon, tone: t.tone, size: 34)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(t.title).font(.on(14, .bold)).foregroundStyle(T.text)
                            Text(t.sub).font(.on(12.5)).foregroundStyle(T.muted)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.faint)
                    }
                    .padding(.vertical, 10).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .overlay(alignment: .top) { if i > 0 { T.line.frame(height: 1) } }
            }
        }
    }
}

// MARK: - «На Торгане с ноября 2026»

enum AirFmt {
    /// Высота строки состояния + 6 pt (как полоса SitePage) — на столько шапка с bleed опускает своё содержимое.
    @MainActor static var topInset: CGFloat {
        let w = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        return (w?.safeAreaInsets.top ?? 0) + 6
    }

    static func since(_ ms: Double?) -> String? {
        guard let ms else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.timeZone = TimeZone(identifier: "Europe/Moscow")
        f.dateFormat = "d MMMM yyyy"   // «16 ноября 2026» — месяц в родительном падеже: «с ноября 2026"
        let parts = f.string(from: Date(timeIntervalSince1970: ms / 1000)).split(separator: " ")
        guard parts.count == 3 else { return nil }
        return "На Торгане с \(parts[1]) \(parts[2])"
    }
}

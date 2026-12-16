import SwiftUI

// Дизайн «Воздух» (утверждён владельцем на холсте 16.12; сайт 1.100.0 — air.js, .air-* в app.css): общие части
// своего профиля и страницы продавца. Шапка с обложкой (у магазина — своя картинка, иначе мягкий градиент), фото и имя,
// под именем — плашка тарифа (только владельцу) или коралловая «+ Подписаться» (покупателю). Карточка «О магазине»
// с тремя числами и уровнем, плитки разделов профиля, инструменты тарифа (свёрнуты в строку со стрелкой).
// В приложении ничего не продаём (правило App Store 3.1.1): ни «Продлить», ни «Подключить», ни «Продвинуть».

extension T {
    /// Мягкий градиент шапки без обложки — как .air-hero сайта.
    static let airHero = LinearGradient(colors: [Color.dyn(0xE3ECFF, 0x17264A), Color.dyn(0xF3EEFF, 0x251E3A), Color.dyn(0xFFEAE7, 0x351E26)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing)
    /// Коралловая «Подписаться» — второй цвет логотипа.
    static let coral = LinearGradient(colors: [Color(hex: 0xFF7A6E), Color(hex: 0xFF5A4E)], startPoint: .topLeading, endPoint: .bottomTrailing)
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
    /// Корень вкладки «Профиль»: обложка заходит под строку состояния (как на холсте и на сайте), а не обрывается под ней.
    var bleed = false
    @ViewBuilder let chips: () -> Chips
    @ViewBuilder let corner: () -> Corner
    @ViewBuilder let actions: () -> Actions

    private var dark: Bool { cover != nil }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 150)
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 12) {
                    photo
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Text(name).font(.on(26, .heavy)).foregroundStyle(dark ? .white : T.text).lineLimit(2).minimumScaleFactor(0.8)
                            if verified { Verified(size: 20) }
                        }
                        chips()
                    }
                    Spacer(minLength: 0)
                }
                actions()
            }
            .padding(.horizontal, 16).padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity)
        .background {
            ZStack {
                if let url = API.shared.media(cover) {
                    Color(hex: 0x3A4060)
                    RemoteImage(url: url)
                    LinearGradient(colors: [Color(hex: 0x161A2B).opacity(0), Color(hex: 0x161A2B).opacity(0.62)], startPoint: .center, endPoint: .bottom)
                } else {
                    T.airHero
                }
            }
            .padding(.top, bleed ? -AirFmt.topInset : 0)
            .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 28, bottomTrailingRadius: 28, style: .continuous))
        }
        .overlay(alignment: .top) { corner().padding(.horizontal, 16).padding(.top, 12) }
    }

    private var photo: some View {
        let pic = Avatar(name: name, url: avatar, size: 64)
            .overlay(Circle().strokeBorder(.white, lineWidth: 3))
            .shadow(color: Color(hex: 0x1F5AF0).opacity(0.18), radius: 10, y: 6)
        return Group {
            if let onAvatar {
                Button(action: onAvatar) {
                    pic.overlay(alignment: .bottomTrailing) {
                        Image(systemName: "camera.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(T.accent)
                            .frame(width: 26, height: 26).background(Circle().fill(T.card))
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
        Image(systemName: icon).font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(Color(hex: 0x161A2B))
            .frame(width: size, height: size)
            .background(Circle().fill(.white))
            .shadow(color: Color(hex: 0x161A2B).opacity(0.16), radius: 7, y: 4)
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
        .foregroundStyle(dark ? .white : Color(hex: 0x161A2B))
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

/// «Написать продавцу» — белая, слева синий кружок со значком.
struct AirWrite: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "message.fill").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 36, height: 36).background(Circle().fill(T.grad))
                Text(title).font(.on(16, .bold)).foregroundStyle(Color(hex: 0x161A2B)).lineLimit(1)
            }
            .padding(.leading, 6).padding(.trailing, 20)
            .frame(maxWidth: .infinity).frame(height: 48)
            .background(Capsule().fill(.white))
            .shadow(color: Color(hex: 0x161A2B).opacity(0.14), radius: 7, y: 4)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Карточка «О магазине», числа, уровень

struct AirInfoCard<Tail: View>: View {
    var shop: PublicShop? = nil
    let nums: [(Int, String)]
    var rep: Rep? = nil
    var onLevel: (() -> Void)? = nil
    @ViewBuilder let tail: () -> Tail

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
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
            if let rep, let name = rep.levelName {
                Button { onLevel?() } label: {
                    HStack(spacing: 12) {
                        LevelCoin(level: rep.level ?? 0, size: 40)
                        Text(shop != nil && shop?.official != true && (rep.level ?? 0) == 0 ? "Новый магазин" : name)
                            .font(.on(16, .bold)).foregroundStyle(Color(hex: 0x161A2B))
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).foregroundStyle(T.goldInk)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.gold))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Из чего уровень")
            }
            tail()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.card))
        .shadow(color: Color(hex: 0x1F5AF0).opacity(0.06), radius: 14, y: 8)
    }

    private func hasAbout(_ s: PublicShop) -> Bool {
        [s.about, s.address, s.hours, s.delivery, s.site].contains { !($0 ?? "").isEmpty }
    }

    private func about(_ s: PublicShop) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s.official == true ? "О ТОРГАНЕ" : "О МАГАЗИНЕ").font(.on(12, .bold)).tracking(0.6).foregroundStyle(T.muted)
            if let a = s.about, !a.isEmpty { Text(a).font(.on(14.5)).foregroundStyle(T.text).lineSpacing(2).fixedSize(horizontal: false, vertical: true) }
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
    var active = "listings"

    private struct Item: Identifiable { let id: String; let icon: String; let tone: Tone; let title: String; let open: () -> Void }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            cap("ПРОДАЖИ")
            grid([Item(id: "listings", icon: "tag.fill", tone: .blue, title: "Мои объявления") { nav.profileTab = "ads" },
                  Item(id: "deals", icon: "list.bullet", tone: .green, title: "Мои сделки") { nav.push(.myDeals) },
                  Item(id: "rep", icon: "rosette", tone: .teal, title: "Репутация") { nav.profileTab = "rep" },
                  Item(id: "biz", icon: BizSection.hub.icon, tone: .yellow, title: "Для бизнеса") { nav.push(.business(.hub)) }])
            cap("АККАУНТ")
            grid([Item(id: "following", icon: "person.2.fill", tone: .purple, title: "Подписки") { nav.push(.following) },
                  Item(id: "block", icon: "nosign", tone: .red, title: "Чёрный список") { nav.push(.settings(.blocks)) },
                  Item(id: "settings", icon: "gearshape.fill", tone: .gray, title: "Настройки") { nav.push(.settings(.profile)) },
                  Item(id: "support", icon: "headphones", tone: .blue, title: "Поддержка") { nav.push(.support) }])
            VStack(spacing: 0) {
                link("Помощь и безопасность") { nav.open(path: "/page/help") }
                T.line.frame(height: 1)
                link("Правила и документы") { nav.open(path: "/page/rules") }
            }
            .padding(.top, 4)
            .overlay(alignment: .top) { T.line.frame(height: 1) }
            HStack(spacing: 8) {
                pill("Сменить аккаунт", "arrow.left.arrow.right", T.text) { app.accountsOpen = true }
                pill("Выйти", "rectangle.portrait.and.arrow.right", T.danger) { app.askLogout = true }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.card))
        .shadow(color: Color(hex: 0x1F5AF0).opacity(0.06), radius: 14, y: 8)
    }

    private func cap(_ t: String) -> some View {
        Text(t).font(.on(12, .bold)).tracking(0.6).foregroundStyle(T.muted).padding(.horizontal, 4).padding(.top, 2)
    }

    private func grid(_ items: [Item]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(items) { t in
                let on = t.id == active
                Button { Haptic.select(); t.open() } label: {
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
                .background(Capsule().fill(T.surface))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Инструменты тарифа (свёрнуты в строку со стрелкой; «Про» включает всё из «Магазина»)

struct AirTools: View {
    let pro: Bool
    @EnvironmentObject private var nav: Nav
    @AppStorage("toolsOpen") private var open = false

    private struct Tool: Identifiable { let id: String; let icon: String; let tone: Tone; let title: String; let sub: String; let go: Route }
    private var proTools: [Tool] {
        [Tool(id: "staff", icon: "person.2.fill", tone: .purple, title: "Сотрудники", sub: "до 3 в чатах", go: .business(.staff)),
         Tool(id: "auto", icon: "moon.fill", tone: .teal, title: "Автоответ", sub: "когда магазин закрыт", go: .business(.replies)),
         Tool(id: "path", icon: "chart.line.uptrend.xyaxis", tone: .blue, title: "Путь покупателя", sub: "просмотры → сделки", go: .business(.stats)),
         Tool(id: "pins", icon: "pin.fill", tone: .green, title: "Закреплённые", sub: "до 3 на витрине", go: .business(.shop))]
    }
    private var shopTools: [Tool] {
        [Tool(id: "stats", icon: "chart.line.uptrend.xyaxis", tone: .green, title: "Статистика", sub: "и выгрузка в Excel", go: .business(.stats)),
         Tool(id: "replies", icon: "text.bubble.fill", tone: .purple, title: "Шаблоны ответов", sub: "до 30 в чатах", go: .business(.replies)),
         Tool(id: "sale", icon: "percent", tone: .red, title: "Скидки на товары", sub: "на любой товар и срок", go: .business(.hub))]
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
                        .frame(width: 34, height: 34).background(Circle().fill(T.surface))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(open ? "Свернуть" : "Показать инструменты")
            if open {
                VStack(alignment: .leading, spacing: 10) {
                    if pro {
                        Button { nav.push(.business(.hub)) } label: {
                            HStack(spacing: 12) {
                                ToneTile(icon: "wallet.pass.fill", tone: .yellow, size: 34)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Бюджет").font(.on(14, .bold)).foregroundStyle(Color(hex: 0x161A2B))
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
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.card))
        .shadow(color: Color(hex: 0x1F5AF0).opacity(0.06), radius: 14, y: 8)
    }

    private func rows(_ list: [Tool]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, t in
                Button { nav.push(t.go) } label: {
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
    /// На сколько поднять обложку шапки: строка состояния + полоса SitePage (6 pt) над прокруткой.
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

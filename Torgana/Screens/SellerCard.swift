import SwiftUI

// MARK: - Шапка продавца: страница продавца и свой профиль (витрина)

/// Решение 7.12 — «Лист поверх обложки», во всю ширину экрана (вызывающие снимают с неё отступ страницы):
/// у магазина обложка 180 (своя или фирменный градиент), на неё наезжает лист цвета страницы со скруглёнными углами,
/// на границе — аватарка 100 по центру. Ниже по центру имя с галочкой, скорость ответа, уровень или «Официальный аккаунт»,
/// описание магазина («ещё» — раскрыть), три числа колонками с разделителями и кнопки (actions).
/// Без тарифа обложки нет (решение 27.11): аватарка сверху, а в своём профиле — строка «Обложка и витрина — с тарифом».
/// Своя (own): камера на аватарке ведёт в настройки профиля, имя — в шторку «Аккаунты»; у чужого — «Поделиться» в углу.
struct SellerCard<Actions: View>: View {
    @EnvironmentObject private var app: AppState
    let user: PublicUser
    var count = 0
    var own = false
    @ViewBuilder let actions: () -> Actions
    @EnvironmentObject private var nav: Nav
    @State private var aboutOpen = false

    private static var coverHeight: CGFloat { 180 }
    private static var overlap: CGFloat { 32 }

    var body: some View {
        let shop = user.shop
        VStack(spacing: 0) {
            if shop != nil { cover(shop) }
            sheet(shop)
                .frame(maxWidth: .infinity)
                .background(UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous).fill(T.bg))
                .padding(.top, shop != nil ? -Self.overlap : 0)
                .overlay(alignment: .topTrailing) { if shop == nil { corner(dark: false).padding(.top, 12).padding(.trailing, 20) } }
        }
    }

    // Обложка: своя картинка или фирменный градиент; у чужого профиля — «Поделиться» в углу.
    // Размер задаёт пустая рамка во всю ширину, картинка — только наложением: широкая обложка, заполняя высоту 180,
    // иначе стала бы шире экрана и растянула всю страницу (ошибка 7.12 на обложке «Сторгуемся!»).
    private func cover(_ shop: PublicShop?) -> some View {
        Color.clear
            .frame(maxWidth: .infinity).frame(height: Self.coverHeight)
            .overlay {
                if let url = API.shared.media(shop?.cover) {
                    RemoteImage(url: url)
                } else {
                    AuthGradient().overlay(alignment: .topTrailing) {
                        Circle().fill(.white.opacity(0.1)).frame(width: 220, height: 220).offset(x: 60, y: -90)
                    }
                }
            }
            .clipped()
            .overlay(alignment: .topTrailing) { corner(dark: true).padding(.top, 14).padding(.trailing, 20) }
    }

    private func sheet(_ shop: PublicShop?) -> some View {
        let u = user
        let sub = u.rep?.replyText.map { "Отвечает \($0)" } ?? ""
        return VStack(spacing: 0) {
            avatar.padding(.top, shop != nil ? -50 : 16)
            // Своё имя — кнопка (шторка «Аккаунты»); у чужого профиля — просто имя.
            OwnTap(own: own, action: { app.accountsOpen = true }) {
                HStack(spacing: 6) {
                    Text(shop?.name ?? u.name).font(.on(25, .heavy)).foregroundStyle(T.text).multilineTextAlignment(.center)
                    if u.badges?.official == true || u.badges?.shop == true { Verified(size: 22) }
                    if own { Image(systemName: "chevron.down").font(.system(size: 14, weight: .bold)).foregroundStyle(T.muted) }
                }
            }
            .accessibilityHint(own ? "Переключить аккаунт" : "")
            .padding(.top, 12)
            if !sub.isEmpty { Text(sub).font(.on(13.5)).foregroundStyle(T.muted).padding(.top, 3) }
            Group {
                if shop?.official == true {
                    Text("Официальный аккаунт").font(.on(13, .bold)).foregroundStyle(T.accent)
                        .padding(.horizontal, 12).frame(height: 28).background(Capsule().fill(T.accentSoft))
                } else { RepLine(rep: u.rep, medal: u.badges?.first) }
            }
            .padding(.top, 8)
            about(shop)
            if own && shop == nil { planRow.padding(.top, 14) }
            numbers.padding(.top, 18)
            actions().padding(.top, 18)
        }
        .padding(.horizontal, 20).padding(.bottom, 4)
    }

    // Аватарка 100 с кольцом цвета листа; в своём профиле — тёмная камера (в настройки профиля).
    private var avatar: some View {
        OwnTap(own: own, action: { nav.push(.settings(.profile)) }) {
            Avatar(name: user.name, url: user.avatar, size: 100)
                .overlay(Circle().strokeBorder(T.bg, lineWidth: 5))
                .overlay(alignment: .bottomTrailing) {
                    if own {
                        Image(systemName: "camera.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(T.onInk)
                            .frame(width: 30, height: 30).background(Circle().fill(T.ink))
                            .overlay(Circle().strokeBorder(T.bg, lineWidth: 3)).offset(x: 2)
                    }
                }
                .shadow(color: Color(hex: 0x161A2B).opacity(0.16), radius: 10, y: 8)
        }
        .accessibilityLabel(own ? "Сменить фото профиля" : user.name)
    }

    // Описание магазина: три строки по центру, «ещё» — раскрыть; своё — «Изменить» (витрина).
    @ViewBuilder private func about(_ shop: PublicShop?) -> some View {
        if let text = shop?.about, !text.isEmpty {
            Text(text).font(.on(14.5)).foregroundStyle(T.text2).lineSpacing(2).multilineTextAlignment(.center)
                .lineLimit(aboutOpen ? nil : 3).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            HStack(spacing: 16) {
                if text.count > 120 || text.contains("\n") {
                    Button(aboutOpen ? "Свернуть" : "Читать полностью") { withAnimation(.easeOut(duration: 0.2)) { aboutOpen.toggle() } }
                }
                if own { Button { nav.push(.business(.shop)) } label: { Label("Изменить", systemImage: "pencil") } }
            }
            .font(.on(14, .semibold)).foregroundStyle(T.accent).buttonStyle(.plain).padding(.top, 6)
        } else if own && shop != nil {
            // Своя витрина без описания — сразу туда, где его пишут.
            Button { nav.push(.business(.shop)) } label: { Label("Добавить описание магазина", systemImage: "plus") }
                .font(.on(14, .semibold)).foregroundStyle(T.accent).buttonStyle(.plain).padding(.top, 12)
        }
    }

    // Своя страница без тарифа: обложка и витрина закрыты — откроются с тарифом «Магазин».
    private var planRow: some View {
        Button { nav.push(.business(.hub)) } label: {
            HStack(spacing: 10) {
                Image(systemName: "lock.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(T.muted)
                Text("Обложка и витрина — с тарифом «Магазин»").font(.on(13.5)).foregroundStyle(T.text2)
                    .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                Text("Подробнее").font(.on(13.5, .bold)).foregroundStyle(T.accent).fixedSize()
            }
            .padding(.horizontal, 14).padding(.vertical, 11)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.surface))
        }
        .buttonStyle(.plain)
    }

    // Три числа колонками, между ними — тонкие разделители.
    private var numbers: some View {
        let ads = user.activeCount ?? count, deals = user.rep?.deals ?? 0, fans = user.followers ?? 0
        return HStack(spacing: 0) {
            num(ads, Fmt.plural(ads, "объявление", "объявления", "объявлений"))
            T.line.frame(width: 1, height: 34)
            num(deals, Fmt.plural(deals, "сделка", "сделки", "сделок"))
            T.line.frame(width: 1, height: 34)
            num(fans, Fmt.plural(fans, "подписчик", "подписчика", "подписчиков"))
        }
    }

    private func num(_ n: Int, _ label: String) -> some View {
        VStack(spacing: 1) {
            Text(Fmt.number(n)).font(.on(21, .heavy)).foregroundStyle(T.text)
            Text(label).font(.on(12.5)).foregroundStyle(T.muted).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    /// Кнопка в углу чужого профиля — «Поделиться». В своём её нет: «Поделиться» — среди кнопок (1.66.0).
    /// На обложке — белая на тёмном, без обложки — на сером.
    @ViewBuilder private func corner(dark: Bool) -> some View {
        if !own {
            ShareLink(item: API.shared.url("/u/\(user.id)"), subject: Text(user.name)) {
                Image(systemName: "square.and.arrow.up").font(.system(size: 16, weight: .semibold)).foregroundStyle(dark ? .white : T.text)
                    .frame(width: 40, height: 40).background(Circle().fill(dark ? Color.black.opacity(0.18) : T.surface))
            }
            .accessibilityLabel("Поделиться")
        }
    }
}

/// Своё — кнопка, чужое — просто содержимое (без бледности выключенной кнопки).
private struct OwnTap<Label: View>: View {
    let own: Bool
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    var body: some View {
        if own { Button(action: action, label: label).buttonStyle(.plain) } else { label() }
    }
}

/// «О магазине» (.shop-info): часы работы, адрес (в Яндекс Картах), доставка, сайт.
struct ShopAbout: View {
    let shop: PublicShop

    private struct Row { let icon: String; let title: String; let value: String; var link: (text: String, url: URL)? = nil }

    private var rows: [Row] {
        var r: [Row] = []
        if let h = shop.hours, !h.isEmpty { r.append(Row(icon: "clock", title: "Часы работы", value: h)) }
        if let a = shop.address, !a.isEmpty {
            let maps = URL(string: "https://yandex.ru/maps/?text=" + (a.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""))
            r.append(Row(icon: "mappin.and.ellipse", title: "Адрес", value: a, link: maps.map { ("Открыть в Яндекс Картах", $0) }))
        }
        if let d = shop.delivery, !d.isEmpty { r.append(Row(icon: "shippingbox", title: "Доставка", value: d)) }
        if let s = shop.site, let u = URL(string: s), let host = u.host {
            r.append(Row(icon: "link", title: "Сайт", value: "", link: (host.replacingOccurrences(of: "www.", with: ""), u)))
        }
        return r
    }

    var body: some View {
        let list = rows
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Group {
                        if shop.official == true { Image("SupportAvatar").resizable() }
                        else { Image(systemName: "storefront.fill").font(.system(size: 17, weight: .semibold)).foregroundStyle(T.accent).frame(width: 40, height: 40).background(Circle().fill(T.accentSoft)) }
                    }
                    .frame(width: 40, height: 40)
                    Text(shop.official == true ? "О Торгане" : "О магазине").font(.on(18, .heavy)).foregroundStyle(T.text)
                }
                ForEach(Array(list.enumerated()), id: \.offset) { _, r in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: r.icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(T.text2)
                            .frame(width: 34, height: 34).background(Circle().fill(T.surface))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.title).font(.on(12.5)).foregroundStyle(T.muted)
                            if !r.value.isEmpty { Text(r.value).font(.on(15)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true) }
                            if let l = r.link {
                                Link(destination: l.url) {
                                    HStack(spacing: 4) {
                                        Text(l.text).font(.on(14.5, .semibold))
                                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                                    }
                                    .foregroundStyle(T.accent)
                                }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .panel(radius: 24, padding: 16)
        }
    }
}

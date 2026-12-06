import SwiftUI

// MARK: - Карточка продавца: страница продавца и свой профиль (витрина)

/// Обложка — только у магазина (своя или фирменный градиент; решение 27.11, вариант C): без тарифа шапки нет, аватарка сверху,
/// а в своём профиле — строка «Обложка и витрина — с тарифом «Магазин»». Дальше имя с галочкой, скорость ответа, уровень,
/// описание магазина («Читать полностью»), три числа и кнопки (actions). Города и «на Торгане с» нет нигде (решение 27.11).
/// Своя (own): камера на аватарке и шестерёнка ведут в настройки профиля; иначе — «Поделиться».
struct SellerCard<Actions: View>: View {
    @EnvironmentObject private var app: AppState
    let user: PublicUser
    var count = 0
    var own = false
    @ViewBuilder let actions: () -> Actions
    @EnvironmentObject private var nav: Nav
    @State private var aboutOpen = false

    var body: some View {
        let u = user
        let shop = u.shop
        let sub = u.rep?.replyText.map { "Отвечает \($0)" } ?? ""
        VStack(alignment: .leading, spacing: 0) {
            if shop != nil {
                ZStack(alignment: .topTrailing) {
                    if let cover = API.shared.media(shop?.cover) {
                        RemoteImage(url: cover)
                    } else {
                        AuthGradient().overlay(alignment: .topTrailing) {
                            Circle().fill(.white.opacity(0.1)).frame(width: 170, height: 170).offset(x: 40, y: -70)
                        }
                    }
                    corner(dark: true).padding(.top, 18).padding(.trailing, 14)
                }
                .frame(height: 100).frame(maxWidth: .infinity).clipped()
            }
            VStack(alignment: .leading, spacing: 0) {
                // Свои фото и имя — кнопки (фото — в настройки профиля, имя — шторка «Аккаунты»); у чужого профиля — просто
                // фото и имя (выключенная кнопка была бы бледной).
                OwnTap(own: own, action: { nav.push(.settings(.profile)) }) {
                    Avatar(name: u.name, url: u.avatar, size: 84)
                        .overlay(Circle().strokeBorder(T.card, lineWidth: 4))
                        .overlay(alignment: .bottomTrailing) {
                            if own {
                                Image(systemName: "camera.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(T.text)
                                    .frame(width: 28, height: 28).background(Circle().fill(T.card)).overlay(Circle().strokeBorder(T.line, lineWidth: 1.5))
                            }
                        }
                        .shadow(color: Color(hex: 0x161A2B).opacity(0.15), radius: 10, y: 6)
                }
                .accessibilityLabel(own ? "Сменить фото профиля" : u.name)
                .padding(.top, shop != nil ? -42 : 18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .topTrailing) { if shop == nil { corner(dark: false).padding(.top, 16) } }
                OwnTap(own: own, action: { app.accountsOpen = true }) {
                    HStack(spacing: 6) {
                        Text(shop?.name ?? u.name).font(.on(22, .heavy)).foregroundStyle(T.text)
                        if u.badges?.official == true || u.badges?.shop == true { Verified(size: 22) }
                        if own { Image(systemName: "chevron.down").font(.system(size: 14, weight: .bold)).foregroundStyle(T.muted) }
                    }
                }
                .accessibilityHint(own ? "Переключить аккаунт" : "")
                .padding(.top, 10)
                if !sub.isEmpty { Text(sub).font(.on(13.5)).foregroundStyle(T.muted).padding(.top, 3).fixedSize(horizontal: false, vertical: true) }
                Group {
                    if shop?.official == true {
                        Text("Официальный аккаунт").font(.on(13, .bold)).foregroundStyle(T.accent)
                            .padding(.horizontal, 11).frame(height: 28).background(Capsule().fill(T.accentSoft))
                    } else { RepLine(rep: u.rep, medal: u.badges?.first) }
                }
                .padding(.top, 10)
                // Описание магазина: три строки, «Читать полностью» — раскрыть.
                if let about = shop?.about, !about.isEmpty {
                    Text(about).font(.on(14.5)).foregroundStyle(T.text2).lineSpacing(2)
                        .lineLimit(aboutOpen ? nil : 3).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
                    HStack(spacing: 16) {
                        if about.count > 120 || about.contains("\n") {
                            Button(aboutOpen ? "Свернуть" : "Читать полностью") { withAnimation(.easeOut(duration: 0.2)) { aboutOpen.toggle() } }
                                .font(.on(14, .semibold)).foregroundStyle(T.accent)
                        }
                        if own { Button { nav.push(.business(.shop)) } label: { Label("Изменить", systemImage: "pencil") }.font(.on(14, .semibold)).foregroundStyle(T.accent) }
                    }
                    .buttonStyle(.plain).padding(.top, 4)
                } else if own && shop != nil {
                    // Своя витрина без описания — сразу туда, где его пишут.
                    Button { nav.push(.business(.shop)) } label: { Label("Добавить описание магазина", systemImage: "plus") }
                        .font(.on(14, .semibold)).foregroundStyle(T.accent).buttonStyle(.plain).padding(.top, 10)
                }
                // Своя страница без тарифа: обложка и витрина закрыты — откроются с тарифом «Магазин».
                if own && shop == nil {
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
                    .buttonStyle(.plain).padding(.top, 14)
                }
                HStack(spacing: 8) {
                    let ads = u.activeCount ?? count
                    num(ads, Fmt.plural(ads, "объявление", "объявления", "объявлений"))
                    num(u.rep?.deals ?? 0, Fmt.plural(u.rep?.deals ?? 0, "сделка", "сделки", "сделок"))
                    num(u.followers ?? 0, Fmt.plural(u.followers ?? 0, "подписчик", "подписчика", "подписчиков"))
                }
                .padding(.top, 14)
                actions().padding(.top, 14)
            }
            .padding(.horizontal, 16).padding(.bottom, 16)
        }
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(T.card))
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(T.line, lineWidth: 1))
    }

    /// Кнопка в углу чужого профиля — «Поделиться». В своём её нет: шестерёнка дублировала «Изменить профиль» (1.66.0).
    /// На обложке — белая на тёмном, без обложки — на сером.
    @ViewBuilder private func corner(dark: Bool) -> some View {
        let icon = { (name: String) in
            Image(systemName: name).font(.system(size: 16, weight: .semibold)).foregroundStyle(dark ? .white : T.text)
                .frame(width: 40, height: 40).background(Circle().fill(dark ? Color.black.opacity(0.18) : T.surface))
        }
        if !own {
            ShareLink(item: API.shared.url("/u/\(user.id)"), subject: Text(user.name)) { icon("square.and.arrow.up") }.accessibilityLabel("Поделиться")
        }
    }

    private func num(_ n: Int, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(n)").font(.on(18, .heavy)).foregroundStyle(T.text)
            Text(label).font(.on(12)).foregroundStyle(T.muted).lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(T.line, lineWidth: 1))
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

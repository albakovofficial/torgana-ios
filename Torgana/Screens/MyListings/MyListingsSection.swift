import SwiftUI

// «Мои объявления» в профиле — как renderMyListings сайта (mylist.js): переключатель «Объявления · Черновики · Архив» (2.3),
// под ним — статусы раздела; баннер «Нужно исправить», крупные карточки (.air-lcard): фото 220 со статусом, «Статистика» и «⋯»
// на фото, цена, название, город, просмотры, «Опубликовано … · до …», автопубликация, «Продано» и «В архив».
// Черновики и архив — небольшие карточки (MyArchive.swift). «Продвинуть» в приложении не показываем (правило App Store 3.1.1).
struct MyListingsSection: View {
    @ObservedObject var store: MyListingsStore
    @EnvironmentObject private var nav: Nav

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !store.items.isEmpty || !store.drafts.isEmpty { tabs }
            if store.loading && store.items.isEmpty {
                SkeletonRows(count: 3, image: 84, round: false)
            } else if let error = store.error, store.items.isEmpty {
                LoadFailed(error: error, retry: store.load)
            } else {
                switch nav.my.tab {
                case .live: live
                case .drafts: drafts
                case .archive: archive
                }
            }
        }
        .animation(.easeOut(duration: 0.2), value: nav.my)
    }

    @ViewBuilder private var live: some View {
        if store.live.isEmpty {
            if store.items.isEmpty { FirstListingCard { nav.open(path: "/new") } }
            else { EmptyState(icon: "tray", title: "Сейчас ничего не продаёте", text: "Разместите новое объявление или верните что-нибудь из Архива.") }
        } else {
            chips(store.statuses(nav.my.status).map { s in Chip(id: s.rawValue, title: s.title, n: store.count(s), on: nav.my.status == s) { nav.my.status = s } })
            if let fix = store.toFix.first { attention(fix, count: store.toFix.count) }
            let list = store.shown(nav.my.status)
            if list.isEmpty {
                EmptyState(icon: "tray", title: "Здесь пусто", text: nav.my.status.empty)
            } else {
                LazyVStack(spacing: 16) { ForEach(list) { l in MyCard(l: l, store: store) } }
            }
        }
    }

    @ViewBuilder private var drafts: some View {
        if store.drafts.isEmpty {
            EmptyState(icon: "square.and.pencil", title: "Черновиков нет", text: "Начните объявление и закройте — оно само сохранится здесь на 30 дней.")
        } else {
            Text("Незаконченные объявления, видны только вам").font(.on(14)).foregroundStyle(T.muted).padding(.leading, 2)
            LazyVStack(spacing: 14) { ForEach(store.drafts) { d in DraftCard(d: d, store: store) } }
        }
    }

    @ViewBuilder private var archive: some View {
        if store.archive.isEmpty {
            EmptyState(icon: "archivebox", title: "Архив пуст", text: ArchiveKind.archived.empty)
        } else {
            chips(store.kinds(nav.my.kind).map { k in Chip(id: k.rawValue, title: k.title, n: store.count(k), on: nav.my.kind == k) { nav.my.kind = k } }, tight: true)
            let list = store.archived(nav.my.kind)
            if list.isEmpty { EmptyState(icon: "archivebox", title: "Здесь пусто", text: nav.my.kind.empty) }
            else { LazyVStack(spacing: 14) { ForEach(list) { l in ArchiveCard(l: l, store: store) } } }
        }
    }

    // Раздел — вдавленная дорожка, выбранный приподнят (как вкладки главной), с числом.
    // С самым крупным шрифтом три названия в ряд не помещаются: тогда они мельче (раньше профиль становился шире экрана).
    private var tabs: some View {
        ViewThatFits(in: .horizontal) { tabRow(fit: false); tabRow(fit: true) }
    }

    private func tabRow(fit: Bool) -> some View {
        HStack(spacing: 2) {
            ForEach(MyTab.allCases) { t in
                let on = nav.my.tab == t, n = store.count(t)
                Button { Haptic.select(); nav.my.tab = t } label: {
                    HStack(spacing: 5) {
                        Text(t.title).font(.on(14.5, on ? .bold : .semibold)).foregroundStyle(on ? T.text : T.muted)
                        if n > 0 { Text("\(n)").font(.on(13, .bold)).foregroundStyle(on ? T.accent : T.muted) }
                    }
                    .lineLimit(1).minimumScaleFactor(fit ? 0.5 : 1).fixedSize(horizontal: !fit, vertical: false)
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity).frame(height: 44)
                    .background(Capsule().fill(T.raisedSm).opacity(on ? 1 : 0))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(n > 0 ? "\(t.title), \(n)" : t.title)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Capsule().fill(T.sunken))
    }

    private struct Chip: Identifiable { let id: String; let title: String; let n: Int; let on: Bool; let pick: () -> Void }

    // Плашки статусов (.air-tab): выбранная — кобальт.
    private func chips(_ list: [Chip], tight: Bool = false) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: tight ? 6 : 8) {
                    ForEach(list) { c in
                        Button { c.pick(); Haptic.select() } label: {
                            HStack(spacing: 5) {
                                Text(c.title).font(.on(14, c.on ? .semibold : .medium))
                                Text("\(c.n)").font(.on(12, .bold)).opacity(c.on ? 0.85 : 0.7)
                            }
                            .foregroundStyle(c.on ? .white : T.text2)
                            .padding(.horizontal, tight ? 12 : 16).frame(height: 40)
                            .background(Capsule().fill(c.on ? AnyShapeStyle(T.accentRaised) : AnyShapeStyle(T.raisedSm)))
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .id(c.id)
                        .accessibilityLabel("\(c.title), \(c.n)")
                        .accessibilityAddTraits(c.on ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 8)   // место для мягких теней
            }
            .padding(.horizontal, -20).padding(.vertical, -8)
            .onChange(of: list.first { $0.on }?.id, initial: true) { _, id in withAnimation { proxy.scrollTo(id, anchor: .center) } }
        }
    }

    // «1 объявление нужно исправить» (.pf-attn): жёлтая плашка, причина и «Исправить».
    private func attention(_ l: MyListing, count: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 17, weight: .semibold)).foregroundStyle(T.warnIcon)
                    .frame(width: 40, height: 40).background(Circle().fill(T.raised))
                VStack(alignment: .leading, spacing: 2) {
                    Text(count == 1 ? "1 объявление нужно исправить" : "\(count) \(Fmt.plural(count, "объявление", "объявления", "объявлений")) нужно исправить")
                        .font(.on(15, .bold)).foregroundStyle(T.text)
                    Text("«\(l.title)» — \(l.rejectReason.flatMap { $0.isEmpty ? nil : $0 } ?? "причина не указана")")
                        .font(.on(14)).foregroundStyle(T.warnInk).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            // Кнопка — под текстом, как перенос строки у .pf-attn сайта на телефоне.
            Button("Исправить") { nav.push(.edit(l.id)) }
                .font(.on(14, .semibold)).foregroundStyle(T.onInk)
                .padding(.horizontal, 16).frame(height: 36).background(Capsule().fill(T.ink))
                .buttonStyle(.plain)
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.warnSoft))
    }
}

/// Своё объявление (.air-lcard).
struct MyCard: View {
    let l: MyListing
    @ObservedObject var store: MyListingsStore
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var app: AppState
    @State private var ask = MyAsk()

    private var pinned: Bool { app.me?.shop?.pins?.contains(l.id) == true }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .top) {
                Button { nav.push(.listing(l.id)) } label: {
                    FullPhoto(url: API.shared.media(l.photo)).frame(maxWidth: .infinity).frame(height: 220).clipped()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(l.title)
                HStack(alignment: .top, spacing: 6) {
                    FlowLayout(spacing: 6) {
                        chip { StatusTag(tag: l.tag) }
                        if l.myStatus == .active && pinned {
                            chip { Label("Закреплено", systemImage: "pin.fill").labelStyle(TightLabel()).font(.on(12.5, .bold)).foregroundStyle(Color(hex: 0x1F7A45)) }
                        }
                    }
                    Spacer(minLength: 0)
                    side
                }
                .padding(14)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(l.priceText).font(.on(24, .heavy)).foregroundStyle(l.sale == nil ? T.text : T.sale)
                    if l.sale != nil, let p = l.price { OldPrice(text: Fmt.price(p, unit: l.priceUnit), size: 15) }
                }
                Button { nav.push(.listing(l.id)) } label: {
                    Text(l.title).font(.on(16, .semibold)).foregroundStyle(T.text).lineLimit(2).multilineTextAlignment(.leading)
                }
                .buttonStyle(.plain)
                meta
                if live, let until = l.expiresAt { Text("Опубликовано \(Fmt.day(l.createdAt)) · до \(Fmt.date(until))").font(.on(13)).foregroundStyle(T.muted) }
                if let s = l.sale {
                    HStack(spacing: 6) { SaleBadge(pct: s.pct, small: true); Text("до \(s.untilText)").font(.on(12.5, .semibold)).foregroundStyle(T.text2) }
                }
                if let p = l.promo { pill("megaphone.fill", promoText(p)) }
                if live, let until = l.expiresAt {
                    AutoSwitch(on: Binding(get: { l.autoRenew == true }, set: { on in Task { await store.setAuto(l, on) } }), title: "Автопубликация", note: AutoSwitch.note(l.autoRenew == true, until: until))
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.surface)).padding(.top, 6)
                }
                buttons
                note.padding(.top, 2)
            }
            .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 18)
        }
        .background(T.card)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Color(hex: 0x8A8378).opacity(0.06), radius: 14, y: 8)
        .modifier(MyAskSheets(l: l, store: store, ask: $ask))
    }

    private var live: Bool { l.myStatus == .active }
    private var place: String { [l.city, live ? nil : Fmt.day(l.createdAt)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ") }

    /// Белая плашка на фото (статус, «Закреплено»).
    /// Белая плашка поверх фото — белая и в тёмной теме, поэтому и буквы на ней — цветами светлой.
    private func chip<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        content().environment(\.colorScheme, .light)
            .padding(.horizontal, 11).frame(height: 28).background(Capsule().fill(.white.opacity(0.95)))
    }

    // Город — слева, просмотры и «в избранном» — справа.
    private var meta: some View {
        HStack(spacing: 12) {
            Text(place).lineLimit(1)
            Spacer(minLength: 0)
            Label(Fmt.number(l.views ?? 0), systemImage: "eye").accessibilityLabel("Просмотры: \(l.views ?? 0)")
            Label("\(l.favCount ?? 0)", systemImage: "heart").accessibilityLabel("В избранном: \(l.favCount ?? 0)")
        }
        .font(.on(13)).foregroundStyle(T.muted).labelStyle(TightLabel())
    }

    // Опубликовано — «Продано» и «В архив» («Изменить» — в «⋯»); остальное — «Изменить» или «Исправить».
    @ViewBuilder private var buttons: some View {
        HStack(spacing: 8) {
            if live {
                bigButton("Продано", "checkmark", T.good, T.goodSoft) { Task { await store.toArchive(l, sold: true) } }
                bigButton("В архив", "archivebox", T.text, T.surface) { Task { await store.toArchive(l, sold: false) } }
            } else if !l.final {
                let fix = l.myStatus == .rejected
                bigButton(fix ? "Исправить" : "Изменить", "pencil", fix ? T.accent : T.text, fix ? T.accentSoft : T.surface) { nav.push(.edit(l.id)) }
            }
        }
        .padding(.top, 8)
    }

    private func bigButton(_ title: String, _ icon: String, _ fg: Color, _ bg: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(.on(15, .bold)).foregroundStyle(fg).lineLimit(1).minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity).frame(height: 44).background(Capsule().fill(bg))
        }
        .buttonStyle(.plain)
    }

    // «Статистика» и «…» на фото (.air-lbtns, 36 pt, белые).
    private var side: some View {
        HStack(spacing: 8) {
            if live {
                Button { nav.push(.listingStats(l.id)) } label: { photoIcon("chart.bar") }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Статистика объявления")
            }
            Menu { MyActions(l: l, store: store, ask: $ask) } label: { photoIcon("ellipsis") }
                .accessibilityLabel("Действия с объявлением")
        }
    }

    private func photoIcon(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 15, weight: .bold)).foregroundStyle(Color(hex: 0x1C1B19))
            .frame(width: 36, height: 36).background(Circle().fill(.white.opacity(0.95)))
    }

    // Пояснение под карточкой (.ml-note): запланировано, срок истёк, на проверке, отклонено.
    @ViewBuilder private var note: some View {
        switch l.myStatus {
        case .scheduled:
            noteBox(T.accentSoft, Text("\(Image(systemName: "clock")) Проверено — опубликуем \(Self.atTime(l.publishAt)) (мск). Видно только вам."))
        case .pending:
            noteBox(T.warnSoft, Text((l.flags.flatMap { $0.isEmpty ? nil : "Проверяем внимательнее: похоже на «\($0)». " } ?? "")
                                     + (l.review?.line ?? "Модератор проверит объявление — обычно это несколько часов.")))
        case .rejected, .declined:
            noteBox(T.dangerSoft, rejectText)
            if l.final {
                Button { nav.push(.supportNew(about: "l\(l.id)")) } label: { Label("Написать в поддержку", systemImage: "bubble.left") }
                    .buttonStyle(TButton(kind: .tint, height: 44))
            }
        default: EmptyView()
        }
    }

    private var rejectText: Text {
        if l.final {
            return Text("Отклонено модерацией: ").fontWeight(.bold) + Text(l.rejectReason.flatMap { $0.isEmpty ? nil : $0 } ?? "причина не указана")
                + Text(". Исправить или опубликовать снова нельзя — только удалить. Не согласны — напишите нам.")
        }
        var t = Text("Причина: ").fontWeight(.bold) + Text(l.rejectReason.flatMap { $0.isEmpty ? nil : $0 } ?? "не указана")
        if l.appealAt != nil { t = t + Text(" · апелляция отправлена") }
        if let r = l.appealReply, !r.isEmpty { t = t + Text("\nОтвет на апелляцию: ").fontWeight(.bold) + Text(r) }
        return t
    }

    private func noteBox(_ fill: Color, _ text: Text) -> some View {
        text.font(.on(14)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: T.rSm, style: .continuous).fill(fill))
    }

    private func pill(_ icon: String, _ text: String, soft: Bool = false) -> some View {
        Label(text, systemImage: icon).labelStyle(TightLabel())
            .font(.on(12, .bold)).foregroundStyle(soft ? T.text2 : T.accent).lineLimit(1)
            .padding(.horizontal, 9).frame(minHeight: 24)
            .background(Capsule().fill(soft ? T.surface : T.accentSoft))
    }

    private func promoText(_ p: MyPromo) -> String {
        guard p.status == "active", let end = p.endsAt else { return "Реклама" }
        let days = max(1, Int(ceil((end / 1000 - Date().timeIntervalSince1970) / 86400)))
        return "Реклама · ещё \(days) \(Fmt.plural(days, "день", "дня", "дней"))"
    }

    /// «12 декабря в 10:00» по Москве — как atTime сайта.
    static func atTime(_ ms: Double?) -> String {
        guard let ms else { return "в выбранное время" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.timeZone = TimeZone(identifier: "Europe/Moscow")
        f.dateFormat = "d MMMM в HH:mm"
        return f.string(from: Date(timeIntervalSince1970: ms / 1000))
    }
}

import SwiftUI

// «Мои объявления» в профиле — как renderMyListings сайта (мобильная вёрстка 393 pt): плашки статусов с числами,
// баннер «Нужно исправить», карточки .ml-card (фото 84, статус точкой, название 15/600, цена 16/800, просмотры,
// избранное, город и срок; справа — «Статистика» и «…»), под карточкой — пояснение статуса (.ml-note).
struct MyListingsSection: View {
    @ObservedObject var store: MyListingsStore
    @EnvironmentObject private var nav: Nav

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !store.items.isEmpty { chips }
            if let fix = store.toFix.first { attention(fix, count: store.toFix.count) }
            if store.loading && store.items.isEmpty {
                SkeletonRows(count: 3, image: 84, round: false)
            } else if let error = store.error, store.items.isEmpty {
                LoadFailed(error: error, retry: store.load)
            } else if store.items.isEmpty {
                EmptyState(icon: "tag", title: "Пока нет объявлений", text: "Бесплатно и за пару минут.",
                           button: "Создать первое объявление") { nav.open(path: "/new") }
            } else if store.shown.isEmpty {
                EmptyState(icon: "tray", title: "Здесь пусто", text: store.tab.empty)
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(store.shown) { l in MyCard(l: l, store: store) }
                }
            }
        }
        .animation(.easeOut(duration: 0.2), value: store.tab)
    }

    // Плашки статусов (.pf-status .chip): выбранная — синяя заливка, пустые — серым числом.
    private var chips: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(store.tabs) { s in
                        let on = store.tab == s
                        let n = store.count(s)
                        Button { store.tab = s; Haptic.select() } label: {
                            HStack(spacing: 6) {
                                Text(s.title).font(.on(14, on ? .semibold : .medium))
                                Text("\(n)").font(.on(12, .bold)).opacity(on ? 0.85 : n == 0 ? 0.55 : 0.7)
                            }
                            .foregroundStyle(on ? .white : T.text2)
                            .padding(.horizontal, 16).frame(height: 40)
                            .background(Capsule().fill(on ? AnyShapeStyle(T.grad) : AnyShapeStyle(T.card)))
                            .overlay(Capsule().strokeBorder(on ? .clear : T.line, lineWidth: 1))
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .id(s)
                        .accessibilityLabel("\(s.title), \(n)")
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 20)
            }
            .padding(.horizontal, -20)
            .onChange(of: store.tab, initial: true) { _, t in withAnimation { proxy.scrollTo(t, anchor: .center) } }
        }
    }

    // «1 объявление нужно исправить» (.pf-attn): жёлтая плашка, причина и «Исправить».
    private func attention(_ l: MyListing, count: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 17, weight: .semibold)).foregroundStyle(T.warnIcon)
                    .frame(width: 40, height: 40).background(Circle().fill(T.card))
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

/// Своё объявление (.ml-card).
struct MyCard: View {
    let l: MyListing
    @ObservedObject var store: MyListingsStore
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var app: AppState
    @State private var askDelete = false
    @State private var appeal = false
    @State private var saleOpen = false

    private var pinned: Bool { app.me?.shop?.pins?.contains(l.id) == true }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topTrailing) {
                Button { nav.push(.listing(l.id)) } label: { main }.buttonStyle(.plain)
                side
            }
            note
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.card))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(T.line, lineWidth: 1))
        .confirmationDialog("Удалить объявление?", isPresented: $askDelete, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) { Task { await store.delete(l) } }
        } message: {
            Text("Объявление пропадёт с сайта, вернуть его нельзя. Переписки с покупателями сохранятся — в них будет пометка «Объявление удалено».")
        }
        .sheet(isPresented: $saleOpen) { SaleSheet(l: l) { store.setSale(l.id, $0) } }
        .sheet(isPresented: $appeal) {
            TextAskSheet(title: "Апелляция", text: "Объясните, почему решение модерации стоит пересмотреть. Апелляцию рассмотрит человек.",
                         placeholder: "Например: на фото именно этот товар, вот ещё детали…", min: 10) { try await store.appeal(l, $0) }
        }
    }

    private var main: some View {
        HStack(alignment: .top, spacing: 12) {
            FullPhoto(url: API.shared.media(l.photo))
                .frame(width: 84, height: 84)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                StatusTag(tag: l.tag).padding(.trailing, sideWidth)
                Text(l.title).font(.on(15, .semibold)).foregroundStyle(T.text).lineLimit(2).multilineTextAlignment(.leading)
                    .padding(.trailing, sideWidth)
                if l.myStatus == .active && pinned { pill("pin.fill", "Закреплено на витрине", soft: true) }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(l.priceText).font(.on(16, .heavy)).foregroundStyle(l.sale == nil ? T.text : T.sale)
                    if l.sale != nil, let p = l.price { OldPrice(text: Fmt.price(p, unit: l.priceUnit), size: 12.5) }
                }
                if let s = l.sale {
                    HStack(spacing: 6) { SaleBadge(pct: s.pct, small: true); Text("до \(s.untilText)").font(.on(12.5, .semibold)).foregroundStyle(T.text2) }
                }
                if let p = l.promo { pill("megaphone.fill", promoText(p)) }
                meta
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Открыть объявление")
    }

    // Просмотры, в избранном, город и дата, срок публикации (.ml-meta).
    private var meta: some View {
        FlowLayout(spacing: 12) {
            Label(Fmt.number(l.views ?? 0), systemImage: "eye").accessibilityLabel("Просмотры: \(l.views ?? 0)")
            Label("\(l.favCount ?? 0)", systemImage: "heart").accessibilityLabel("В избранном: \(l.favCount ?? 0)")
            let place = [l.city, Fmt.day(l.createdAt)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            if !place.isEmpty { Text(place) }
            if l.myStatus == .active, let until = l.expiresAt { Label("до \(Fmt.day(until))", systemImage: "clock") }
        }
        .font(.on(13)).foregroundStyle(T.muted).labelStyle(TightLabel())
        .padding(.top, 2)
    }

    private var sideWidth: CGFloat { l.hasStats ? 84 : 42 }

    // «Статистика» и «…» в правом верхнем углу (.ml-side, 38 pt).
    private var side: some View {
        HStack(spacing: 6) {
            if l.hasStats {
                Button { nav.push(.listingStats(l.id)) } label: { RoundIcon(icon: "chart.bar", size: 38) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Статистика объявления")
            }
            Menu { actions } label: { RoundIcon(icon: "ellipsis", size: 38) }
                .accessibilityLabel("Действия с объявлением")
        }
    }

    // Действия — как actionSheet сайта, в том же порядке.
    @ViewBuilder private var actions: some View {
        let s = l.myStatus
        Button { nav.push(.listing(l.id)) } label: { Label("Открыть объявление", systemImage: "eye") }
        if l.hasStats { Button { nav.push(.listingStats(l.id)) } label: { Label("Статистика", systemImage: "chart.bar") } }
        if !l.final { Button { nav.push(.edit(l.id)) } label: { Label(s == .rejected ? "Исправить" : "Изменить", systemImage: "pencil") } }
        if app.me?.shop?.canSale == true, l.price != nil, [.active, .pending, .scheduled, .archived].contains(s) {
            Button { saleOpen = true } label: { Label(l.sale.map { "Скидка −\($0.pct)%" } ?? "Поставить скидку", systemImage: "percent") }
        }
        if s == .active {
            Button { Task { await store.setStatus(l, .sold, "Отмечено как проданное") } } label: { Label("Отметить «Продано»", systemImage: "checkmark.circle") }
            Button { Task { await store.setStatus(l, .archived, "Снято с публикации") } } label: { Label("Снять с публикации", systemImage: "pause.circle") }
        }
        if s == .sold || s == .archived {
            Button { Task { await store.setStatus(l, .active, l.expired ? "Снова опубликовано — на 30 дней" : "Снова опубликовано") } } label: {
                Label("Опубликовать снова", systemImage: "arrow.clockwise")
            }
        }
        if s == .scheduled {
            Button { Task { await store.setStatus(l, .active, "Опубликовано") } } label: { Label("Опубликовать сейчас", systemImage: "arrow.up.circle") }
            Button { Task { await store.setStatus(l, .archived, "Публикация отменена") } } label: { Label("Не публиковать", systemImage: "pause.circle") }
        }
        if s == .rejected && !l.final && l.appealAt == nil && (l.appealReply ?? "").isEmpty {
            Button { appeal = true } label: { Label("Подать апелляцию", systemImage: "bubble.left") }
        }
        if s == .active {
            ShareLink(item: API.shared.url("/l/\(l.id)"), subject: Text(l.title), message: Text("\(l.title) — \(l.priceText)")) {
                Label("Поделиться", systemImage: "square.and.arrow.up")
            }
            if app.me?.shop?.canPin == true {
                Button { Task { await store.pin(l, !pinned) } } label: {
                    Label(pinned ? "Открепить с витрины" : "Закрепить на витрине", systemImage: pinned ? "pin.slash" : "pin")
                }
            }
        }
        Divider()
        Button(role: .destructive) { askDelete = true } label: { Label("Удалить", systemImage: "trash") }
    }

    // Пояснение под карточкой (.ml-note): запланировано, срок истёк, на проверке, отклонено.
    @ViewBuilder private var note: some View {
        switch l.myStatus {
        case .scheduled:
            noteBox(T.accentSoft, Text("\(Image(systemName: "clock")) Проверено — опубликуем \(Self.atTime(l.publishAt)) (мск). Видно только вам."))
        case .pending:
            noteBox(T.warnSoft, Text((l.flags.flatMap { $0.isEmpty ? nil : "Проверяем внимательнее: похоже на «\($0)». " } ?? "")
                                     + (l.review?.line ?? "Модератор проверит объявление — обычно это несколько часов.")))
        case .rejected:
            noteBox(T.dangerSoft, rejectText)
        default:
            if l.expired {
                noteBox(T.surface, Text("Прошло 30 дней, объявление снято. Если ещё актуально — опубликуйте снова: бесплатно, окажется среди свежих."))
            }
        }
    }

    private var rejectText: Text {
        if l.final {
            return Text("Отклонено модерацией: ").fontWeight(.bold) + Text(l.rejectReason.flatMap { $0.isEmpty ? nil : $0 } ?? "причина не указана")
                + Text(". Исправить или опубликовать снова нельзя — только удалить. Не согласны — напишите в поддержку.")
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

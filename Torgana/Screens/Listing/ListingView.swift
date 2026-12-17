import SwiftUI

// Объявление — как страница объявления сайта на телефоне: фото, карточка (название, избранное, поделиться,
// просмотры, цена, «Написать продавцу», «Предложить цену»), характеристики, описание, условия, продавец,
// предупреждение о мошенниках, похожие. Она же — превью на последнем шаге подачи (draft).
struct ListingView: View {
    let id: Int
    /// Превью при подаче («Всё верно?»): та же страница без кнопок покупателя; «Изменить» возвращает к полю.
    var draft: Draft? = nil

    struct Draft {
        let data: ListingResponse
        /// Снятые фото — показываем сразу, не дожидаясь сервера (по порядку с data.listing.photos).
        let images: [UIImage?]
        let edit: (Field) -> Void
    }
    enum Field { case photos, price, text }

    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @State private var data: ListingResponse?
    @State private var error: String?
    @State private var page = 0
    @State private var gallery = false
    @State private var report = false
    @State private var offer = false
    @State private var writing = false
    /// Выбранные цвет и размер (варианты, сайт 1.70.0).
    @State private var pick = VariantPick()

    var body: some View {
        if let draft { blocks(draft.data) } else { screen }
    }

    private var screen: some View {
        Group {
            if let d = data { content(d) }
            else if let error { LoadFailed(title: "Не открылось", error: error, retry: load).padding(20) }
            else { ScrollView { BackButton().padding(.top, 10).frame(maxWidth: .infinity, alignment: .leading); SkeletonListing().padding(.top, 14) }.padding(.horizontal, 20).scrollDisabled(true) }
        }
        .sitePage()
        .task { if data == nil { await load() } }
        .refreshable { await load() }
        .fullScreenCover(isPresented: $gallery) { if let d = data { Gallery(photos: d.listing.photos ?? [], page: $page) } }
        .sheet(isPresented: $report) { ReportSheet(listingId: id) }
        .sheet(isPresented: $offer) {
            if let l = data?.listing {
                PriceSheet(title: "Предложить цену", hint: "Цена продавца — \(Fmt.price(l.price, unit: l.priceUnit)). Предложение придёт ему в чат.") { sum in
                    await app.openChat(listingId: l.id, offer: sum)
                    return nil
                }
                .presentationDetents([.medium])
            }
        }
    }

    private func load() async {
        do {
            let d: ListingResponse = try await API.shared.get("/api/listings/\(id)")
            if let v = d.listing.variants, data?.listing.variants == nil { pick = .initial(v, owner: d.listing.isOwner == true) }
            data = d
            error = nil
            _ = try? await API.shared.post("/api/stats/view", ["id": id], as: JSONValue.self)
        } catch {
            self.error = error.userMessage()
        }
    }

    private func content(_ d: ListingResponse) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    BackButton().padding(.top, 10)
                    blocks(d).padding(.top, 14)
                }
                .padding(.horizontal, 20)
                TabBarSpace()
            }
            #if DEBUG
            .task {   // снимок «/l/5#bottom» — блок продавца, «/l/9#variants» — выбор цвета и размера
                let d = UserDefaults.standard
                guard d.bool(forKey: "bottom") || d.bool(forKey: "variants") else { return }
                try? await Task.sleep(nanoseconds: 800_000_000)
                proxy.scrollTo(d.bool(forKey: "bottom") ? "seller" : "variants", anchor: .center)
            }
            #endif
        }
    }

    @ViewBuilder private func blocks(_ d: ListingResponse) -> some View {
        let l = d.listing
        VStack(alignment: .leading, spacing: 0) {
            photos(l)
            panel(l).padding(.top, 28)
            if draft == nil, l.status != nil && l.status != "active" { statusNote(l).padding(.top, 16) }
            if let pc = PartCard(l) { pc.padding(.top, 28) }   // 1.107.0: номер детали и «Подходит» у запчастей
            if let specs = l.specs?.filter({ !PartCard.keys.contains($0.key ?? "") }), !specs.isEmpty { specsBlock(l, specs).padding(.top, 36) }
            if let text = l.description, !text.isEmpty {
                section("Описание", edit: .text) { Text(text).font(.on(18)).foregroundStyle(T.text).lineSpacing(6).textSelection(.enabled) }
                    .padding(.top, 36)
            }
            if let s = d.seller { seller(s, own: l.isOwner == true).padding(.top, 36).id("seller") }
            if draft == nil {
                fraud.padding(.top, 16)
                if let similar = d.similar, !similar.isEmpty {
                    section("Похожие объявления") { ListingGrid(items: similar) }.padding(.top, 36)
                }
            }
        }
    }

    /// «Изменить» в превью подачи.
    @ViewBuilder private func editLink(_ f: Field) -> some View {
        if let draft {
            Button("Изменить") { draft.edit(f) }.font(.on(15, .semibold)).foregroundStyle(T.accent).buttonStyle(.plain)
        }
    }

    private func photos(_ l: Listing) -> some View {
        let list = l.photos ?? []
        return Color.clear
            .aspectRatio(4 / 3, contentMode: .fit)
            .overlay {
                if list.isEmpty {
                    T.surface.overlay(Image(systemName: "photo").font(.system(size: 40)).foregroundStyle(T.faint))
                        .onTapGesture { draft?.edit(.photos) }
                } else {
                    TabView(selection: $page) {
                        ForEach(Array(list.enumerated()), id: \.offset) { i, p in
                            Group {
                                // Фото целиком (как на сайте): по краям — оно же, размытое, а не обрезка.
                                if let img = draft?.images[safe: i] ?? nil {
                                    FullLocalPhoto(image: img)
                                } else {
                                    FullPhoto(url: API.shared.media(p))
                                }
                            }
                            .clipped()
                            .contentShape(Rectangle())
                            .onTapGesture { if let draft { draft.edit(.photos) } else { gallery = true } }
                            // VoiceOver: фото — кнопка «Фото 2 из 5», двойное касание открывает на весь экран.
                            .accessibilityElement()
                            .accessibilityLabel("Фото \(i + 1) из \(list.count)")
                            .accessibilityAddTraits(.isButton)
                            .accessibilityHint(draft == nil ? "Открыть на весь экран" : "Изменить фото")
                            .tag(i)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .onChange(of: page) { _, _ in Haptic.select() }
                }
            }
            .overlay(alignment: .bottom) {
                if list.count > 1 {
                    Text("\(page + 1) из \(list.count)")
                        .font(.on(13, .semibold)).foregroundStyle(T.text).monospacedDigit()
                        .accessibilityHidden(true)   // номер фото VoiceOver читает у самого фото
                        .contentTransition(.numericText())
                        .animation(.snappy, value: page)
                        .padding(.horizontal, 12).frame(height: 28)
                        .background(Capsule().fill(T.card.opacity(0.92)))
                        .padding(.bottom, 12)
                }
            }
            .overlay(alignment: .topLeading) { if l.demo == true { DemoBadge(big: true) } }
            .overlay(alignment: .topTrailing) {
                if let draft {
                    Button { draft.edit(.photos) } label: {
                        Label("Фото", systemImage: "pencil").font(.on(13, .semibold)).foregroundStyle(T.accent)
                            .padding(.horizontal, 12).frame(height: 32).background(Capsule().fill(T.card))
                    }
                    .buttonStyle(.plain).padding(12)
                }
            }
            .background(T.surface)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    // Карточка объявления (решение 7.12, вариант 1 «Цена — главное»): цена первой и крупно, рядом сердце и «Поделиться»;
    // торг, доставка и обмен — плашками; название, город и время одной строкой, просмотры и избранное — мелко;
    // кнопки в ряд: «Своя цена» (мягкая) и «Написать» (главная); «Пожаловаться» — тихой ссылкой внизу.
    // Без цены — «Цена договорная» и одна кнопка «Спросить цену»: предлагать свою цену не к чему (как на сайте).
    private func panel(_ l: Listing) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            priceRow(l)
            let tags = dealTags(l)
            if !tags.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(tags, id: \.text) { t in
                        HStack(spacing: 6) {
                            Image(systemName: t.icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(T.muted)
                            Text(t.text).font(.on(13.5, .semibold)).foregroundStyle(T.text2)
                        }
                        .padding(.horizontal, 11).frame(height: 32)
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(T.surface))
                    }
                }
                .padding(.top, 10)
            }
            Text(l.title).font(.on(21, .bold)).foregroundStyle(T.text).lineSpacing(1).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
            let place = [l.metro?.name.map { "м. \($0)" }, l.city].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
            Text([place, Fmt.dayTime(l.createdAt)].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.on(14)).foregroundStyle(T.muted).lineLimit(1).padding(.top, 6)
            if draft == nil {
                HStack(spacing: 14) {
                    Label("\(l.views ?? 0) \(Fmt.plural(l.views ?? 0, "просмотр", "просмотра", "просмотров"))", systemImage: "eye")
                    Label("\(l.favCount ?? 0) в избранном", systemImage: "heart")
                }
                .font(.on(13)).foregroundStyle(T.muted).labelStyle(MetaLabel()).padding(.top, 6)
            }
            if let v = l.variants { variantPicker(l, v).padding(.top, 20).id("variants") }
            if draft == nil {
                actions(l).padding(.top, 20)
                if l.demo != true && l.isOwner != true {
                    note.padding(.top, 16)
                    if app.me != nil && l.status == "active" {
                        Button { report = true } label: { Label("Пожаловаться на объявление", systemImage: "flag") }
                            .font(.on(13.5, .semibold)).foregroundStyle(T.muted).buttonStyle(.plain)
                            .frame(maxWidth: .infinity).padding(.top, 14)
                    }
                }
            }
        }
        .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 20)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(T.card).shadow(color: Color(hex: 0x101010).opacity(0.06), radius: 14, y: 12))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(T.line, lineWidth: 1))
    }

    // Цена (или «Цена договорная»); справа — сердце (коралл) и «Поделиться». 1.95.0: со скидкой магазина цена
    // коралловая, старая под ней зачёркнута «от руки», «−N%» — справа напротив (выбор владельца 14.12).
    private func priceRow(_ l: Listing) -> some View {
        let sale = l.status == "sold" ? nil : l.sale
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    if l.price == nil && l.variants == nil {
                        Text("Цена договорная").font(.on(26, .heavy)).foregroundStyle(T.text).kerning(-0.5)
                        Text("Продавец назовёт её в чате").font(.on(13.5)).foregroundStyle(T.muted)
                    } else {
                        Text(priceText(l)).font(.on(34, .heavy)).foregroundStyle(sale == nil ? T.text : T.sale).kerning(-1).minimumScaleFactor(0.6).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                priceButtons(l)
            }
            if let sale, let was = wasText(l) {
                HStack(alignment: .center) {
                    OldPrice(text: was, size: 17)
                    Spacer(minLength: 8)
                    SaleChip(sale: sale)
                }
            }
        }
    }

    @ViewBuilder private func priceButtons(_ l: Listing) -> some View {
        HStack(spacing: 8) {
            editLink(.price)
            if draft == nil {
                if l.isOwner != true { FavButton(id: l.id, initial: l.isFav, size: 44, fill: T.hot.opacity(0.12)) }
                ShareLink(item: API.shared.url("/l/\(l.id)"), subject: Text(l.title), message: Text("\(l.title) — \(VariantText.price(l.price, unit: l.priceUnit, from: l.variants?.priceFrom == true))")) {
                    RoundIcon(icon: "square.and.arrow.up")
                }
                .accessibilityLabel("Поделиться")
            }
        }
    }

    /// Старая цена (до скидки): выбран размер — его, иначе прежняя цена объявления.
    private func wasText(_ l: Listing) -> String? {
        if let v = l.variants, let size = pick.size, v.items.indices.contains(pick.item),
           let s = v.items[pick.item].sizes.first(where: { $0.v == size }), let w = s.was { return Fmt.price(w, unit: l.priceUnit) }
        return l.price.map { Fmt.price($0, unit: l.priceUnit) }
    }

    private struct DealTag { let text: String; let icon: String }

    // 1.95.0 (вариант «Д» владельца): спокойные серые плашки со значками.
    private func dealTags(_ l: Listing) -> [DealTag] {
        var t: [DealTag] = []
        if l.bargain == true && l.price != nil { t.append(DealTag(text: "Торг уместен", icon: "tag")) }
        if l.delivery == true { t.append(DealTag(text: "Доставка по России", icon: "truck.box")) }
        if l.exchange == true { t.append(DealTag(text: "Возможен обмен", icon: "arrow.triangle.2.circlepath")) }
        return t
    }

    // Кнопки: автору — свои; примеру — подсказка; покупателю — «Своя цена» и «Написать» в ряд (без цены — «Спросить цену»).
    @ViewBuilder private func actions(_ l: Listing) -> some View {
        if l.isOwner == true {
            OwnerActions(l: l) { await load() }
        } else if l.demo == true {
            demoNote
        } else if l.status == "active" {
            let offerable = l.bargain == true && l.price != nil
            HStack(spacing: 8) {
                if offerable {
                    Button { if app.me == nil { app.requireLogin() } else { offer = true } } label: {
                        Label("Своя цена", systemImage: "tag")
                    }
                    .buttonStyle(TButton(kind: .tint, height: 54, full: false))   // по ширине подписи, остальное — «Написать»
                }
                Button { Task { writing = true; await app.openChat(listingId: l.id, draft: wish(l)); writing = false } } label: {
                    HStack(spacing: 8) {
                        if writing { ProgressView().tint(.white) } else { Image(systemName: "message") }
                        Text(l.price == nil && l.variants == nil ? "Спросить цену" : offerable ? "Написать" : "Написать продавцу")
                    }
                }
                .buttonStyle(TButton(kind: .accent, height: 54))
                .disabled(writing)
            }
        }
    }

    // «Общайтесь в чате Торганы» — голубой плиткой со щитом.
    private var note: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "checkmark.shield").font(.system(size: 18)).foregroundStyle(T.accent)
            (Text("Общайтесь в чате Торганы").font(.on(13.5, .bold)).foregroundColor(T.text)
             + Text(" — переписка сохранится, а мы сможем помочь при споре.").font(.on(13.5)).foregroundColor(T.text2))
                .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.accentSoft.opacity(0.6)))
    }

    // MARK: варианты — цвета и размеры (сайт 1.70.0)

    /// Цена в панели: выбран размер — его цена, иначе самая низкая в наличии у цвета, «от …», если цены разные.
    private func priceText(_ l: Listing) -> String {
        guard let v = l.variants else { return Fmt.price(l.status == "sold" ? l.price : (l.sale?.price ?? l.price), unit: l.priceUnit) }   // 1.95.0: со скидкой магазина
        let p = v.price(item: pick.item, size: pick.size)
        return VariantText.price(p.value, unit: l.priceUnit, from: p.from)
    }

    private func variantPicker(_ l: Listing, _ v: ListingVariants) -> some View {
        let vars = Binding(get: { data?.listing.variants ?? v }, set: { data?.listing.variants = $0 })   // в превью подачи data нет
        return VariantPicker(listingId: l.id, owner: draft == nil && l.isOwner == true, variants: vars, pick: $pick) { src in
            if let i = l.photos?.firstIndex(of: src) { withAnimation(.snappy) { page = i } }
        }
    }

    /// Первое сообщение продавцу: «Здравствуйте! Интересует: Бежевый, S. Есть в наличии?» — человек может поправить.
    private func wish(_ l: Listing) -> String? {
        guard let v = l.variants else { return nil }
        let t = pick.text(v)
        return t.isEmpty ? nil : "Здравствуйте! Интересует: \(t). Есть в наличии?"
    }

    /// Пример объявления (сайт 1.67.0): продавца нет — вместо «Написать» подсказка и «Разместить своё».
    private var demoNote: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "info.circle").font(.system(size: 19)).foregroundStyle(T.accent)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Это пример объявления").font(.on(16, .bold)).foregroundStyle(T.text)
                    Text("Так выглядит оформленное объявление на Торгане. Продавца нет — написать ему нельзя.").font(.on(14.5)).foregroundStyle(T.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button { nav.open(path: "/new") } label: { Label("Разместить своё", systemImage: "plus") }
                .buttonStyle(TButton(kind: .accent, height: 52))
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.accentSoft))
    }

    private func statusNote(_ l: Listing) -> some View {
        let text: String = {
            switch l.status {
            case "pending": return "Объявление на проверке у модератора — его пока видите только вы."
            case "scheduled": return "Проверено модератором — опубликуется в выбранное вами время. Пока его видите только вы."
            case "rejected" where l.rejectFinal == true: return "Отклонено модерацией" + ((l.rejectReason ?? "").isEmpty ? "" : ": \(l.rejectReason!)") + ". Исправить нельзя — только удалить."
            case "rejected": return "Нужно исправить" + ((l.rejectReason ?? "").isEmpty ? "" : ": \(l.rejectReason!)")
            case "sold": return "Продано"
            case "archived": return "Снято с публикации"
            default: return "Объявление недоступно"
            }
        }()
        return Label(text, systemImage: "info.circle")
            .font(.on(14, .medium)).foregroundStyle(T.text2)
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.warnSoft))
    }

    private func section<C: View>(_ title: String, edit: Field? = nil, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.on(26, .bold)).foregroundStyle(T.text)
                Spacer(minLength: 0)
                if let edit { editLink(edit) }
            }
            content()
        }
    }

    // Характеристики: раздел › подраздел, первые четыре — плитками 2×2, остальные — строками.
    private func specsBlock(_ l: Listing, _ specs: [Spec]) -> some View {
        let tiles = Array(specs.prefix(4))
        let rest = Array(specs.dropFirst(4))
        let path = [app.config?.category(l.category)?.name, app.config?.subs(l.category).first { $0.id == l.subcategory }?.name].compactMap { $0 }
        return section("Характеристики") {
            if !path.isEmpty { Text(path.joined(separator: " › ")).font(.on(15)).foregroundStyle(T.muted).padding(.top, -6) }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(Array(tiles.enumerated()), id: \.offset) { _, s in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(s.label ?? "").font(.on(14)).foregroundStyle(T.muted).lineLimit(1)
                        Text(s.value ?? "").font(.on(18, .bold)).foregroundStyle(T.text).lineLimit(2).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, minHeight: 82, alignment: .leading)
                    .padding(.horizontal, 16)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.surface))
                }
            }
            if !rest.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(rest.enumerated()), id: \.offset) { _, s in
                        HStack(alignment: .firstTextBaseline) {
                            Text(s.label ?? "").font(.on(16)).foregroundStyle(T.muted)
                            Spacer(minLength: 12)
                            Text(s.value ?? "").font(.on(16, .semibold)).foregroundStyle(T.text).multilineTextAlignment(.trailing)
                        }
                        .padding(.vertical, 15)
                        .overlay(alignment: .bottom) { T.line.frame(height: 1) }
                    }
                }
            }
        }
    }

    // Продавец (решение 26.11, «A1»): серая плашка — аватар с монетой уровня, имя, уровень; под чертой — сделки,
    // скорость ответа, «без жалоб» (только то, что есть). Покупателю — «Все объявления» и колокольчик подписки.
    private func seller(_ s: Seller, own: Bool) -> some View {
        let r = s.rep
        let deals = r?.deals ?? 0
        var facts: [(icon: String, text: String, tint: Color)] = []
        if deals > 0 { facts.append(("checkmark.circle", "\(deals) \(Fmt.plural(deals, "сделка", "сделки", "сделок"))", T.accent)) }
        if let t = r?.replyText { facts.append(("clock", "отвечает \(t)", T.accent)) }
        if deals > 0 && (r?.complaints ?? 0) == 0 { facts.append(("checkmark.shield", "без жалоб", T.good)) }
        return VStack(alignment: .leading, spacing: 0) {
            Button { nav.push(.user(s.id)) } label: {
                HStack(spacing: 12) {
                    Avatar(name: s.name, url: s.avatar, size: 52)
                        .overlay(alignment: .bottomTrailing) {
                            if let lvl = r?.level { LevelCoin(level: lvl, size: 22).background(Circle().fill(T.surface).padding(-2)).offset(x: 3, y: 3) }
                        }
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(s.name).font(.on(17, .heavy)).foregroundStyle(T.text).lineLimit(1)
                            if s.badges?.official == true || s.badges?.shop == true { Verified(size: 16) }
                        }
                        if let name = r?.levelName { Text(name).font(.on(14, .bold)).foregroundStyle(LevelPill.tint(r?.level ?? 0)) }
                    }
                    Spacer(minLength: 4)
                    if draft == nil { Image(systemName: "chevron.right").foregroundStyle(T.muted).font(.system(size: 15, weight: .semibold)) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(draft != nil)
            if !facts.isEmpty {
                T.line.frame(height: 1).padding(.vertical, 12)
                FlowLayout(spacing: 14) {
                    ForEach(Array(facts.enumerated()), id: \.offset) { _, f in
                        HStack(spacing: 5) {
                            Image(systemName: f.icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(f.tint)
                            Text(f.text).font(.on(13.5, .semibold)).foregroundStyle(T.text2)
                        }
                    }
                }
            }
            if draft == nil && !own {
                HStack(spacing: 8) {
                    Button("Все объявления · \(s.activeCount ?? 0)") { nav.push(.user(s.id)) }
                        .buttonStyle(TButton(kind: .line, height: 44))
                    Button { Task { if let r = await app.follow(s.id, !(data?.seller?.following ?? false)) { data?.seller?.following = r.following; if let n = r.followers { data?.seller?.followers = n } } } } label: {
                        RoundIcon(icon: s.following == true ? "bell.fill" : "bell", size: 44, fill: T.accentSoft, tint: T.accent)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(s.following == true ? "Вы подписаны" : "Подписаться")
                }
                .padding(.top, 14)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.surface))
    }

    private var fraud: some View {
        (Text("Мы никогда не просим ").font(.on(15, .bold)).foregroundColor(T.text)
         + Text("переходить в мессенджеры, называть код из СМС или платить по ссылке. Если вас об этом просят — это мошенники.").font(.on(15)).foregroundColor(T.text2))
            .lineSpacing(3)
            .padding(.horizontal, 22).padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.surface))
    }
}

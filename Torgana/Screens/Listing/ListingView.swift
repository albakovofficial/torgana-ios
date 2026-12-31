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
    @State private var toVariants = 0   // «Закончился один вариант» в шторке снятия — прокрутить к выбору размера
    @State private var gallery = false
    /// Фото на весь экран: номер среди фото (видео в галерее — страница 0, если оно есть).
    @State private var photoPage = 0
    /// Кнопки плеера на слайде с видео видны — счётчик «1 из 5» под ними прячем (он стоит на месте ползунка).
    @State private var videoBar = false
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
        .task {
            if data == nil { await load() }
            // снимки CI: «-sheet report|price» — объявление с открытой шторкой жалобы или своей цены
            if let k = UserDefaults.standard.string(forKey: "sheet"), ["report", "price"].contains(k) {
                try? await Task.sleep(for: .milliseconds(700))   // шторка сразу после перехода иногда не открывается
                if k == "report" { report = true } else { offer = true }
            }
        }
        .refreshable { await load() }
        .fullScreenCover(isPresented: $gallery) { if let d = data { Gallery(photos: d.listing.photos ?? [], page: $photoPage) } }
        // Закрыли просмотр на весь экран — галерея на странице встаёт на то фото, которое смотрели.
        .onChange(of: gallery) { _, open in
            if !open, let l = data?.listing { page = photoPage + (videoSlide(l) == nil ? 0 : 1) }
        }
        .sheet(isPresented: $report) { ReportSheet(listingId: id) }
        .sheet(isPresented: $offer) {
            if let l = data?.listing {
                PriceSheet(title: "Ваша цена", hint: "Цена продавца — \(Fmt.price(l.price, unit: l.priceUnit)). Предложение придёт ему в чат.") { sum in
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
                    HStack(spacing: 10) { BackButton(); Spacer(minLength: 0); priceButtons(d.listing) }.padding(.top, 10)
                    blocks(d).padding(.top, 14)
                }
                .padding(.horizontal, 18)
                if buyer(d.listing) { Color.clear.frame(height: 80) }   // место под капсулу «Написать»
                TabBarSpace()
            }
            .background(ListingBackdrop())   // светло-серый фон, чтобы белые карточки читались
            .overlay(alignment: .bottom) {   // 1.110.0 (вариант B): цена · своя цена · «Написать» — над нижним меню
                if buyer(d.listing) { ListingDock(price: d.listing.price == nil && d.listing.variants == nil ? "Цена договорная" : priceText(d.listing, unit: false), unit: d.listing.price == nil && d.listing.variants == nil ? nil : d.listing.priceUnit, note: dockNote(d.listing), offer: offerable(d.listing), writing: writing, onOffer: askOffer, onWrite: { write(d.listing) }).padding(.horizontal, 12).padding(.bottom, 84) }
            }
            .onChange(of: toVariants) { _, _ in
                Task { try? await Task.sleep(for: .milliseconds(350)); withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo("variants", anchor: .center) } }   // после закрытия шторки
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
        // 1.110.0 — вариант B «Витрина» (холст 17.12, утверждено): фото без рамки, цена и название по центру,
        // главное — одной лентой, «Описание» и «Ещё о товаре» — белыми карточками, одна строка про безопасность.
        let specs = l.specs?.filter({ !PartCard.keys.contains($0.key ?? "") }) ?? []
        VStack(alignment: .leading, spacing: 0) {
            photos(l)
            ListingHead(l: l, price: priceText(l), was: l.status == "sold" ? nil : l.sale.flatMap { _ in wasText(l) }, sale: l.status == "sold" ? nil : l.sale,
                        tags: dealTags(l).map { ($0.icon, $0.text) }, place: placeText(l), editPrice: draft.map { d in { d.edit(.price) } })
                .padding(.top, 18)
            if let v = l.variants { variantPicker(l, v).padding(.top, 18).id("variants") }
            if draft == nil, l.status != nil && l.status != "active" { statusNote(l).padding(.top, 16) }
            if draft == nil && !buyer(l) { actions(l).padding(.top, 18) }
            if !specs.isEmpty { SpecRibbon(specs: Array(specs.prefix(3))).padding(.top, 18) }
            if let pc = PartCard(l) { pc.padding(.top, 16) }   // 1.107.0: номер детали и «Подходит» у запчастей
            if let text = l.description, !text.isEmpty { DescCard(text: text, edit: draft.map { d in { d.edit(.text) } }).padding(.top, 14) }
            if specs.count > 3 { MoreSpecs(path: specPath(l), specs: Array(specs.dropFirst(3))).padding(.top, 14) }
            if let w = l.doc?.warning, !w.isEmpty { Text(w).font(.on(14)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4).padding(.top, 12) }
            if let e = l.doc?.entry {   // гиды и гостиницы: номер и ссылка на реестр — в самом объявлении, так велит закон
                VStack(alignment: .leading, spacing: 4) {
                    Text(e.text).font(.on(14)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                    if let u = e.url.flatMap(URL.init(string:)) { Link("Открыть запись в реестре", destination: u).font(.on(14, .semibold)).tint(T.accent) }
                }
                .padding(.horizontal, 4).padding(.top, 12)
            }
            if let s = d.seller { seller(s, own: l.isOwner == true, doc: l.doc?.kind).padding(.top, 14).id("seller") }
            if draft == nil {
                SafetyLine().padding(.top, 16)
                if buyer(l) && app.me != nil {
                    Button { report = true } label: { Label("Пожаловаться на объявление", systemImage: "flag") }
                        .font(.on(13.5, .semibold)).foregroundStyle(T.muted).buttonStyle(.plain)
                        .frame(maxWidth: .infinity).padding(.top, 12)
                }
                if let similar = d.similar, !similar.isEmpty {
                    section("Похожие") { ListingGrid(items: similar) }.padding(.top, 30)
                }
            }
        }
    }

    /// «Изменить» в превью подачи.
    @ViewBuilder private func editLink(_ f: Field) -> some View {
        if let draft {
            Button("Изменить") { draft.edit(f) }.font(.on(15, .semibold)).foregroundStyle(T.accent).buttonStyle(QuietStyle())
        }
    }

    /// Что на первом слайде: видео или — только автору — «видео обрабатывается».
    private enum VideoSlide { case play(URL), note(failed: Bool) }

    /// Видео — первым слайдом (сайт 1.113.0), дальше фото. В черновике подачи видео не показываем.
    /// Пока сервер готовит видео, адреса нет (video == nil): покупателю слайда нет, автору — пометка.
    private func videoSlide(_ l: Listing) -> VideoSlide? {
        guard draft == nil else { return nil }
        if let url = API.shared.media(l.video) { return .play(url) }
        guard l.isOwner == true else { return nil }
        switch l.videoInfo?.state {
        case "processing": return .note(failed: false)
        case "failed": return .note(failed: true)
        default: return nil
        }
    }

    private func photos(_ l: Listing) -> some View {
        let list = l.photos ?? []
        let slide = videoSlide(l)
        let shift = slide == nil ? 0 : 1
        let total = list.count + shift
        // Обложка видео, пока оно не началось: кадр с сервера, а нет его — первое фото.
        let cover = API.shared.media(l.videoInfo?.poster ?? list.first)
        let playerBar: Bool = { if case .play? = slide { return videoBar && page == 0 } else { return false } }()
        return Color.clear
            .aspectRatio(4 / 3, contentMode: .fit)
            .overlay {
                if total == 0 {
                    T.surface.overlay(Image(systemName: "photo").font(.system(size: 40)).foregroundStyle(T.faint))
                        .onTapGesture { draft?.edit(.photos) }
                } else {
                    TabView(selection: $page) {
                        if case .play(let url)? = slide {
                            // .id: адрес сменился (видео обработалось или заменено) — плеер создаётся заново.
                            InlineVideo(url: url, info: l.videoInfo, poster: cover, active: page == 0, labeled: l.demo != true, bar: $videoBar)
                                .id(url).tag(0)
                        } else if case .note(let failed)? = slide {
                            VideoNote(failed: failed).tag(0)
                        }
                        ForEach(Array(list.enumerated()), id: \.offset) { i, p in photoPane(i, p, of: list.count).tag(i + shift) }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .onChange(of: page) { _, _ in Haptic.select() }
                }
            }
            .overlay(alignment: .bottom) { if total > 1 { photoCounter(total, hidden: playerBar) } }
            .overlay(alignment: .topLeading) { if l.demo == true { DemoBadge(big: true) } }
            .overlay(alignment: .topTrailing) {
                if let draft {
                    Button { draft.edit(.photos) } label: {
                        Label("Фото", systemImage: "pencil").font(.on(13, .semibold)).foregroundStyle(T.accent)
                            .padding(.horizontal, 12).frame(height: 32).background(Capsule().fill(T.raised))
                    }
                    .buttonStyle(.plain).padding(12)
                }
            }
            .background(T.surface)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            // Мягкий стиль: фото во вдавленной рамке.
            .padding(7)
            .background(RoundedRectangle(cornerRadius: 32, style: .continuous).fill(T.sunken))
    }

    /// Одно фото галереи. Отдельно от photos(_:) — иначе выражение слишком велико для компилятора.
    private func photoPane(_ i: Int, _ path: String, of count: Int) -> some View {
        Group {
            // Фото целиком (как на сайте): по краям — оно же, размытое, а не обрезка.
            if let img = draft?.images[safe: i] ?? nil {
                FullLocalPhoto(image: img)
            } else {
                FullPhoto(url: API.shared.media(path))
            }
        }
        .clipped()
        .contentShape(Rectangle())
        .onTapGesture { if let draft { draft.edit(.photos) } else { photoPage = i; gallery = true } }
        // VoiceOver: фото — кнопка «Фото 2 из 5», двойное касание открывает на весь экран.
        .accessibilityElement()
        .accessibilityLabel("Фото \(i + 1) из \(count)")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(draft == nil ? "Открыть на весь экран" : "Изменить фото")
    }

    private func photoCounter(_ total: Int, hidden: Bool) -> some View {
        Text("\(page + 1) из \(total)")
            .font(.on(13, .semibold)).monospacedDigit()
            .accessibilityHidden(true)   // номер фото VoiceOver читает у самого фото
            .contentTransition(.numericText())
            .animation(.snappy, value: page)
            .padding(.horizontal, 12).frame(height: 28)
            .foregroundStyle(.white)
            .background(Capsule().fill(Color(hex: 0x1C1B19).opacity(0.58)))
            .padding(.bottom, 12)
            .opacity(hidden ? 0 : 1)
            .animation(.easeOut(duration: 0.2), value: hidden)
    }

    @ViewBuilder private func priceButtons(_ l: Listing) -> some View {
        HStack(spacing: 8) {
            editLink(.price)
            if draft == nil {
                if l.isOwner != true { FavButton(id: l.id, initial: l.isFav, size: 44, shadow: true) }
                ShareButton(url: API.shared.url("/l/\(l.id)"), title: l.title, photo: l.photos?.first) {
                    RoundIcon(icon: "square.and.arrow.up")
                }
                .buttonStyle(.plain)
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

    // Кнопки: автору — свои; примеру — подсказка. Покупателю — плавающая капсула над нижним меню (ListingDock).
    @ViewBuilder private func actions(_ l: Listing) -> some View {
        if l.isOwner == true {
            OwnerActions(l: l, removal: data?.removal ?? ListingResponse(listing: l, seller: nil, similar: nil).removal, showVariants: { toVariants += 1 }) { await load() }
        } else if l.demo == true {
            demoNote
        }
    }

    // MARK: вариант B — кто видит капсулу, текст под ценой, место и раздел
    private func buyer(_ l: Listing) -> Bool { draft == nil && l.isOwner != true && l.demo != true && l.status == "active" }
    private func offerable(_ l: Listing) -> Bool { l.bargain == true && l.price != nil }
    private func dockNote(_ l: Listing) -> String? { offerable(l) ? "торг уместен" : l.delivery == true ? "доставка по России" : nil }
    private func placeText(_ l: Listing) -> String {
        let place = [l.metro?.name.map { "м. \($0)" }, l.city, l.district].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        return [place, Fmt.dayTime(l.createdAt)].filter { !$0.isEmpty }.joined(separator: ", ")
    }
    private func specPath(_ l: Listing) -> String {
        [app.config?.category(l.category)?.name, app.config?.subs(l.category).first { $0.id == l.subcategory }?.name].compactMap { $0 }.joined(separator: ", ").lowercased()
    }
    private func askOffer() { if app.me == nil { app.requireLogin() } else { offer = true } }
    private func write(_ l: Listing) { Task { writing = true; await app.openChat(listingId: l.id, draft: wish(l)); writing = false } }

    // MARK: варианты — цвета и размеры (сайт 1.70.0)

    /// Цена в панели: выбран размер — его цена, иначе самая низкая в наличии у цвета, «от …», если цены разные.
    private func priceText(_ l: Listing, unit: Bool = true) -> String {
        let u = unit ? l.priceUnit : nil   // в капсуле «Написать» единица — отдельной строкой
        guard let v = l.variants else { return Fmt.price(l.status == "sold" ? l.price : (l.sale?.price ?? l.price), unit: u) }   // 1.95.0: со скидкой магазина
        let p = v.price(item: pick.item, size: pick.size)
        return VariantText.price(p.value, unit: u, from: p.from)
    }

    private func variantPicker(_ l: Listing, _ v: ListingVariants) -> some View {
        let vars = Binding(get: { data?.listing.variants ?? v }, set: { data?.listing.variants = $0 })   // в превью подачи data нет
        return VariantPicker(listingId: l.id, owner: draft == nil && l.isOwner == true, variants: vars, pick: $pick) { src in
            if let i = l.photos?.firstIndex(of: src) { withAnimation(.snappy) { page = i + (videoSlide(l) == nil ? 0 : 1) } }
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

    // Продавец (решение 26.11, «A1»): аватар, имя, оценка по отзывам (21.12, вместо уровня); под чертой — сводка
    // отзывов (оценка, сделки, частые метки, «Отзывы о продавце») и скорость ответа. Покупателю — «Все объявления» и подписка.
    private func seller(_ s: Seller, own: Bool, doc: String?) -> some View {
        let r = s.rep
        return VStack(alignment: .leading, spacing: 0) {
            Button { nav.push(.user(s.id)) } label: {
                HStack(spacing: s.style?.frameId == nil ? 12 : 22) {
                    Avatar(name: s.name, url: s.avatar, size: 52, style: s.style).padding(s.style?.frameId == nil ? 0 : 12)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            ShinyName(text: s.name, id: s.style?.nameId, size: 17)
                            if s.badges?.sealed == true { Verified(size: 16) }
                        }
                        RatingLine(rating: r?.rating, size: 14, empty: true)
                    }
                    Spacer(minLength: 4)
                    if draft == nil { Image(systemName: "chevron.right").foregroundStyle(T.muted).font(.system(size: 15, weight: .semibold)) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(draft != nil)
            if s.status != nil || !(doc ?? "").isEmpty { SellerMarks(status: s.status, docs: s.docs, kind: doc).padding(.top, 8) }   // кто продаёт и документ на эту услугу
            if let r, draft == nil {
                T.line.frame(height: 1).padding(.vertical, 14)
                RatingCard(rep: r, onAll: { UserView.reviewsFor = s.id; nav.push(.user(s.id)) })
                if let t = r.replyText {
                    Label("Отвечает \(t)", systemImage: "clock").font(.on(13.5, .semibold)).foregroundStyle(T.text2).padding(.top, 10)
                }
            }
            if draft == nil && !own {
                HStack(spacing: 8) {
                    Button("Все объявления · \(s.activeCount ?? 0)") { nav.push(.user(s.id)) }
                        .buttonStyle(TButton(kind: .soft, height: 44))
                    Button { Task { if let r = await app.follow(s.id, !(data?.seller?.following ?? false)) { data?.seller?.following = r.following; if let n = r.followers { data?.seller?.followers = n } } } } label: {
                        RoundIcon(icon: s.following == true ? "bell.fill" : "bell", size: 44, fill: T.accentSoft, tint: T.accent)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(s.following == true ? "Вы подписаны" : "Подписаться")
                }
                .padding(.top, 14)
            }
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(T.raised))   // 1.110.0: белая карточка на светло-сером фоне
    }

}

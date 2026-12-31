import SwiftUI
import PhotosUI
import AVKit
import QuickLook
import UniformTypeIdentifiers

// Переписка (вариант 1, «мессенджер», выбран владельцем 13 ноября; шапка — решение 27.11): обложка с собеседником,
// уровнем или «печатает…» и объявлением; свои сообщения — фирменный градиент, чужие — серые; предложение цены — компактная карточка;
// внизу «+» — плитки над полем (фото до 10 сразу, видео, файл, своя цена; вариант B), поле и отправка.
// Пока вложение загружается — оно уже в ленте: превью, кольцо загрузки, крестик «отменить». Новые сообщения — раз в 2,5 секунды, пока чат на экране (как сайт).
struct ChatView: View {
    /// guest — аккаунта ещё нет: пишет в поддержку с экрана, где вводят код (28.12); ответ — сюда и на почту.
    enum Kind: Hashable {
        /// ask — вопрос в поддержку: свой чат и номер; без номера — чистый лист (about — к чему приложить). support — общая
        /// лента: сервер до 1.152.0 и удалённый аккаунт.
        case conv(Int), support, ask(Int?, about: String?), guest(email: String, name: String)
        var desk: Bool { if case .conv = self { return false } else { return true } }
        var guest: String? { if case .guest(let email, _) = self { return email } else { return nil } }
    }
    let kind: Kind

    @EnvironmentObject var nav: Nav
    @Environment(\.scenePhase) var phase
    @StateObject var chat: ChatModel
    // Состояние интерфейса: поле ввода, окна, выбор вложений.
    @State var text = ""
    @State var photoItems: [PhotosPickerItem] = []
    @State var offerSheet = false
    @State var counterFor: Offer?
    @State var confirmBlock = false
    @FocusState var focused: Bool
    @State var asksUsed = false
    @State var templates: [String] = []
    @State var meetPlace = ""
    @State var photoPicker = false
    @State var videoPicker = false
    @State var videoItem: PhotosPickerItem?
    @State var fileImporter = false
    @State var attachOpen = false          // плитки «Фото, Видео, Файл, Своя цена» над «+»
    @State var personOpen = false             // карточка собеседника: оценка, отзывы (нажали на имя)
    @State var viewer: PhotoViewer.Start?  // фото из переписки на весь экран
    @State var atBottom = true             // видно самое новое (низ переписки)
    @State var unseen = 0                  // новых пришло, пока читали выше, — число на кнопке «вниз»
    @State var helpOpen = false            // 1.75.0: «Позвать поддержку»
    @State var leaving: LeaveLink?         // 1.76.0: переход по ссылке из переписки — сначала предупреждение
    @ObservedObject var style = StyleStore.shared   // фон чата и цвет своих сообщений
    @State var stickersOpen = false
    @State var effect: DealArt?            // сделка подтверждена — эффект поверх переписки
    @State var hintNow: SupportHint?       // новый вопрос в поддержку: готовый ответ, пока человек пишет
    @State var room: CGFloat = 0           // высота ленты — приветствие поддержки стоит посередине
    @ObservedObject var past = SupportStore.shared   // есть ли прошлые вопросы — кнопка «Архив»

    init(kind: Kind) {
        self.kind = kind
        _chat = StateObject(wrappedValue: ChatModel(kind: kind))
    }

    var body: some View {
        VStack(spacing: 0) {
            chatHeader
            ScrollViewReader { proxy in
                // Переписка «перевёрнута» (как в мессенджерах): начало прокрутки — это низ, самое новое. Поэтому при открытии
                // и закрытии клавиатуры, при новых сообщениях последние всегда остаются над полем ввода — без доводки и прыжков.
                // Каждая строка перевёрнута обратно, порядок строк — от новых к старым.
                ScrollView {
                    // Сообщения подряд от одного человека (в пределах 5 минут) — группа: между ними 2 точки, «хвостик» — у последнего.
                    let all = chat.messages + chat.outbox
                    LazyVStack(spacing: 2) {
                        // Низ переписки виден? (первая строка перевёрнутой ленты — самый низ экрана)
                        // По положению метки, а не по onAppear/onDisappear: в ленивом стеке они срабатывают и при подмене
                        // содержимого (скелетон → сообщения), и кнопка «вниз» оставалась висеть, хотя низ на экране.
                        Color.clear.frame(height: 1).id("bottom")
                            .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).minY > -80 } action: { near in
                                if near != atBottom { atBottom = near }
                                if near { unseen = 0 }
                            }
                        if let p = chat.pending {
                            PendingBubble(upload: p) { chat.cancelUpload() }.padding(.top, 6).flipped().id("pending")
                        }
                        ForEach(Array(all.enumerated()).reversed(), id: \.element.id) { i, m in
                            let first = i == 0 || !Self.joined(all[i - 1], m)
                            let last = i == all.count - 1 || !Self.joined(m, all[i + 1])
                            VStack(spacing: 6) {
                                if i == 0 || !Calendar.current.isDate(date(m), inSameDayAs: date(all[i - 1])) {
                                    Text(Fmt.day(m.createdAt).capitalizedFirst).font(.on(12, .semibold)).foregroundStyle(T.muted).padding(.vertical, 8)
                                }
                                if m.isSys { SysLine(message: m) }
                                else if m.support == true { SupportBubble(message: m) { leaving = LeaveLink(url: $0) } }
                                else { bubble(m, first: first, last: last) }
                                if let r = m.risk, !m.mine { riskCard(r, m) }
                            }
                            .padding(.top, first ? 6 : 0)
                            .transition(.asymmetric(insertion: .move(edge: .top).combined(with: .opacity), removal: .opacity))
                            .flipped().id(m.id)
                        }
                        if chat.messages.isEmpty, chat.outbox.isEmpty, let e = chat.error {
                            LoadFailed(title: "Переписка не загрузилась", error: e) { await chat.poll() }.padding(.top, 40).flipped()
                        } else if chat.messages.isEmpty, chat.error == nil, chat.outbox.isEmpty || chat.convId != nil {
                            Group { if chat.data == nil && chat.convId != nil { SkeletonChat() } else { hint } }.flipped()
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 10)
                }
                .flipped()
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { room = $0 }
                .background { if !kind.desk { ChatWall(id: style.worn.wall) } }
                .scrollDismissesKeyboard(.interactively)
                .simultaneousGesture(TapGesture().onEnded { focused = false; if stickersOpen { withAnimation(.easeOut(duration: 0.2)) { stickersOpen = false } } }) // касание по переписке — убрать клавиатуру
                .onChange(of: chat.messages.last?.id) { _, id in
                    // Читают выше — не дёргать ленту: новое считаем на кнопке «вниз». Своё — всегда вниз.
                    guard let id else { return }
                    if atBottom || chat.messages.last?.mine == true {
                        withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(id, anchor: .top) } // .top перевёрнутого — низ экрана
                    } else { unseen += 1 }
                }
                .overlay(alignment: .bottomTrailing) {
                    if !atBottom {
                        Button {
                            Haptic.tap()
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) { proxy.scrollTo("bottom", anchor: .top) }
                        } label: {
                            Image(systemName: "chevron.down").font(.system(size: 16, weight: .bold)).foregroundStyle(T.text)
                                .frame(width: 42, height: 42)
                                .background(Circle().fill(T.raised))
                                .overlay(alignment: .top) { CountBadge(n: unseen).offset(y: -8) }
                        }
                        .buttonStyle(.plain)
                        .padding(14)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                        .accessibilityLabel(unseen > 0 ? "К новым сообщениям: \(unseen)" : "К последним сообщениям")
                    }
                }
                .animation(.spring(response: 0.3, dampingFraction: 0.8), value: atBottom)
                .onChange(of: chat.outbox.last?.id) { _, id in
                    if let id { withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(id, anchor: .top) } }
                }
                .onChange(of: chat.pending == nil) { _, done in
                    if !done { withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("pending", anchor: .top) } }
                }
                .onChange(of: focused) { _, f in if f { attachOpen = false; stickersOpen = false } }
            }
            .overlay(alignment: .bottomLeading) {
                ZStack(alignment: .bottomLeading) {
                    if attachOpen {
                        Color.black.opacity(0.12).contentShape(Rectangle())
                            .onTapGesture { withAnimation(.spring(duration: 0.25)) { attachOpen = false } }
                            .transition(.opacity)
                    }
                    if attachOpen {
                        attachMenu.padding(10)
                            .transition(.scale(scale: 0.85, anchor: .bottomLeading).combined(with: .opacity))
                    }
                }
            }
            if chat.safety?.help == "wait", chat.safety?.closed == nil { HelpWaitBanner() }
            if let d = chat.deal, let cid = chat.convId { DealBar(deal: d, conversationId: cid, seller: chat.data?.other) { what, body in await chat.dealAction(what, body) } reload: { await chat.reloadDeal() } }
            if case .ask = kind { supportBar }
            if chat.question?.closed != true {
                composer
                    .task(id: chat.data?.conversation?.role ?? "") { await loadTemplates() }
            }
        }
        .background(T.bg.ignoresSafeArea())
        .overlay { if let effect { DealEffect(art: effect) { self.effect = nil }.id(effect).ignoresSafeArea() } }
        .onChange(of: chat.deal?.confirmed) { was, now in celebrate(was: was, now: now) }
        .task { if style.my == nil { await style.load() } }
        .toolbar(.hidden, for: .navigationBar)
        .hidesTabBar()
        .photosPicker(isPresented: $photoPicker, selection: $photoItems, maxSelectionCount: 10, selectionBehavior: .ordered, matching: .images)
        .photosPicker(isPresented: $videoPicker, selection: $videoItem, matching: .videos)
        .onChange(of: videoItem) { _, item in if let item { chat.upload(video: item); videoItem = nil } }
        .onChange(of: photoItems) { _, items in if !items.isEmpty { chat.upload(photos: items); photoItems = [] } }
        .fileImporter(isPresented: $fileImporter, allowedContentTypes: Uploader.fileTypes) { result in
            if case .success(let url) = result { chat.upload(file: url) }
        }
        #if DEBUG
        .onAppear {   // снимки экрана: с плитками «+» (-attach) или с окном «Позвать поддержку» (-helpSheet)
            if UserDefaults.standard.bool(forKey: "attach") { attachOpen = true }
            if UserDefaults.standard.bool(forKey: "helpSheet") { helpOpen = true }
            if UserDefaults.standard.bool(forKey: "stickers") { stickersOpen = true }
        }
        #endif
        .task(id: phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                await chat.poll()
                try? await Task.sleep(nanoseconds: 2_500_000_000)
            }
        }
        .onChange(of: text) { _, t in chat.pingTyping(t); chat.saveDraft(t) }
        .onAppear { if text.isEmpty, let t = chat.takeDraft() { text = t }; if text.isEmpty, kind.desk, let t = ChatDrafts.opening { text = t; ChatDrafts.opening = nil; focused = true } }
        // Открыли переписку — её уведомления в Центре уведомлений прочитаны.
        .task { if case .conv(let id) = kind { await PushManager.clearDelivered(path: "/messages/\(id)") } }
        .sheet(isPresented: $offerSheet) {
            PriceSheet(title: "Ваша цена", hint: chat.data?.listing?.price.map { "Сейчас — \(Fmt.price($0))" } ?? "") { price in await chat.makeOffer(price) }
        }
        .sheet(item: $counterFor) { o in
            PriceSheet(title: "Своя цена", hint: "Покупатель предложил \(Fmt.price(o.price))") { price in await chat.act(o, "counter", price: price) }
        }
        .sheet(isPresented: $personOpen) {
            if let o = chat.data?.other {
                ChatPersonSheet(person: o, buyer: chat.data?.conversation?.role != "seller", openProfile: { personOpen = false; nav.push(.user(o.id)) },
                             openReviews: { personOpen = false; UserView.reviewsFor = o.id; nav.push(.user(o.id)) })
            }
        }
        .fullScreenCover(item: $viewer) { PhotoViewer(start: $0) }
        .sheet(isPresented: $helpOpen) {
            HelpSheet(name: chat.data?.other?.name ?? "Собеседник") { await chat.callHelp() }
        }
        .sheet(item: $leaving) { LeaveSiteSheet(url: $0.url) }
        .sheet(isPresented: $confirmBlock) {
            if let o = chat.data?.other { BlockSheet(name: o.name, avatar: o.avatar, blocked: chat.data?.block == "me") { await chat.toggleBlock() } }
        }
    }

    @ViewBuilder var hint: some View {
        if case .ask(let id, _) = kind {
            if id == nil, chat.askID == nil { SupportStart(writing: !text.isEmpty).frame(minHeight: max(0, room - 24)) } else { SkeletonChat() }
        } else if kind.desk { SupportHello(guest: kind.guest != nil) { text = $0; focused = true } } else {
            Text("Начните переписку — продавец получит уведомление.")
                .font(.on(14)).foregroundStyle(T.muted).multilineTextAlignment(.center).padding(30)
        }
    }

    /// Сделку подтвердили обе стороны — эффект один раз: сразу или когда вторая сторона откроет переписку.
    /// Старые сделки (больше трёх дней) не поздравляем.
    func celebrate(was: Bool?, now: Bool?) {
        let fresh = Date().timeIntervalSince1970 * 1000 - (chat.deal?.doneAt ?? 0) < 3 * 86_400_000
        guard now == true, was == false || fresh, let id = chat.convId, DealFx.first(id) else { return }
        effect = DealArt(rawValue: chat.deal?.fx ?? "") ?? .confetti
        Haptic.success()
        Task { await style.load() }   // награды за сделку
    }

    func date(_ m: Message) -> Date { Date(timeIntervalSince1970: (m.createdAt ?? 0) / 1000) }

    /// Два сообщения подряд — одна группа: один автор, один день, не больше 5 минут, не предложения цены,
    /// не строки системы и не сообщения поддержки.
    static func joined(_ a: Message, _ b: Message) -> Bool {
        a.mine == b.mine && a.kind != "offer" && b.kind != "offer" && !a.isSys && !b.isSys && a.support != true && b.support != true
            && abs((b.createdAt ?? 0) - (a.createdAt ?? 0)) < 5 * 60_000
            && Calendar.current.isDate(Date(timeIntervalSince1970: (a.createdAt ?? 0) / 1000), inSameDayAs: Date(timeIntervalSince1970: (b.createdAt ?? 0) / 1000))
    }

    /// Предупреждение под сообщением собеседника; «Позвать поддержку» — только под последним и пока не позвали.
    func riskCard(_ r: MessageRisk, _ m: Message) -> some View {
        let help = m.id == chat.lastRiskId && chat.safety?.closed == nil && chat.safety?.help == nil
        return RiskCard(risk: r, onHelp: help ? { openHelp() } : nil)
    }

    /// «Позвать поддержку»: уже позвали — просто сказать об этом.
    func openHelp() {
        switch chat.safety?.help {
        case "in": AppState.shared.show("Поддержка уже в чате")
        case "wait": AppState.shared.show("Поддержка уже позвана — скоро подключится")
        default: helpOpen = true
        }
    }

    /// Все фото переписки — листать на весь экран.
    func openPhoto(_ path: String) {
        let photos = chat.messages.compactMap(\.photo)
        viewer = PhotoViewer.Start(photos: photos, page: photos.firstIndex(of: path) ?? 0)
    }

    // MARK: шапка (решение 27.11, «1+5 · аватар справа»): обложка, как у внутренних страниц — «‹», имя (нажатие —
    // карточка собеседника), под ним оценка по отзывам или «печатает…», «ещё», аватар справа; ниже — карточка объявления.
    var chatHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                BackButton()
                if case .ask = kind { supportHeader } else if kind.desk {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text("Поддержка Торганы").font(.on(19, .heavy)).foregroundStyle(T.text).lineLimit(1)
                            Verified(size: 17)
                        }
                        Text(kind.guest.map { "Ответим здесь и на \($0)" } ?? "Отвечают люди, а не боты").font(.on(13.5)).foregroundStyle(T.text2).lineLimit(1).truncationMode(.middle)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image("SupportAvatar").resizable().frame(width: 44, height: 44)
                } else {
                    let o = chat.data?.other
                    Button { if o != nil { personOpen = true } } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 4) {
                                ShinyName(text: o?.name ?? "Переписка", id: o?.style?.nameId, size: 19)
                                if o?.badges?.official == true || o?.badges?.tm != nil { Verified(size: 17) }
                            }
                            if chat.typing {
                                TypingLabel()
                            } else if let h = chat.safety?.help {
                                HelpPill(state: h)
                            } else if let r = o?.rep?.rating, r.n > 0 {
                                RatingLine(rating: r)   // 21.12: оценка по отзывам вместо уровня
                            } else {
                                Text(chat.data?.conversation?.shop.map { "Чат магазина «\($0.name)» · покупатель" } ?? (chat.data?.conversation?.role == "seller" ? "Покупатель" : "Продавец"))
                                    .font(.on(13.5)).foregroundStyle(T.text2).lineLimit(1)
                            }
                        }
                        .animation(.easeOut(duration: 0.15), value: chat.typing)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Отзывы и сделки собеседника")
                    if let o, chat.convId != nil {
                        Menu {
                            Button { nav.push(.user(o.id)) } label: { Label("Профиль собеседника", systemImage: "person") }
                            if let l = chat.data?.listing { Button { nav.push(.listing(l.id)) } label: { Label("Объявление", systemImage: "doc.text") } }
                            if chat.safety?.help == nil, chat.safety?.closed == nil {
                                Button { openHelp() } label: { Label("Позвать поддержку", systemImage: "checkmark.shield") }
                            }
                            Button(role: chat.data?.block == "me" ? nil : .destructive) { confirmBlock = true } label: {
                                Label(chat.data?.block == "me" ? "Разблокировать" : "Заблокировать", systemImage: "hand.raised")
                            }
                        } label: {
                            Image(systemName: "ellipsis").font(.system(size: 18, weight: .semibold)).foregroundStyle(T.text).frame(width: 40, height: 40).contentShape(Rectangle())
                        }
                        .accessibilityLabel("Ещё")
                        Button { nav.push(.user(o.id)) } label: { Avatar(name: o.name, url: o.avatar, size: 44, style: o.style).padding(o.style?.frameId == nil ? 0 : 9) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Профиль: \(o.name)")
                    }
                }
            }
            if let l = chat.data?.listing { listingCard(l) }
            if let a = chat.question?.about { SupportAboutCard(about: a) { if let u = a.url, !u.isEmpty { nav.open(path: u) } } }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.cover))
        .padding(.horizontal, 8).padding(.top, 4).padding(.bottom, 4)
    }

    /// Объявление в шапке: фото 44, название, цена (или «договорились», «продано»), стрелка.
    func listingCard(_ l: ChatListing) -> some View {
        let agreed = chat.offers.last { $0.status == "accepted" }
        let sub: String = {
            switch l.status {
            case "sold": return "Продано"
            case "deleted": return "Объявление удалено"
            case "archived": return "Снято с публикации"
            default: return agreed.map { "\(Fmt.price($0.price)) · договорились" } ?? Fmt.price(l.price, unit: l.priceUnit)
            }
        }()
        return Button { if l.status != "deleted" { nav.push(.listing(l.id)) } } label: {
            HStack(spacing: 12) {
                RemoteImage(url: API.shared.media(l.photo)).frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(l.title).font(.on(15, .semibold)).foregroundStyle(T.text).lineLimit(1)
                    Text(sub).font(.on(14, .bold)).foregroundStyle(l.status == "active" || l.status == nil ? T.text : T.muted).lineLimit(1)
                }
                Spacer(minLength: 0)
                if l.status != "deleted" { Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(T.faint) }
            }
            .padding(8).padding(.trailing, 6)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.raised))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Быстрые вопросы покупателя — под это объявление (как buyerAsks сайта): торг — если разрешён, доставка — если отправляет.
    var asks: [String] {
        // 1.1: продавцу (и сотруднику магазина) — его шаблоны ответов, пока поле пустое
        if chat.data?.conversation?.role == "seller" { return text.isEmpty ? templates : [] }
        guard let l = chat.data?.listing, chat.data?.conversation?.role == "buyer", l.status == "active", !asksUsed, text.isEmpty else { return [] }
        // «Ещё актуально?» — только в начале; уже заданные вопросы не повторяем, а когда дошло до сделки — вопросов нет.
        if chat.deal?.ready == true || chat.deal?.confirmed == true { return [] }
        let said = (chat.messages + chat.outbox).filter(\.mine).compactMap(\.body)
        let all = (said.isEmpty ? ["Здравствуйте! Ещё актуально?"] : []) + ["Где и когда можно посмотреть?"]
            + (l.price != nil && l.bargain == true ? ["Торг возможен?"] : [])
            + (l.delivery == true ? ["Отправите по России?"] : [])
            + ["Пришлёте ещё фото?"]
        return all.filter { !said.contains($0) }
    }

    var showMeet: Bool { chat.data?.conversation?.role == "seller" && text.isEmpty && !meetPlace.isEmpty }

    /// Шаблоны ответов: свои или, у сотрудника, шаблоны магазина (только вставить).
    func loadTemplates() async {
        guard chat.data?.conversation?.role == "seller", templates.isEmpty else { return }
        let shop = chat.data?.conversation?.shop.map { ["shop": String($0.id)] } ?? [:]
        if let r: ReplyList = try? await API.shared.get("/api/my/replies", query: shop) { templates = r.items; meetPlace = r.place ?? "" }
    }
}

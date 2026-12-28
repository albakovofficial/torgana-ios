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
        case conv(Int), support, guest(email: String, name: String)
        var desk: Bool { if case .conv = self { return false } else { return true } }
        var guest: String? { if case .guest(let email, _) = self { return email } else { return nil } }
    }
    let kind: Kind

    @EnvironmentObject private var nav: Nav
    @Environment(\.scenePhase) private var phase
    @StateObject private var chat: ChatModel
    // Состояние интерфейса: поле ввода, окна, выбор вложений.
    @State private var text = ""
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var offerSheet = false
    @State private var counterFor: Offer?
    @State private var confirmBlock = false
    @FocusState private var focused: Bool
    @State private var asksUsed = false
    @State private var templates: [String] = []
    @State private var meetPlace = ""
    @State private var photoPicker = false
    @State private var videoPicker = false
    @State private var videoItem: PhotosPickerItem?
    @State private var fileImporter = false
    @State private var attachOpen = false          // плитки «Фото, Видео, Файл, Своя цена» над «+»
    @State private var personOpen = false             // карточка собеседника: оценка, отзывы (нажали на имя)
    @State private var viewer: PhotoViewer.Start?  // фото из переписки на весь экран
    @State private var atBottom = true             // видно самое новое (низ переписки)
    @State private var unseen = 0                  // новых пришло, пока читали выше, — число на кнопке «вниз»
    @State private var helpOpen = false            // 1.75.0: «Позвать поддержку»
    @State private var leaving: LeaveLink?         // 1.76.0: переход по ссылке из переписки — сначала предупреждение
    @ObservedObject private var style = StyleStore.shared   // фон чата и цвет своих сообщений
    @State private var stickersOpen = false
    @State private var effect: DealArt?            // сделка подтверждена — эффект поверх переписки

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
                        } else if chat.messages.isEmpty && chat.error == nil {
                            Group { if chat.data == nil && chat.convId != nil { SkeletonChat() } else { hint } }.flipped()
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 10)
                }
                .flipped()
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
            composer
                .task(id: chat.data?.conversation?.role ?? "") { await loadTemplates() }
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
        .onAppear { if text.isEmpty, let t = chat.takeDraft() { text = t } }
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

    private var hint: some View {
        Text(kind.desk ? "Напишите, что случилось, — модератор ответит здесь же.\(kind.guest == nil && AppState.shared.me?.deactivatedAt == nil ? " Можно приложить снимок экрана." : " Пароль и коды из писем не сообщайте — мы их не спрашиваем.")" : "Начните переписку — продавец получит уведомление.")
            .font(.on(14)).foregroundStyle(T.muted).multilineTextAlignment(.center).padding(30)
    }

    /// Сделку подтвердили обе стороны — эффект один раз: сразу или когда вторая сторона откроет переписку.
    /// Старые сделки (больше трёх дней) не поздравляем.
    private func celebrate(was: Bool?, now: Bool?) {
        let fresh = Date().timeIntervalSince1970 * 1000 - (chat.deal?.doneAt ?? 0) < 3 * 86_400_000
        guard now == true, was == false || fresh, let id = chat.convId, DealFx.first(id) else { return }
        effect = DealArt(rawValue: chat.deal?.fx ?? "") ?? .confetti
        Haptic.success()
        Task { await style.load() }   // награды за сделку
    }

    private func date(_ m: Message) -> Date { Date(timeIntervalSince1970: (m.createdAt ?? 0) / 1000) }

    /// Два сообщения подряд — одна группа: один автор, один день, не больше 5 минут, не предложения цены,
    /// не строки системы и не сообщения поддержки.
    private static func joined(_ a: Message, _ b: Message) -> Bool {
        a.mine == b.mine && a.kind != "offer" && b.kind != "offer" && !a.isSys && !b.isSys && a.support != true && b.support != true
            && abs((b.createdAt ?? 0) - (a.createdAt ?? 0)) < 5 * 60_000
            && Calendar.current.isDate(Date(timeIntervalSince1970: (a.createdAt ?? 0) / 1000), inSameDayAs: Date(timeIntervalSince1970: (b.createdAt ?? 0) / 1000))
    }

    /// Предупреждение под сообщением собеседника; «Позвать поддержку» — только под последним и пока не позвали.
    private func riskCard(_ r: MessageRisk, _ m: Message) -> some View {
        let help = m.id == chat.lastRiskId && chat.safety?.closed == nil && chat.safety?.help == nil
        return RiskCard(risk: r, onHelp: help ? { openHelp() } : nil)
    }

    /// «Позвать поддержку»: уже позвали — просто сказать об этом.
    private func openHelp() {
        switch chat.safety?.help {
        case "in": AppState.shared.show("Поддержка уже в чате")
        case "wait": AppState.shared.show("Поддержка уже позвана — скоро подключится")
        default: helpOpen = true
        }
    }

    /// Все фото переписки — листать на весь экран.
    private func openPhoto(_ path: String) {
        let photos = chat.messages.compactMap(\.photo)
        viewer = PhotoViewer.Start(photos: photos, page: photos.firstIndex(of: path) ?? 0)
    }

    // MARK: шапка (решение 27.11, «1+5 · аватар справа»): обложка, как у внутренних страниц — «‹», имя (нажатие —
    // карточка собеседника), под ним оценка по отзывам или «печатает…», «ещё», аватар справа; ниже — карточка объявления.
    private var chatHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                BackButton()
                if kind.desk {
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
                            Image(systemName: "ellipsis").font(.system(size: 18, weight: .semibold)).foregroundStyle(T.text).frame(width: 40, height: 40)
                        }
                        .accessibilityLabel("Ещё")
                        Button { nav.push(.user(o.id)) } label: { Avatar(name: o.name, url: o.avatar, size: 44, style: o.style).padding(o.style?.frameId == nil ? 0 : 9) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Профиль: \(o.name)")
                    }
                }
            }
            if let l = chat.data?.listing { listingCard(l) }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.cover))
        .padding(.horizontal, 8).padding(.top, 4).padding(.bottom, 4)
    }

    /// Объявление в шапке: фото 44, название, цена (или «договорились», «продано»), стрелка.
    private func listingCard(_ l: ChatListing) -> some View {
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

    // MARK: пузырь: свои — фирменный градиент, белый текст, угол 6 внизу справа; чужие — серые, угол 6 внизу слева; 16/400
    @ViewBuilder private func bubble(_ m: Message, first: Bool = true, last: Bool = true) -> some View {
        if m.kind == "offer", let oid = m.offerId, let o = chat.offers.first(where: { $0.id == oid }) {
            OfferCard(offer: o, mine: m.mine, role: chat.data?.conversation?.staff == true ? "staff" : chat.data?.conversation?.role ?? "") { action in
                if action == "counter" { counterFor = o } else { Task { await chat.act(o, action) } }
            }
            .frame(maxWidth: .infinity, alignment: m.mine ? .trailing : .leading)
        } else {
            VStack(alignment: .trailing, spacing: 4) {
                // Время — сбоку от пузыря, на уровне нижней строки (владелец 18.12): у своих слева, у чужих справа.
                HStack(alignment: .bottom, spacing: 6) {
                    if m.mine { Spacer(minLength: 8); stamp(m) }
                    message(m, first: first, last: last)
                    .contentShape(bubbleShape(m.mine, first: first, last: last))
                    .onTapGesture { if m.sendState == .failed { chat.retry(m) } }
                    // Своё превью меню: переписка перевёрнута, а снимок пузыря по умолчанию вышел бы вверх ногами.
                    .contextMenu {
                        if m.sendState == .failed {
                            Button { chat.retry(m) } label: { Label("Отправить ещё раз", systemImage: "arrow.clockwise") }
                            Button(role: .destructive) { chat.discard(m) } label: { Label("Удалить", systemImage: "trash") }
                        } else if m.sendState == .waiting {
                            Button(role: .destructive) { chat.discard(m) } label: { Label("Не отправлять", systemImage: "xmark") }
                        } else if m.sendState == nil {
                            if !kind.desk { Button { chat.editing = nil; chat.replyTo = m; focused = true } label: { Label("Ответить", systemImage: "arrowshape.turn.up.left") } }
                            if chat.canEdit(m) { Button { startEdit(m) } label: { Label("Изменить", systemImage: "pencil") } }
                        }
                        if let b = m.body, !b.isEmpty { Button { UIPasteboard.general.string = b; Haptic.tap() } label: { Label("Копировать", systemImage: "doc.on.doc") } }
                    } preview: {
                        message(m, first: true, last: true).frame(maxWidth: 320)
                    }
                    .modifier(SwipeToReply(enabled: !kind.desk && m.sendState == nil) { chat.replyTo = m; focused = true })
                    if !m.mine { stamp(m); Spacer(minLength: 20) }
                }
                if m.sendState == .failed {
                    Label("Не отправлено · нажмите, чтобы повторить", systemImage: "exclamationmark.circle.fill")
                        .font(.on(12, .semibold)).foregroundStyle(T.danger).labelStyle(TightLabel())
                }
            }
        }
    }

    /// Время рядом с пузырём: «изм.» у поправленного; у своих — часы (отправляется), знак ошибки или галочки.
    private func stamp(_ m: Message) -> some View {
        HStack(spacing: 4) {
            Text((m.editedAt != nil ? "изм. · " : "") + Fmt.time(m.createdAt)).font(.on(11)).monospacedDigit().foregroundStyle(T.muted)
                .accessibilityLabel((m.editedAt != nil ? "изменено, " : "") + Fmt.time(m.createdAt))
            if m.sendState == .sending || m.sendState == .waiting {
                Image(systemName: "clock").font(.system(size: 10, weight: .semibold)).foregroundStyle(T.muted)
                    .accessibilityLabel(m.sendState == .waiting ? "Ждёт сети" : "Отправляется")
            } else if m.sendState == .failed {
                Image(systemName: "exclamationmark.circle.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(T.danger)
                    .accessibilityLabel("Не отправлено")
            } else if m.mine && !kind.desk {
                Ticks(read: m.id <= chat.readUpTo)
            }
        }
        .lineLimit(1).fixedSize().layoutPriority(1)
        .padding(.bottom, 5)
    }

    /// Стикер — без пузыря; остальное — пузырём.
    @ViewBuilder private func message(_ m: Message, first: Bool, last: Bool) -> some View {
        if let s = m.sticker, Stickers.text[s] != nil { StickerView(id: s).opacity(m.sendState == .failed ? 0.6 : 1) } else { bubbleBody(m, first: first, last: last) }
    }

    private func bubbleBody(_ m: Message, first: Bool, last: Bool) -> some View {
        BubbleStack(lastTrailing: m.by != nil) {
            if let r = m.reply {
                HStack(spacing: 8) {
                    Capsule().fill(m.mine ? Color.white.opacity(0.85) : T.accent).frame(width: 3)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(r.mine == true ? "Вы" : (chat.data?.other?.name ?? "Собеседник")).font(.on(12, .semibold)).foregroundStyle(m.mine ? .white : T.accent)
                        Text(!(r.body ?? "").isEmpty ? r.body! : r.video == true ? "Видео" : r.file == true ? "Файл" : "Фото").font(.on(13)).foregroundStyle(m.mine ? Color.white.opacity(0.85) : T.text2).lineLimit(2)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if let w = m.work { WorkChip(work: w, mine: m.mine) }
            if let p = m.photo, let u = API.shared.media(p) {
                RemoteImage(url: u).frame(width: 220, height: 220).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .onTapGesture { openPhoto(p) }
                    .accessibilityLabel("Фото, открыть")
                    .accessibilityAddTraits(.isButton)
            }
            if let v = m.video, let u = API.shared.media(v) { VideoBubble(url: u) }
            if let f = m.file { FileBubble(file: f, mine: m.mine) }
            if m.auto == true {   // 1.1: автоответ магазина
                Label("Автоответ", systemImage: "bolt.fill").font(.on(11.5, .semibold)).foregroundStyle(m.mine ? Color.white.opacity(0.85) : T.muted)
            }
            if let b = m.body, !b.isEmpty {
                MessageText(text: b, links: m.links, mine: m.mine) { leaving = LeaveLink(url: $0) }
            }
            if let by = m.by {   // 1.1: кто из сотрудников ответил — видно только магазину
                Label("Ответ: \(by) · видно только магазину", systemImage: "person.2.fill").font(.on(11)).foregroundStyle(Color.white.opacity(0.8))
            }
        }
        .padding(.horizontal, 13).padding(.vertical, 9)
        .background(bubbleShape(m.mine, first: first, last: last).fill(m.mine ? MsgColor.fill(kind.desk ? "" : style.worn.msg) : AnyShapeStyle(T.raisedSm)))
        .opacity(m.sendState == .failed ? 0.75 : 1)
    }

    /// Пузырь: со стороны автора внутри группы углы меньше (8), у последнего — «хвостик» 6 внизу (как в Telegram).
    private func bubbleShape(_ mine: Bool, first: Bool = true, last: Bool = true) -> UnevenRoundedRectangle {
        let top: CGFloat = first ? 20 : 8, bottom: CGFloat = last ? 6 : 8
        return UnevenRoundedRectangle(topLeadingRadius: mine ? 20 : top, bottomLeadingRadius: mine ? 20 : bottom,
                                      bottomTrailingRadius: mine ? bottom : 20, topTrailingRadius: mine ? top : 20, style: .continuous)
    }

    /// Быстрые вопросы покупателя — под это объявление (как buyerAsks сайта): торг — если разрешён, доставка — если отправляет.
    private var asks: [String] {
        // 1.1: продавцу (и сотруднику магазина) — его шаблоны ответов, пока поле пустое
        if chat.data?.conversation?.role == "seller" { return text.isEmpty ? templates : [] }
        if kind.guest != nil { return text.isEmpty && chat.messages.isEmpty ? ["Не приходит код", "Ошибка в почте", "Не могу войти"] : [] }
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

    private var showMeet: Bool { chat.data?.conversation?.role == "seller" && text.isEmpty && !meetPlace.isEmpty }

    /// Шаблоны ответов: свои или, у сотрудника, шаблоны магазина (только вставить).
    private func loadTemplates() async {
        guard chat.data?.conversation?.role == "seller", templates.isEmpty else { return }
        let shop = chat.data?.conversation?.shop.map { ["shop": String($0.id)] } ?? [:]
        if let r: ReplyList = try? await API.shared.get("/api/my/replies", query: shop) { templates = r.items; meetPlace = r.place ?? "" }
    }

    // MARK: поле ввода (.chat-form): ₽ 44 (предложить цену), фото 48, поле со скруглением 24, отправка 48
    private var composer: some View {
        VStack(spacing: 0) {
            if let closed = chat.safety?.closed {
                ChatClosedBar(text: closed)
            } else if chat.data?.block != nil {
                Label(chat.data?.block == "me" ? "Вы заблокировали собеседника" : "Собеседник ограничил сообщения от вас", systemImage: "hand.raised.fill")
                    .font(.on(14, .medium)).foregroundStyle(T.danger)
                    .frame(maxWidth: .infinity).padding(14).background(T.surface)
            } else {
                if !asks.isEmpty || showMeet {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            if showMeet {
                                // Место встречи продавца — первой кнопкой (как на сайте, messages.js meetText).
                                Button { text = "Встретиться можно здесь: \(meetPlace)"; focused = true } label: {
                                    Label("Место встречи", systemImage: "mappin.and.ellipse").font(.on(13, .semibold)).foregroundStyle(T.accent)
                                        .padding(.horizontal, 12).frame(height: 34)
                                        .background(Capsule().fill(T.accentSoft))
                                }
                                .buttonStyle(.plain)
                            }
                            ForEach(asks, id: \.self) { t in
                                Button { text = t; asksUsed = true; focused = true } label: {
                                    Text(t).font(.on(13, .semibold)).foregroundStyle(T.accent)
                                        .padding(.horizontal, 12).frame(height: 34)
                                        .background(Capsule().fill(T.accentSoft))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 14)
                    }
                    .padding(.top, 10)
                    .overlay(alignment: .top) { T.line.frame(height: 1) }
                }
                if let e = chat.editing {
                    HStack(spacing: 10) {
                        Image(systemName: "pencil").font(.system(size: 15, weight: .semibold)).foregroundStyle(T.accent)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Изменение сообщения").font(.on(12, .semibold)).foregroundStyle(T.accent)
                            Text(e.body ?? "").font(.on(13)).foregroundStyle(T.text2).lineLimit(1)
                        }
                        Spacer()
                        Button { chat.editing = nil; text = "" } label: { Image(systemName: "xmark").foregroundStyle(T.muted) }.buttonStyle(.plain)
                            .accessibilityLabel("Отменить изменение")
                    }
                    .padding(.horizontal, 16).padding(.top, 10)
                } else if let r = chat.replyTo {
                    HStack(spacing: 10) {
                        Image(systemName: "arrowshape.turn.up.left.fill").foregroundStyle(T.accent)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(r.mine ? "Ответ себе" : "Ответ \(chat.data?.other?.name ?? "")").font(.on(12, .semibold)).foregroundStyle(T.accent)
                            Text(!(r.body ?? "").isEmpty ? r.body! : r.video != nil ? "Видео" : r.file.map { "📎 " + $0.name } ?? "Фото").font(.on(13)).foregroundStyle(T.text2).lineLimit(1)
                        }
                        Spacer()
                        Button { chat.replyTo = nil } label: { Image(systemName: "xmark").foregroundStyle(T.muted) }.buttonStyle(.plain)
                            .accessibilityLabel("Не отвечать")
                    }
                    .padding(.horizontal, 16).padding(.top, 10)
                } else if let w = chat.work { WorkDraftBar(title: w.title) { chat.work = nil } }
                HStack(alignment: .bottom, spacing: 8) {
                    if kind.guest == nil, AppState.shared.me?.deactivatedAt == nil { Button {   // без аккаунта и с удалённым — только текст
                        focused = false
                        withAnimation(.spring(duration: 0.25)) { attachOpen.toggle() }
                    } label: {
                        Image(systemName: "plus").font(.system(size: 22, weight: attachOpen ? .semibold : .regular))
                            .foregroundStyle(attachOpen ? T.accent : T.muted)
                            .rotationEffect(.degrees(attachOpen ? 45 : 0))
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .disabled(chat.pending != nil || chat.editing != nil)
                    .opacity(chat.pending != nil || chat.editing != nil ? 0.4 : 1)
                    .accessibilityLabel(attachOpen ? "Закрыть" : "Фото, видео, файл") }
                    TextField("Сообщение", text: $text, axis: .vertical)
                        .font(.on(16))
                        .lineLimit(1...5)
                        .focused($focused)
                        .padding(.leading, 16).padding(.trailing, kind.desk ? 16 : 46).padding(.vertical, 11)
                        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.sunken))
                        .overlay(alignment: .bottomTrailing) {
                            if !kind.desk, chat.editing == nil, style.my != nil {
                                Button { focused = false; attachOpen = false; Haptic.select(); withAnimation(.spring(duration: 0.28)) { stickersOpen.toggle() } } label: {
                                    Image(systemName: "face.smiling").font(.system(size: 20, weight: .medium)).foregroundStyle(stickersOpen ? T.accent : T.muted).frame(width: 40, height: 40)
                                        .background(Circle().fill(T.accentSoft).opacity(stickersOpen ? 1 : 0))
                                }
                                .buttonStyle(.plain).padding(2).accessibilityLabel(stickersOpen ? "Закрыть стикеры" : "Стикеры")
                            }
                        }
                    Button { send() } label: {
                        Image(systemName: chat.editing != nil ? "checkmark" : "arrow.up").font(.system(size: 18, weight: .bold)).foregroundStyle(.white)
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(T.accentRaised))
                            .opacity(canSend ? 1 : 0.4)
                            .scaleEffect(canSend ? 1 : 0.9)
                            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: canSend)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSend)
                    .accessibilityLabel(chat.editing != nil ? "Сохранить" : "Отправить")
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
                if stickersOpen, style.my != nil {
                    StickerPanel { s in chat.enqueue(Stickers.text[s] ?? "", sticker: s) }.transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .background(T.bg)
    }

    // MARK: плитки над «+» (вариант B): значок с градиентом, название, подсказка
    private var attachMenu: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            attachTile("photo.on.rectangle.angled", [0x3654D6, 0x2A47C9], "Фото", "до 10 сразу") { photoPicker = true }
            attachTile("video.fill", [0x7B7FF0, 0x5B3DF5], "Видео", "до минуты, покажите товар в деле") { videoPicker = true }
            attachTile("doc.fill", [0x5BA7E6, 0x2D78C4], "Файл", "PDF, Word, Excel, ZIP до 10 МБ") { fileImporter = true }
            if chat.canOffer { attachTile("tag.fill", [0xF6C453, 0xE08A1E], "Своя цена", "продавец ответит в чате") { offerSheet = true } }
        }
        .padding(10)
        .frame(width: 300)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(T.raised))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(T.line))
        .shadow(color: Color(hex: 0x141E50).opacity(0.22), radius: 25, y: 16)
    }

    private func attachTile(_ icon: String, _ colors: [UInt32], _ title: String, _ hint: String, _ action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.spring(duration: 0.2)) { attachOpen = false }
            action()
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(LinearGradient(colors: colors.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)))
                Text(title).font(.on(15, .bold)).foregroundStyle(T.text)
                Text(hint).font(.on(12)).foregroundStyle(T.muted).lineSpacing(1).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 116, alignment: .topLeading)
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.sunken))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var canSend: Bool { !chat.sending && chat.pending == nil && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Отправить: новое — сразу в ленту (ChatModel.enqueue), правка — после ответа сервера.
    private func send() {
        let t = text
        if chat.editing != nil { Task { if await chat.saveEdit(t) { text = "" } } }
        else if chat.enqueue(t) { text = "" }
    }

    private func startEdit(_ m: Message) {
        chat.replyTo = nil
        chat.editing = m
        text = m.body ?? ""
        focused = true
    }
}

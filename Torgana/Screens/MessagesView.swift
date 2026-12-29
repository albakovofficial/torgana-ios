import SwiftUI

// Сообщения (вариант A, «мессенджер», выбран владельцем 13 ноября): на всю ширину, поиск по перепискам,
// фильтры «Все / Новые / Покупаю / Продаю» (1.100.0 — одна полоса на всю ширину, как на сайте), поддержка закреплена первой, строки с фото товара и аватаркой.
struct MessagesView: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @State private var items: [ConvItem] = []
    @State private var support: SupportSummary?   // строка поддержки: последнее сообщение, время, непрочитанные
    @State private var loading = true
    @State private var error: String?
    @State private var query = ""
    @State private var filter = Filter.all
    @State private var swiped: Int?          // строка, у которой открыта «Удалить»
    @State private var swipeLock = Date.distantPast   // до этого времени нажатие на строку — конец свайпа, а не переход
    @State private var deleting: ConvItem?

    enum Filter: String, CaseIterable { case all, unread, buy, sell }

    var body: some View {
        TabScroll(tab: .messages) {
            LazyVStack(alignment: .leading, spacing: 0) {
                Text("Сообщения").font(.on(30, .heavy)).foregroundStyle(T.text)
                    .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 12)
                search
                filters
                if filter != .unread || supportUnread > 0 {   // в «Новых» поддержка — только с непрочитанным
                    NavigationLink(value: Route.support) { supportRow }.buttonStyle(.plain)
                        .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 14)   // отдельная карточка, дальше — переписки людей
                }
                list
            }
            TabBarSpace()
        }
        .scrollDismissesKeyboard(.immediately)
        .confirmationDialog("Удалить чат?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil; withAnimation(.spring(response: 0.3)) { swiped = nil } } }), titleVisibility: .visible) {
            Button("Удалить", role: .destructive) { if let c = deleting { Task { await delete(c) } } }
        } message: { Text("Переписка пропадёт только у вас. Если собеседник напишет снова — она вернётся.") }
        .sitePage()
        .refreshable { await load() }
        .task(id: app.me?.id) {
            // Пока список на экране — обновляем раз в 10 секунд.
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(nanoseconds: 10_000_000_000)
            }
        }
    }

    private var search: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .medium)).foregroundStyle(T.faint)
            TextField("Поиск по перепискам", text: $query).font(.on(16)).submitLabel(.search).autocorrectionDisabled()
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(T.faint) }.buttonStyle(QuietStyle())
                    .accessibilityLabel("Очистить поиск")
            }
        }
        .padding(.horizontal, 16).frame(height: 48)
        .background(Capsule().fill(T.sunken))
        .padding(.horizontal, 16).padding(.bottom, 10)
    }

    private var filters: some View {
        HStack(spacing: 2) {
            chip(.all, "Все")
            chip(.unread, "Новые", count: items.filter { ($0.unread ?? 0) > 0 }.count + (supportUnread > 0 ? 1 : 0))
            chip(.buy, "Покупаю")
            chip(.sell, "Продаю")
        }
        .padding(4)
        .background(Capsule().fill(T.sunken))   // мягкий стиль: вдавленная дорожка, выбранное — приподнято
        .padding(.horizontal, 16).padding(.bottom, 10)
    }

    private func chip(_ f: Filter, _ title: String, count: Int = 0) -> some View {
        let on = filter == f
        return Button { filter = f; Haptic.select() } label: {
            HStack(spacing: 4) {
                Text(title).font(.on(13.5, on ? .bold : .semibold)).lineLimit(1).minimumScaleFactor(0.85)
                if count > 0 {
                    Text("\(count)").font(.on(11, .heavy)).foregroundStyle(.white)
                        .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18).background(Capsule().fill(T.hot))
                }
            }
            .foregroundStyle(on ? T.text : T.muted)
            .frame(maxWidth: .infinity).frame(height: 36)
            .background(Capsule().fill(T.raisedSm).opacity(on ? 1 : 0))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var supportUnread: Int { support?.unread ?? 0 }

    // Поддержка: закреплена первой — отдельная карточка с мягким фирменным фоном, знак Торганы 56, галочка у названия.
    // Как обычный чат: время и последнее сообщение, справа число непрочитанных ответов (нет новых — булавка).
    // Сообщений ещё нет — «Отвечают люди, а не боты».
    private var supportRow: some View {
        let unread = supportUnread > 0
        return HStack(spacing: 12) {
            Image("SupportAvatar").resizable().frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text("Поддержка Торганы").font(.on(16, .bold)).foregroundStyle(T.text).lineLimit(1)
                    Verified(size: 18)
                    Spacer(minLength: 6)
                    if let s = support {
                        Text(Fmt.chatTime(s.updatedAt)).font(.on(13, unread ? .semibold : .regular)).foregroundStyle(unread ? T.accent : T.faint)
                            .lineLimit(1).fixedSize()
                    }
                }
                HStack(spacing: 6) {
                    if let s = support {
                        if let st = s.state {   // открытый вопрос: «Открыт», «Есть ответ»
                            Text(SupportQuestion.word(st)).font(.on(15, .bold)).foregroundStyle(st == "answered" ? T.good : T.accent).fixedSize()
                        } else if let mine = s.lastMine, mine > 0 { Ticks(read: mine == 2) }
                        Text(s.lastBody ?? "").font(.on(15, unread ? .medium : .regular)).foregroundStyle(unread ? T.text : T.muted).lineLimit(1)
                    } else {
                        Text("Отвечают люди, а не боты").font(.on(15)).foregroundStyle(T.muted).lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    if unread {
                        Text("\(supportUnread)").font(.on(12, .bold)).foregroundStyle(.white)
                            .padding(.horizontal, 7).frame(minWidth: 22, minHeight: 22)
                            .background(Capsule().fill(T.accentFill))
                    } else {
                        Image(systemName: "pin.fill").font(.system(size: 12)).foregroundStyle(T.accent).rotationEffect(.degrees(45))
                    }
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raised))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    @ViewBuilder private var list: some View {
        if loading && items.isEmpty {
            SkeletonRows(count: 6, image: 56, round: false).padding(.horizontal, 16).padding(.top, 8)
        } else if let error, items.isEmpty {
            LoadFailed(error: error, retry: load)
        } else if shown.isEmpty {
            if items.isEmpty {
                EmptyState(icon: "bubble.left.and.bubble.right", title: "Пока нет переписок", text: "Напишите продавцу из объявления — переписка появится здесь.",
                           button: "Смотреть объявления") { nav.open(path: "/") }
                    .padding(.horizontal, 16).padding(.top, 12)
            } else if !(filter == .unread && supportUnread > 0 && query.isEmpty) {   // новое — только от поддержки, она показана выше
                Text(emptyText).font(.on(15)).foregroundStyle(T.muted).padding(.horizontal, 20).padding(.vertical, 24)
            }
        } else {
            ForEach(Array(shown.enumerated()), id: \.element.id) { i, c in
                // Не NavigationLink: после свайпа отпускание пальца не должно открывать переписку.
                Button {
                    guard swiped == nil, Date() > swipeLock else { withAnimation(.spring(response: 0.3)) { swiped = nil }; return }
                    nav.push(.chat(c.id))
                } label: { ConvRow(c: c, divider: i > 0) }
                .buttonStyle(RowPress())
                .modifier(SwipeToDelete(id: c.id, open: $swiped, lock: $swipeLock) { deleting = c })
                    .contextMenu {
                        Button(role: .destructive) { deleting = c } label: { Label("Удалить чат", systemImage: "trash") }
                    }
            }
        }
    }

    private var emptyText: String {
        if !query.isEmpty { return "Ничего не нашлось по «\(query)»." }
        switch filter {
        case .unread: return "Все сообщения прочитаны."
        case .buy: return "Здесь будут переписки с продавцами — напишите из объявления."
        case .sell: return "Здесь будут вопросы покупателей о ваших объявлениях."
        case .all: return "Пока нет переписок. Напишите продавцу из объявления — переписка появится здесь."
        }
    }

    private var shown: [ConvItem] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return items.filter { c in
            switch filter {
            case .all: break
            case .unread: if (c.unread ?? 0) == 0 { return false }
            case .buy: if c.role != "buyer" { return false }
            case .sell: if c.role != "seller" { return false }
            }
            guard !q.isEmpty else { return true }
            return [c.other?.name, c.title, c.lastBody].compactMap { $0?.lowercased() }.contains { $0.contains(q) }
        }
    }

    /// Свайп влево → «Удалить»: чат пропадает только у меня (сервер вернёт его с новым сообщением).
    private func delete(_ c: ConvItem) async {
        do {
            let _: JSONValue = try await API.shared.send("DELETE", "/api/conversations/\(c.id)", body: Optional<[String: String]>.none)
            Haptic.success()
            withAnimation(.easeOut(duration: 0.25)) { items.removeAll { $0.id == c.id }; swiped = nil }
            await app.refreshMe()
        } catch { app.fail(error) }
    }

    private func load() async {
        // Профиль ещё не пришёл — продолжаем показывать скелетон (иначе мелькнёт «Пока нет переписок»).
        guard app.me != nil else { if app.meKnown { loading = false }; return }
        do {
            let r: ConvList = try await API.shared.get("/api/conversations")
            if r.items != items { withAnimation(.easeOut(duration: 0.2)) { items = r.items } }
            if r.support != support { support = r.support }
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "swipe"), swiped == nil { swiped = r.items.first?.id }   // снимок: открытая «Удалить»
            #endif
            error = nil
        } catch is CancellationError { return } catch { if items.isEmpty { self.error = error.userMessage() } }
        loading = false
    }
}

// Строка переписки: фото товара 58 (скругление 18) с аватаркой собеседника 24, имя 16/700 и время (синее, если есть новое),
// «товар · цена», последнее сообщение с галочками и число непрочитанных. Разделитель — от текста, не от края.
struct ConvRow: View {
    let c: ConvItem
    var divider = true

    private var gone: String? {
        switch c.status {
        case "sold": return "продано"
        case "deleted": return "удалено"
        case "archived": return "снято"
        default: return nil
        }
    }

    var body: some View {
        let unread = (c.unread ?? 0) > 0
        HStack(spacing: 12) {
            RemoteImage(url: API.shared.media(c.photo))
                .frame(width: 54, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(3)
                .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(T.sunken))
                .overlay(alignment: .bottomTrailing) {
                    if let o = c.other { Avatar(name: o.name, url: o.avatar, size: 24, style: o.style).overlay(Circle().strokeBorder(T.bg, lineWidth: 2.5)).offset(x: 4, y: 4) }
                }
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if let shop = c.shop {   // 1.1: чат магазина, где я сотрудник
                        Label(shop.name, systemImage: "storefront.fill").font(.on(11, .bold)).foregroundStyle(T.accent).lineLimit(1)
                            .padding(.horizontal, 7).frame(height: 20).background(Capsule().fill(T.accentSoft)).fixedSize()
                    }
                    ShinyName(text: c.other?.name ?? "Собеседник", id: c.other?.style?.nameId, size: 16, weight: .bold)
                    Spacer(minLength: 0)
                    Text(Fmt.chatTime(c.updatedAt)).font(.on(13, unread ? .semibold : .regular)).foregroundStyle(unread ? T.accent : T.faint)
                }
                HStack(spacing: 6) {
                    Text([c.title, c.price.map { Fmt.price($0, unit: c.priceUnit) }].compactMap { $0 }.joined(separator: " · "))
                        .font(.on(14)).foregroundStyle(T.text2).lineLimit(1)
                    if let gone {
                        Text(gone).font(.on(11, .bold)).foregroundStyle(T.muted)
                            .padding(.horizontal, 6).frame(height: 18).background(RoundedRectangle(cornerRadius: 6).fill(T.sunken))
                    }
                }
                HStack(spacing: 6) {
                    // Начали писать и не отправили — «Черновик: …», как в Telegram (текст хранится на этом iPhone).
                    if let draft = ChatDrafts.text(conv: c.id) {
                        (Text("Черновик: ").foregroundStyle(T.danger) + Text(draft).foregroundStyle(T.muted)).font(.on(15)).lineLimit(1)
                    } else {
                        if let mine = c.lastMine, mine > 0 { Ticks(read: mine == 2) }
                        Text(c.lastBody ?? "Нет сообщений").font(.on(15, unread ? .medium : .regular)).foregroundStyle(unread ? T.text : T.muted).lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    if let n = c.unread, n > 0 {
                        Text("\(n)").font(.on(12, .bold)).foregroundStyle(.white)
                            .padding(.horizontal, 7).frame(minWidth: 22, minHeight: 22)
                            .background(Capsule().fill(T.accentFill))
                    }
                }
            }
        }
        // Мягкий стиль: каждая переписка — приподнятая карточка (без разделителей).
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raisedSm))
        .padding(.horizontal, 16).padding(.vertical, 6)
        .contentShape(Rectangle())
        .opacity(c.blocked == true ? 0.55 : 1)
    }
}

// Свайп строки влево — справа красная «Удалить» (как в Почте и Сообщениях iOS). Короткий свайп открывает кнопку,
// длинный — сразу спрашивает. Открыта одна строка; нажатие по открытой строке — закрыть.
struct SwipeToDelete: ViewModifier {
    let id: Int
    @Binding var open: Int?
    /// Пока палец тянет строку (и чуть после) — нажатие не открывает переписку.
    @Binding var lock: Date
    let action: () -> Void
    @State private var drag: CGFloat = 0
    @State private var far = false

    private static let width: CGFloat = 88
    private static let full: CGFloat = 210

    /// Насколько строка уехала влево (≥ 0).
    private var shift: CGFloat { max(0, (open == id ? Self.width : 0) - drag) }

    func body(content: Content) -> some View {
        let x = shift
        content
            .background(T.bg)
            .overlay {
                if open == id {
                    Color.clear.contentShape(Rectangle()).onTapGesture { close() }
                }
            }
            .offset(x: -x)
            .background(alignment: .trailing) {
                if x > 0 {
                    Button { action() } label: {
                        VStack(spacing: 4) {
                            Image(systemName: "trash.fill").font(.system(size: 18, weight: .semibold))
                            Text("Удалить").font(.on(12, .semibold))
                        }
                        .foregroundStyle(.white)
                        .frame(width: max(Self.width, x), alignment: far ? .leading : .center)
                        .padding(.leading, far ? 24 : 0)
                        .frame(maxHeight: .infinity)
                        .background(Color(.systemRed))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Удалить чат")
                }
            }
            .clipped()
            .simultaneousGesture(gesture)
    }

    private var gesture: some Gesture {
        DragGesture(minimumDistance: 20)
            .onChanged { v in
                guard abs(v.translation.width) > abs(v.translation.height) * 1.5 else { return }
                lock = Date().addingTimeInterval(0.4)
                if open != id, v.translation.width < 0, open != nil { withAnimation(.spring(response: 0.3)) { open = nil } }
                drag = open == id ? v.translation.width : min(0, v.translation.width)
                let now = shift > Self.full
                if now != far { withAnimation(.spring(response: 0.25)) { far = now }; if now { Haptic.soft() } }
            }
            .onEnded { _ in
                if drag != 0 { lock = Date().addingTimeInterval(0.4) }
                let x = shift
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                    drag = 0
                    if far { open = id; action() } else { open = x > Self.width / 2 ? id : (open == id ? nil : open) }
                    far = false
                }
            }
    }

    private func close() { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { open = nil } }
}

/// Галочки у своих сообщений: одна серая — доставлено, две синие — прочитано (как на сайте).
struct Ticks: View {
    let read: Bool
    var tint: Color? = nil
    var body: some View {
        HStack(spacing: -6) {
            Image(systemName: "checkmark")
            if read { Image(systemName: "checkmark") }
        }
        .font(.system(size: 10, weight: .bold))
        .foregroundStyle(tint ?? (read ? T.accent : T.faint))
        .accessibilityLabel(read ? "Прочитано" : "Доставлено")
    }
}

extension Fmt {
    /// «15:17», «вчера», «3 нояб.»
    static func chatTime(_ ms: Double?) -> String {
        guard let ms else { return "" }
        let d = Date(timeIntervalSince1970: ms / 1000)
        let cal = Calendar.current
        if cal.isDateInToday(d) { return ruDates["HH:mm"]?.string(from: d) ?? "" }
        if cal.isDateInYesterday(d) { return "вчера" }
        return ruDates["d MMM"]?.string(from: d) ?? ""
    }

    static func time(_ ms: Double?) -> String {
        guard let ms else { return "" }
        return ruDates["HH:mm"]?.string(from: Date(timeIntervalSince1970: ms / 1000)) ?? ""
    }
}

import SwiftUI

// «Помощь и безопасность» (/page/help — viewHelpHub сайта): поиск по темам и вопросам, плитки тем 2×3, частые вопросы
// (с сервера, /api/config), «Не нашли ответ?» и документы. Темы (/page/safety…) и документы (/page/rules…) — PageView.

/// Страница /page/<slug>: хаб помощи, тема или документ. close — окно поверх входа (вместо «назад»).
struct PageView: View {
    let slug: String
    var close: (() -> Void)? = nil

    var body: some View {
        Group {
            if slug == "help" { HelpHubView() }
            else if HelpContent.doc(slug) != nil { DocView(slug: slug, close: close) }
            else if let t = HelpContent.topic(slug) { HelpTopicView(topic: t) }
            else { NotFoundPage() }
        }
        .inAppLinks()
    }
}

struct HelpHubView: View {
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @State private var q = ""
    @State private var open: Set<Int> = []

    private var key: String { q.trimmingCharacters(in: .whitespaces).lowercased() }
    private func hit(_ parts: String...) -> Bool { key.isEmpty || parts.joined(separator: " ").lowercased().contains(key) }

    var body: some View {
        let topics = HelpContent.topics.filter { hit($0.title, $0.sub) }
        let faq = (app.config?.faq ?? []).enumerated().filter { hit($0.element[0], $0.element[1]) }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageCover(title: "Помощь и безопасность", sub: "Всё о покупках, продаже и защите от мошенников.", icon: "info", tone: .blue) {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .semibold)).foregroundStyle(T.muted)
                        TextField("Найти ответ", text: $q).font(.on(16)).submitLabel(.search)
                        if !q.isEmpty {
                            Button { q = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(T.faint) }.buttonStyle(QuietStyle())
                                .accessibilityLabel("Очистить поиск")
                        }
                    }
                    .padding(.horizontal, 16).frame(height: 52)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.raised).shadow(color: Color(hex: 0x1C1B19).opacity(0.06), radius: 5, y: 3))
                }
                if !topics.isEmpty {
                    PairGrid(items: topics) { TopicTile(topic: $0) }.padding(.top, 18)
                }
                if !faq.isEmpty {
                    HelpHeading("Частые вопросы")
                    VStack(spacing: 0) {
                        ForEach(faq, id: \.offset) { i, f in
                            FaqRow(q: f[0], a: f[1], open: open.contains(i) || !key.isEmpty) {
                                withAnimation(.easeOut(duration: 0.2)) { if open.contains(i) { open.remove(i) } else { open.insert(i) } }
                            }
                        }
                    }
                }
                if topics.isEmpty && faq.isEmpty {
                    Text("Ничего не нашли — спросите поддержку, ответим.").font(.on(15.5)).foregroundStyle(T.muted).padding(.top, 20)
                }
                AskSupportCard().padding(.top, 26)
                VStack(spacing: 10) {
                    moreRow("doc.text", "Правила и документы", "/page/terms")
                    moreRow("storefront", "Реквизиты и контакты", "/page/contacts")
                    // Условие карты Яндекса: ссылка на её правила должна быть в приложении.
                    moreRow("map", "Условия использования Яндекс Карт", "https://yandex.ru/legal/maps_termsofuse/")
                }
                .padding(.top, 12)
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .scrollDismissesKeyboard(.interactively)
        .sitePage()
    }

    private func moreRow(_ icon: String, _ title: String, _ path: String) -> some View {
        Button { if path.hasPrefix("https"), let u = URL(string: path) { openURL(u) } else { nav.open(path: path) } } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(T.accent)
                Text(title).font(.on(15, .semibold)).foregroundStyle(T.text)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.faint)
            }
            .padding(.horizontal, 16).frame(minHeight: 56)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.sunken))
        }
        .buttonStyle(.plain)
    }
}

/// Тема помощи: обложка с подписью, карточки «нельзя / можно / полезно», текст, «Другие темы».
struct HelpTopicView: View {
    let topic: HelpTopic
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                PageCover(title: topic.title, sub: topic.lead, icon: topic.icon, tone: topic.tone) {
                    if topic.id == "support" {
                        Button { nav.push(.support) } label: { Label("Написать в поддержку", systemImage: "bubble.left.fill") }
                            .buttonStyle(TButton(kind: .accent, height: 46, full: false))
                    }
                }
                ForEach(Array(HelpContent.body(topic.id, email: app.config?.supportEmail).enumerated()), id: \.offset) { _, b in block(b) }
                if !topic.more.isEmpty {
                    HelpHeading("Другие темы")
                    PairGrid(items: topic.more.compactMap(HelpContent.topic)) { TopicTile(topic: $0, small: true) }
                }
                if topic.id != "support" { AskSupportCard().padding(.top, 16) }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .sitePage()
    }

    @ViewBuilder private func block(_ b: HelpBlock) -> some View {
        switch b {
        case .card(let kind, let title, let items): HelpCard(kind: kind, title: title, items: items)
        case .heading(let t): Text(t).font(.on(20, .heavy)).foregroundStyle(T.text).padding(.top, 14)
        case .text(let t): Text(Rich.md(t, size: 16)).foregroundStyle(T.text2).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
        case .bullets(let items):
            VStack(alignment: .leading, spacing: 8) {
                ForEach(items, id: \.self) { i in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Circle().fill(T.text2).frame(width: 5, height: 5).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 4 }
                        Text(Rich.md(i, size: 16)).foregroundStyle(T.text2).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        case .queries(let list):
            VStack(alignment: .leading, spacing: 12) {
                Text("Попробуйте").font(.on(17, .heavy)).foregroundStyle(HelpBlock.Kind.info.ink)
                FlowLayout(spacing: 8) {
                    ForEach(list, id: \.self) { s in
                        Button { nav.push(.search(SearchQuery(params: ["q": s]))) } label: {
                            Label(s, systemImage: "magnifyingglass").labelStyle(TightLabel())
                                .font(.on(15)).foregroundStyle(T.text)
                                .padding(.horizontal, 16).frame(minHeight: 42).background(Capsule().fill(T.raised))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.accentSoft))
        }
    }
}

// MARK: - Части

/// Цвета карточки: красная — нельзя, зелёная — можно, синяя — полезно (.hcard.bad / .ok / .info).
extension HelpBlock.Kind {
    var fill: Color { switch self { case .bad: return T.dangerSoft; case .ok: return T.goodSoft; case .info: return T.accentSoft } }
    var ink: Color { switch self { case .bad: return Color.dyn(0x8A2A1E, 0xFF9E92); case .ok: return T.good; case .info: return Color.dyn(0x2F53B5, 0x8EA9F7) } }
    var mark: Color { switch self { case .bad: return T.danger; case .ok: return T.good; case .info: return T.accent } }
    var icon: String { switch self { case .bad: return "xmark"; case .ok: return "checkmark"; case .info: return "info" } }
}

/// Карточка темы (.hcard): заголовок цветом карточки, у каждого пункта — кружок со значком.
struct HelpCard: View {
    let kind: HelpBlock.Kind
    let title: String
    let items: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.on(17, .heavy)).foregroundStyle(kind.ink)
            ForEach(items, id: \.self) { i in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: kind.icon).font(.system(size: 10, weight: .black)).foregroundStyle(.white)
                        .frame(width: 22, height: 22).background(Circle().fill(kind.mark)).padding(.top, 1)
                    Text(Rich.md(i, size: 15)).foregroundStyle(T.text2).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(kind.fill))
    }
}

/// Плитка темы (.help-tile): значок в тоне, название, подпись; small — в ряд (.help-tiles.sm).
struct TopicTile: View {
    let topic: HelpTopic
    var small = false
    @EnvironmentObject private var nav: Nav

    var body: some View {
        Button { nav.push(.page(topic.id)) } label: {
            Group {
                if small {
                    HStack(spacing: 12) {
                        ToneTile(icon: topic.icon, tone: topic.tone, size: 40)
                        Text(topic.title).font(.on(14.5, .bold)).foregroundStyle(T.text).multilineTextAlignment(.leading)
                            .lineLimit(topic.title.contains(" ") ? 2 : 1).minimumScaleFactor(0.75)   // «Безопасность» не рвётся посреди слова
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 12)
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        ToneTile(icon: topic.icon, tone: topic.tone).padding(.bottom, 12)
                        Text(topic.title).font(.on(16, .bold)).foregroundStyle(T.text)
                        Text(topic.sub).font(.on(13.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(16)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: small ? 20 : 22, style: .continuous).fill(T.raised)
                .shadow(color: Color(hex: 0x1C1B19).opacity(0.06), radius: 7, y: 2))
            .overlay(RoundedRectangle(cornerRadius: small ? 20 : 22, style: .continuous).strokeBorder(T.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// Частый вопрос (details сайта): вопрос и стрелка, ответ раскрывается.
struct FaqRow: View {
    let q: String
    let a: String
    let open: Bool
    let toggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                HStack(spacing: 16) {
                    Text(q).font(.on(16, .semibold)).foregroundStyle(T.text).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down").font(.system(size: 14, weight: .semibold)).foregroundStyle(T.faint)
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
                .padding(.vertical, 8).frame(minHeight: 60).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(open ? .isSelected : [])
            if open {
                Text(a).font(.on(15.5)).foregroundStyle(T.text2).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 18).transition(.opacity)
            }
        }
        .overlay(alignment: .bottom) { T.line.frame(height: 1) }
    }
}

/// «Не нашли ответ?» — знак поддержки, подпись и переход в чат поддержки.
struct AskSupportCard: View {
    @EnvironmentObject private var nav: Nav
    var body: some View {
        Button { nav.push(.support) } label: {
            HStack(spacing: 14) {
                Image("SupportAvatar").resizable().frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Не нашли ответ?").font(.on(16.5, .bold)).foregroundStyle(T.text)
                    Text("Отвечают люди, а не боты").font(.on(13.5)).foregroundStyle(T.muted)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(T.faint)
            }
            .padding(.horizontal, 18).padding(.vertical, 16)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.raised))
        }
        .buttonStyle(.plain)
    }
}

/// Заголовок группы (.help-h): 13/750, заглавными, серым.
struct HelpHeading: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased()).font(.on(13, .bold)).kerning(0.9).foregroundStyle(T.muted).padding(.top, 30).padding(.bottom, 4)
    }
}

/// Страницы нет (старая ссылка).
struct NotFoundPage: View {
    @EnvironmentObject private var nav: Nav
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                PageHeader().frame(maxWidth: .infinity, alignment: .leading)
                EmptyState(icon: "questionmark", title: "Страница не найдена", text: "Возможно, ссылка устарела.", button: "На главную") { nav.open(path: "/") }
                    .padding(.top, 14)
            }
            .padding(.horizontal, 20)
        }
        .sitePage()
    }
}

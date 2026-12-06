import SwiftUI

// Документ (/page/rules, /page/terms… — docPage сайта, вариант A): обложка с временем чтения и редакцией, «Коротко»,
// плитки главного, «Содержание» (раскрывается, ведёт к разделу), разделы с номерами, запрещённое плитками,
// реквизиты, другие документы. Текст — с сервера, как есть.
struct DocView: View {
    var close: (() -> Void)? = nil
    /// Открытый документ: в окне поверх входа ссылки на другие документы меняют его здесь же.
    @StateObject private var at: DocPlace
    @State private var page: DocPage?
    @State private var doc: ParsedDoc?
    @State private var error: String?
    @State private var tocOpen = false

    @EnvironmentObject private var nav: Nav

    init(slug: String, close: (() -> Void)? = nil) {
        self.close = close
        _at = StateObject(wrappedValue: DocPlace(slug))
    }

    private var slug: String { at.slug }

    private var meta: (slug: String, title: String, icon: String, tone: Tone)? { HelpContent.doc(slug) }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    PageCover(title: page?.title ?? meta?.title ?? "Документ",
                              sub: doc.map { d in (["\(d.minutes) мин чтения"] + (d.edition.isEmpty ? [] : [d.edition])).joined(separator: " · ") },
                              icon: meta?.icon, tone: meta?.tone ?? .blue, back: close)
                    if let page, let doc {
                        content(page, doc, proxy)
                    } else if let error {
                        LoadFailed(error: error) { await load() }.padding(.top, 16)
                    } else {
                        LoadingView()
                    }
                }
                .padding(.horizontal, 20)
                TabBarSpace()
            }
        }
        .sitePage(header: close == nil)
        .task(id: slug) { await load() }
        .modifier(SheetLinks(on: close != nil, at: at))
        .onChange(of: at.slug) { _, _ in page = nil; doc = nil; error = nil; tocOpen = false }
        .onChange(of: at.leave) { _, path in
            guard let path else { return }
            close?()
            Nav.shared.open(path: path)
        }
    }

    private func open(_ s: String) { at.slug = s }

    @ViewBuilder private func content(_ p: DocPage, _ d: ParsedDoc, _ proxy: ScrollViewProxy) -> some View {
        if let lead = p.lead, !lead.isEmpty {
            (Text("Коротко. ").font(.on(16, .bold)).foregroundStyle(T.text) + Text(lead).font(.on(16)).foregroundStyle(T.text2))
                .lineSpacing(4).fixedSize(horizontal: false, vertical: true).padding(.top, 18)
        }
        if let brief = p.brief, !brief.isEmpty {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(Array(brief.enumerated()), id: \.offset) { i, b in
                    VStack(alignment: .leading, spacing: 8) {
                        ToneTile(icon: Self.symbol(b[safe: 0] ?? ""), tone: [Tone.blue, .red, .purple, .yellow][i % 4], size: 38)
                        Text(b[safe: 1] ?? "").font(.on(14.5, .bold)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                        Text(b[safe: 2] ?? "").font(.on(13)).foregroundStyle(T.text2).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.surface))
                }
            }
            .padding(.top, 16)
        }
        if d.sections.count > 2 { toc(d, proxy).padding(.top, 18) }
        VStack(alignment: .leading, spacing: 10) { ForEach(Array(d.intro.enumerated()), id: \.offset) { _, b in block(b) } }
            .padding(.top, 18)
        ForEach(d.sections) { s in
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Text("\(s.id + 1)").font(.on(15, .heavy)).foregroundStyle(T.accent)
                        .frame(width: 34, height: 34).background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(T.accentSoft))
                    Text(s.title).font(.on(20, .heavy)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityAddTraits(.isHeader)
                ForEach(Array(s.blocks.enumerated()), id: \.offset) { _, b in block(b) }
            }
            .padding(.top, 26)
            .id(s.id)
        }
        others.padding(.top, 26)
    }

    // «Содержание · 12 разделов» — раскрывается; нажали — к разделу.
    private func toc(_ d: ParsedDoc, _ proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(.easeOut(duration: 0.2)) { tocOpen.toggle() } } label: {
                HStack(spacing: 10) {
                    Image(systemName: "list.bullet").font(.system(size: 15, weight: .semibold)).foregroundStyle(T.accent)
                    Text("Содержание · \(d.sections.count) \(Fmt.plural(d.sections.count, "раздел", "раздела", "разделов"))")
                        .font(.on(15, .bold)).foregroundStyle(T.text)
                    Spacer()
                    Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.muted)
                        .rotationEffect(.degrees(tocOpen ? 180 : 0))
                }
                .padding(.horizontal, 16).frame(minHeight: 50).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if tocOpen {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(d.sections) { s in
                        Button { withAnimation { proxy.scrollTo(s.id, anchor: .top) } } label: {
                            Text("\(s.id + 1). \(s.title)").font(.on(14.5, .semibold)).foregroundStyle(T.text2).multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).padding(.vertical, 9).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8).padding(.bottom, 10)
            }
        }
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.surface))
    }

    @ViewBuilder private func block(_ b: ParsedDoc.Block) -> some View {
        switch b {
        case .para(let t): Text(t).foregroundStyle(T.text2).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
        case .muted(let t): Text(t).foregroundStyle(T.muted).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        case .bullets(let items):
            VStack(spacing: 8) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, t in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(T.accent)
                            .frame(width: 24, height: 24).background(Circle().fill(T.accentSoft))
                        Text(t).foregroundStyle(T.text2).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 13)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.card))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(T.line, lineWidth: 1))
                }
            }
        case .numbered(let items):
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, t in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(i + 1).").font(.on(15, .bold)).foregroundStyle(T.text)
                        Text(t).foregroundStyle(T.text2).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        case .bans(let list):
            VStack(spacing: 8) {
                ForEach(list, id: \.self) { x in
                    VStack(alignment: .leading, spacing: 6) {
                        Image(systemName: Self.banIcon(x.name)).font(.system(size: 15, weight: .semibold)).foregroundStyle(T.danger)
                            .frame(width: 34, height: 34).background(Circle().fill(T.card))
                        Text(x.name).font(.on(15, .bold)).foregroundStyle(T.text)
                        Text(x.text).font(.on(13.5)).foregroundStyle(T.text2).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                        if !x.law.isEmpty { Text(x.law).font(.on(12)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.dangerSoft))
                }
            }
        case .requisites(let rows):
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.0).font(.on(13)).foregroundStyle(T.muted)
                        Text(r.1).foregroundStyle(T.text).textSelection(.enabled)
                    }
                }
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.surface))
        }
    }

    // Другие документы (.doc-more).
    private var others: some View {
        VStack(spacing: 6) {
            ForEach(HelpContent.docs.filter { $0.slug != slug }, id: \.slug) { d in
                Button { if close != nil { open(d.slug) } else { nav.push(.page(d.slug)) } } label: {
                    HStack(spacing: 12) {
                        Image(systemName: d.icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(T.accent)
                            .frame(width: 32, height: 32).background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(T.card))
                        Text(d.title).font(.on(15, .semibold)).foregroundStyle(T.text)
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.faint)
                    }
                    .padding(.horizontal, 14).frame(minHeight: 52)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.surface))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func load() async {
        do {
            let p: DocPage = try await API.shared.get("/api/pages/\(slug)")
            doc = ParsedDoc(html: p.html)
            page = p
            error = nil
        } catch is CancellationError {} catch { if page == nil { self.error = error.userMessage() } }
    }

    /// Значки плиток «главного» сайта → символы iPhone.
    static func symbol(_ icon: String) -> String {
        ["check": "checkmark", "ban": "nosign", "shield": "shield.fill", "reply": "arrowshape.turn.up.left.fill", "users": "person.2.fill",
         "tag": "tag.fill", "headset": "headphones", "user": "person.fill", "lock": "lock.fill", "mail": "envelope.fill", "eye": "eye.fill",
         "trash": "trash.fill", "store": "storefront.fill", "chat": "bubble.left.fill", "card": "creditcard.fill", "info": "info",
         "clock": "clock.fill", "list": "list.bullet", "doc": "doc.text.fill", "gear": "gearshape.fill"][icon] ?? "checkmark"
    }

    /// Значок запрещённого — по названию (BAN_ICON сайта).
    static func banIcon(_ name: String) -> String {
        let n = name.lowercased()
        let map: [(String, String)] = [("наркот", "nosign"), ("оруж", "exclamationmark.triangle.fill"), ("лекарств", "cross.case.fill"), ("алкогол", "nosign"),
                                        ("документ", "person.text.rectangle"), ("финанс", "creditcard.fill"), ("подделк", "doc.on.doc.fill"),
                                        ("шпион", "eye.fill"), ("людьми", "person.2.fill"), ("эрот", "lock.fill"), ("животн", "shield.fill"),
                                        ("экстрем", "flag.fill"), ("маги", "sparkles"), ("опасн", "bolt.fill")]
        return map.first { n.contains($0.0) }?.1 ?? "nosign"
    }
}

/// Какой документ открыт и куда уйти из окна (ссылка не на документ).
@MainActor
final class DocPlace: ObservableObject {
    @Published var slug: String
    @Published var leave: String?
    init(_ slug: String) { self.slug = slug }
}

/// Окно поверх входа: ссылка на документ — открыть здесь же, другая своя ссылка — закрыть окно и открыть экраном.
private struct SheetLinks: ViewModifier {
    let on: Bool
    let at: DocPlace
    func body(content: Content) -> some View {
        if on {
            content.environment(\.openURL, OpenURLAction { [at] url in
                guard url.scheme == nil || Router.shared.isInternal(url) else { return .systemAction }
                MainActor.assumeIsolated {
                    let doc = url.path.hasPrefix("/page/") ? String(url.path.dropFirst(6)) : ""
                    if HelpContent.doc(doc) != nil { at.slug = doc } else { at.leave = url.path }
                }
                return .handled
            })
        } else { content }
    }
}

/// Ответ /api/pages/:slug: название, разметка, «Коротко» и плитки главного ([значок, заголовок, текст]).
struct DocPage: Decodable {
    let title: String
    let html: String
    let lead: String?
    let brief: [[String]]?
}

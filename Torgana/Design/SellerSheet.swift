import SwiftUI

/// Что проверено: статус продавца, все документы или документ на одну услугу. Между ними можно перейти, не закрывая окна.
struct SellerSheet: View {
    enum Page: Hashable, Identifiable { case status, all, one(String); var id: Self { self } }
    let status: SellerStatus?
    let docs: UserDocs?
    @State var page: Page
    @State private var picked: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollViewReader { top in
            ScrollView {
                VStack(spacing: 12) {
                    Color.clear.frame(height: 0).id("top")
                    switch page {
                    case .status: if let s = status { statusPage(s) }
                    case .all: if let d = docs { all(d) }
                    case .one(let k): if let d = docs, let x = d.list.first(where: { $0.kind == k }) { one(x, d) }
                    }
                    Button("Понятно") { dismiss() }.buttonStyle(TButton(kind: .dark))
                }
                .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 18)
            }
            .onChange(of: page) { top.scrollTo("top") }
        }
        .background(T.bg.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(30)
        .onAppear { if docs?.list.count == 1 { picked = docs?.list[0].id } }
    }

    @ViewBuilder private func statusPage(_ s: SellerStatus) -> some View {
        head(s.seal, s.title, s.sub)
        CheckSteps(list: s.steps, dot: s.seal.dot)
        if let t = s.tip, !t.isEmpty {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: s.ok ? "receipt" : "checkmark.shield").font(.system(size: 17, weight: .semibold)).frame(width: 22)
                Text(t).font(.on(15, .medium)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .foregroundStyle(s.ok ? s.seal.ink : T.text2).padding(16)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(s.ok ? AnyShapeStyle(s.seal.soft) : AnyShapeStyle(T.sunken)))
        }
        if let u = s.url.flatMap({ $0.isEmpty ? nil : URL(string: $0) }) {
            Button { openURL(u) } label: { Label("Проверить на сайте налоговой", systemImage: "magnifyingglass") }.buttonStyle(TButton(kind: .tint))
        }
        if let d = docs { row(.doc, "Документы проверены", d.count(d.list.count), .all) }
        foot(s.foot ?? "")
    }

    @ViewBuilder private func all(_ d: UserDocs) -> some View {
        head(.doc, "Документы проверены", d.list.count == 1 ? "Документ сверил модератор Торганы" : "Каждый документ сверил модератор")
        VStack(spacing: 0) { ForEach(d.list) { x in lic(x); if x.id != d.list.last?.id { T.line.frame(height: 1) } } }
            .padding(.horizontal, 16).background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raised))
        statusRow
        foot("Документ относится только к своей услуге. Мы проверили документы, а не качество работы.")
    }

    @ViewBuilder private func one(_ x: UserDocs.Item, _ d: UserDocs) -> some View {
        head(.doc, x.badge?.first ?? "Исполнитель проверен", x.badge?.last ?? (x.lic == false ? "Есть документ на эту услугу" : "Есть лицензия на эту услугу"))
        CheckSteps(list: [(x.doc, facts(x)), ("Документы сверил модератор", Fmt.day(x.at))], dot: Seal.doc.dot)
        registry(x)
        if d.list.count > 1 { Button("Ещё \(d.count(d.list.count - 1))") { page = .all }.buttonStyle(TButton(kind: .soft)) }
        statusRow
        foot("Мы проверили документы, а не качество услуги: о нём расскажут отзывы. Сам файл видит только модератор.")
    }

    @ViewBuilder private var statusRow: some View { if let s = status { row(s.seal, s.title, s.sub, .status) } }
    private func row(_ seal: Seal, _ t: String, _ s: String, _ to: Page) -> some View {
        Button { Haptic.select(); page = to } label: {
            HStack(spacing: 12) {
                DocMedal(size: 46, seal: seal)
                VStack(alignment: .leading, spacing: 1) { Text(t).font(.on(16, .bold)).foregroundStyle(T.text); Text(s).font(.on(14)).foregroundStyle(T.muted) }.multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(T.muted)
            }
            .padding(.leading, 10).padding(.trailing, 14).padding(.vertical, 8).frame(minHeight: 68)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raised)).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
    private func foot(_ t: String) -> some View {
        Text(t).font(.on(14)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
    }
    private func head(_ seal: Seal, _ t: String, _ s: String) -> some View {
        VStack(spacing: 2) {
            DocMedal(size: 84, animated: true, seal: seal).padding(.bottom, 8)
            Text(t).font(.on(23, .heavy)).foregroundStyle(seal.ink)
            Text(s).font(.on(14.5, .medium)).foregroundStyle(seal.sub)
        }
        .multilineTextAlignment(.center)
        .padding(.top, 22).padding(.bottom, 18).padding(.horizontal, 14).frame(maxWidth: .infinity)
        .background {
            Group { if seal == .priv { Color.clear } else { DocNet(count: 11).stroke(seal.net, lineWidth: 0.8) } }
                .mask(LinearGradient(stops: [.init(color: .black, location: 0.45), .init(color: .clear, location: 0.64)], startPoint: .top, endPoint: .bottom))
                .background(seal.bg)
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .id(t)   // другая страница — медаль рисуется заново
    }
    private func facts(_ d: UserDocs.Item) -> String {
        let r = d.registry ?? ""
        return (r.isEmpty ? "" : r.prefix(1).uppercased() + r.dropFirst() + "\n") + "№ \(d.number)\nНа кого: \(d.holder)"
    }

    private func lic(_ d: UserDocs.Item) -> some View {
        let on = picked == d.id
        return VStack(alignment: .leading, spacing: 0) {
            Button { Haptic.select(); withAnimation(.easeOut(duration: 0.22)) { picked = on ? nil : d.id } } label: {
                HStack(spacing: 12) {
                    DocMedal(size: 40)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(d.title).font(.on(16, .semibold)).foregroundStyle(T.text)
                        Text("Проверено \(Fmt.day(d.at))").font(.on(14)).foregroundStyle(T.muted)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(T.muted).rotationEffect(.degrees(on ? 90 : 0))
                }
                .frame(minHeight: 66).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(on ? "Открыто" : "Закрыто")
            if on {
                VStack(alignment: .leading, spacing: 5) {
                    Text(d.doc).font(.on(14.5, .semibold)).foregroundStyle(T.text)
                    Text(facts(d)).font(.on(14.5)).foregroundStyle(T.text2)
                    if let u = link(d) { Button("Посмотреть в реестре") { openURL(u) }.font(.on(14.5, .semibold)).foregroundStyle(T.accent).buttonStyle(QuietStyle()).frame(minHeight: 40) }
                }
                .fixedSize(horizontal: false, vertical: true).padding(.leading, 52).padding(.bottom, 14)
            }
        }
    }

    private func link(_ d: UserDocs.Item) -> URL? { d.url.flatMap { $0.isEmpty ? nil : URL(string: $0) } }
    @ViewBuilder private func registry(_ d: UserDocs.Item) -> some View {
        if let u = link(d) { Button { openURL(u) } label: { Label("Посмотреть в реестре", systemImage: "magnifyingglass") }.buttonStyle(TButton(kind: .tint)) }
    }
}

/// Список с галочками: заголовок и пояснение (карточка продавца, окно «Мы обновили согласие»).
struct CheckSteps: View {
    let list: [(String, String)]
    let dot: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(list.indices, id: \.self) { i in
                HStack(alignment: .top, spacing: 13) {
                    VStack(spacing: 0) {
                        Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(.white).frame(width: 26, height: 26).background(Circle().fill(dot))
                        if i < list.count - 1 { T.line.frame(width: 2).frame(maxHeight: .infinity) }
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(list[i].0).font(.on(16, .semibold)).foregroundStyle(T.text)
                        if !list[i].1.isEmpty { Text(list[i].1).font(.on(14)).foregroundStyle(T.muted) }
                    }
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 2).padding(.bottom, i < list.count - 1 ? 16 : 0)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raised))
    }
}

import SwiftUI

// Плашки продавца (макеты владельца 28.12; service-docs.js и seller-status.js сайта). Профиль: статус и документы — две плитки,
// что-то одно — полоса. Объявление: строка статуса под именем и «Проверен» — документ именно на эту услугу. По нажатию — SellerSheet.

/// Полоса во всю ширину.
private struct SealBar: View {
    let seal: Seal
    let title: String
    let sub: String

    var body: some View {
        HStack(spacing: 13) {
            DocMedal(size: seal == .priv ? 48 : 56, animated: true, seal: seal)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.on(18, seal == .priv ? .bold : .heavy)).foregroundStyle(seal.ink)
                Text(sub).font(.on(14, .medium)).foregroundStyle(seal.sub)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).foregroundStyle(seal.sub)
        }
        .padding(.leading, seal == .priv ? 14 : 10).padding(.trailing, 14).padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: 74)
        .background {   // под словами сетки нет — она проступает справа
            if seal == .priv { RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raised) } else {
                DocNet().stroke(seal.net, lineWidth: 0.8)
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 0.58), .init(color: .black, location: 0.82)], startPoint: .leading, endPoint: .trailing))
                    .background(seal.bg)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
        }
        .contentShape(Rectangle())
    }
}

private struct SealTile: View {
    let seal: Seal
    let title: String
    let sub: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack { DocMedal(size: 58, animated: true, seal: seal).padding(.leading, -3); Spacer(); Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).foregroundStyle(seal.sub) }
            Spacer(minLength: 12)
            Text(title).font(.on(17.5, .heavy)).foregroundStyle(seal.ink).lineLimit(1).minimumScaleFactor(0.8)
            Text(sub).font(.on(14, .medium)).foregroundStyle(seal.sub).padding(.top, 3).fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 14)
        .frame(maxWidth: .infinity, minHeight: 146, maxHeight: .infinity, alignment: .topLeading)
        .background(alignment: .top) {
            DocNet(count: 8).stroke(seal.net, lineWidth: 0.8).frame(height: 86)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0.48), .init(color: .black, location: 0.86)], startPoint: .leading, endPoint: .trailing))
                .frame(maxHeight: .infinity, alignment: .top)
                .background(seal.bg)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .contentShape(Rectangle())
    }
}

/// Профиль продавца: кто он и какие документы проверены.
struct SellerPlates: View {
    let status: SellerStatus?
    let docs: UserDocs?
    @State private var page: SellerSheet.Page?

    private var papers: UserDocs? { docs.flatMap { $0.list.isEmpty ? nil : $0 } }

    var body: some View {
        Group {
            if let s = status, s.ok, let d = papers {
                HStack(spacing: 8) {
                    button(.status) { SealTile(seal: s.seal, title: s.title, sub: s.sub) }
                    button(.all) { SealTile(seal: .doc, title: "Документы", sub: d.count(d.list.count) + (d.list.count > 1 ? " проверены" : d.list[0].lic == false ? " проверен" : " проверена")) }
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: 8) {
                    if let s = status { button(.status) { SealBar(seal: s.seal, title: s.title, sub: s.sub) } }
                    if let d = papers { button(.all) { SealBar(seal: .doc, title: "Документы проверены", sub: d.list.count == 1 ? d.list[0].title : d.count(d.list.count)) } }
                }
            }
        }
        .sheet(item: $page) { SellerSheet(status: status, docs: papers, page: $0) }
        #if DEBUG
        .task { let s = UserDefaults.standard.string(forKey: "sheet"); if s == "docs" || s == "status" { try? await Task.sleep(for: .seconds(1)); page = s == "docs" ? .all : .status } }   // снимки CI
        #endif
    }

    private func button(_ to: SellerSheet.Page, @ViewBuilder label: () -> some View) -> some View {
        Button { Haptic.select(); page = to } label: { label() }.buttonStyle(.plain).accessibilityHint("Показать, что проверено")
    }
}

/// Объявление: статус под именем продавца и плашка документа на эту услугу.
struct SellerMarks: View {
    let status: SellerStatus?
    let docs: UserDocs?
    /// Вид проверенного документа этого объявления.
    let kind: String?
    @State private var page: SellerSheet.Page?

    private var one: UserDocs.Item? { kind.flatMap { k in docs?.list.first { $0.kind == k } } }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let s = status {
                Button { Haptic.select(); page = .status } label: {
                    HStack(spacing: 7) { DocMedal(size: 24, seal: s.seal); Text(s.title).font(.on(14.5, .semibold)).foregroundStyle(s.ok ? s.seal.ink : T.text2) }
                        .frame(minHeight: 40).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityHint("Показать, что проверено")
            }
            if let d = one {
                Button { Haptic.select(); page = .one(d.kind) } label: { SealBar(seal: .doc, title: d.words.0, sub: d.words.1) }.buttonStyle(.plain).accessibilityHint("Показать, что проверено")
            }
        }
        .sheet(item: $page) { SellerSheet(status: status, docs: docs, page: $0) }
        #if DEBUG
        .task { let s = UserDefaults.standard.string(forKey: "sheet"); if s == "docs", let d = one { try? await Task.sleep(for: .seconds(1)); page = .one(d.kind) } }   // снимки CI
        #endif
    }
}

/// «Документ проверен» — под карточкой объявления в профиле.
struct DocMark: View {
    var body: some View {
        HStack(spacing: 5) { DocMedal(size: 18); Text("Документ проверен").font(.on(12.5, .semibold)).foregroundStyle(Seal.doc.sub).lineLimit(1).minimumScaleFactor(0.8) }
    }
}

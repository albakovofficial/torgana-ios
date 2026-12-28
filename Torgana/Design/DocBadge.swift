import SwiftUI

// Плашка «Проверен» (макет владельца 28.12, вид «Полоса»; как service-docs.js сайта): медаль и сетка, как на бланках
// лицензий. В объявлении — лицензия именно на эту услугу, в профиле — «Документы проверены» со всеми лицензиями.
private enum D {
    static let ink = Color.dyn(0x0B4F3C, 0xD3F3E5)
    static let sub = Color.dyn(0x3F6F60, 0x9CCBB8)
    static let bg = LinearGradient(colors: [Color.dyn(0xE3F1EA, 0x1D3A30), Color.dyn(0xF2F8F4, 0x21302B)], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let net = Color.dyn(0x0F7A58, 0x78D6B2).opacity(0.32)
    static let base = Color.dyn(0xFFFFFF, 0x12241D)
    static let dot = Color.dyn(0x0F7A58, 0x1B8F69)
}

/// Защитная сетка: кривые с плавным биением.
private struct DocNet: Shape {
    var count = 9
    func path(in r: CGRect) -> Path {
        var p = Path()
        for k in 0..<count {
            for i in 0...60 {
                let t = Double(i) / 60
                let amp = r.height * 0.42 * (0.55 + 0.45 * sin(t * .pi * 3))
                let pt = CGPoint(x: r.minX + r.width * t, y: r.midY + amp * sin(t * .pi * 5 + Double(k) * .pi * 2 / Double(count)))
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
        }
        return p
    }
}

private struct DocRose: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let s = r.width / 64
        for k in 0..<4 {
            for i in 0...120 {
                let a = Double(i) / 120 * .pi * 2, rad = (26.5 + 4 * sin(a * 12 + Double(k) * .pi / 2)) * s
                let pt = CGPoint(x: r.midX + rad * cos(a), y: r.midY + rad * sin(a))
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            p.closeSubpath()
        }
        return p
    }
}

private struct DocTick: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 64
        var p = Path()
        p.move(to: CGPoint(x: 23.5 * s, y: 32.8 * s)); p.addLine(to: CGPoint(x: 29.5 * s, y: 38.8 * s)); p.addLine(to: CGPoint(x: 41 * s, y: 26.2 * s))
        return p
    }
}

struct DocMedal: View {
    var size: CGFloat = 56
    /// Появление: узор поворачивается, рисуется галочка. В списках — сразу готовая.
    var animated = false
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let on = shown || !animated || still
        ZStack {
            Circle().fill(D.base).padding(size * 0.02)
            DocRose().stroke(Color(hex: 0x25A67B), lineWidth: max(0.5, size / 58)).rotationEffect(.degrees(on ? 0 : -70)).scaleEffect(on ? 1 : 0.7).opacity(on ? 1 : 0)
            Circle().fill(LinearGradient(colors: [Color(hex: 0x2FB98A), Color(hex: 0x0F7A58), Color(hex: 0x0A5440)], startPoint: .topLeading, endPoint: .bottomTrailing)).padding(size * 10.5 / 64)
            Circle().strokeBorder(.white.opacity(0.38), lineWidth: size / 64).padding(size * 13.4 / 64)
            DocTick().trim(from: 0, to: on ? 1 : 0).stroke(.white, style: StrokeStyle(lineWidth: size * 4.4 / 64, lineCap: .round, lineJoin: .round)).animation(.easeOut(duration: 0.45).delay(0.25), value: on)
        }
        .frame(width: size, height: size)
        .animation(.spring(duration: 0.9, bounce: 0.1), value: on)
        .onAppear { shown = true }
        .accessibilityHidden(true)
    }
}

struct DocBadge: View {
    let docs: UserDocs
    /// Вид документа этого объявления; nil — профиль.
    var kind: String?
    @State private var open = false

    var body: some View {
        let one = kind != nil
        Button { Haptic.select(); open = true } label: {
            HStack(spacing: 13) {
                DocMedal(size: 56, animated: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(one ? "Проверен" : "Документы проверены").font(.on(18, .heavy)).foregroundStyle(D.ink)
                    Text(one ? "Лицензия на эту услугу" : docs.list.count == 1 ? docs.list[0].title : Self.count(docs.list.count)).font(.on(14, .medium)).foregroundStyle(D.sub)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).foregroundStyle(D.sub)
            }
            .padding(.leading, 10).padding(.trailing, 14).padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 74)
            .background {   // под словами сетки нет — она проступает справа
                DocNet().stroke(D.net, lineWidth: 0.8)
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 0.58), .init(color: .black, location: 0.82)], startPoint: .leading, endPoint: .trailing))
                    .background(D.bg)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Показать, что проверено")
        .sheet(isPresented: $open) { DocSheet(docs: docs, kind: kind) }
        #if DEBUG
        .task { if UserDefaults.standard.string(forKey: "sheet") == "docs" { try? await Task.sleep(for: .seconds(1)); open = true } }   // снимки CI
        #endif
    }

    static func count(_ n: Int) -> String { "\(n) \(Fmt.plural(n, "лицензия", "лицензии", "лицензий"))" }
}

/// «Лицензия проверена» — под карточкой объявления в профиле.
struct DocMark: View {
    var body: some View {
        HStack(spacing: 5) { DocMedal(size: 18); Text("Лицензия проверена").font(.on(12.5, .semibold)).foregroundStyle(D.sub).lineLimit(1).minimumScaleFactor(0.8) }
    }
}

private struct DocSheet: View {
    let docs: UserDocs
    @State var kind: String?
    @State private var picked: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private var one: UserDocs.Item? { kind.flatMap { k in docs.list.first { $0.kind == k } } }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                head(one != nil ? "Исполнитель проверен" : "Документы проверены", one != nil ? "Есть лицензия на эту услугу" : docs.list.count == 1 ? "Лицензию сверил модератор Торганы" : "Каждую лицензию сверил модератор")
                if let d = one {
                    steps([(d.doc, facts(d)), ("Документы сверил модератор", Fmt.day(d.at))] + person)
                    registry(d)
                    if docs.list.count > 1 {
                        Button("Ещё \(DocBadge.count(docs.list.count - 1)) исполнителя") { withAnimation { kind = nil } }.buttonStyle(TButton(kind: .soft))
                    }
                } else {
                    VStack(spacing: 0) { ForEach(docs.list) { d in lic(d); if d.id != docs.list.last?.id { T.line.frame(height: 1) } } }
                        .padding(.horizontal, 16).background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raised))
                    if !person.isEmpty { steps(person) }
                }
                Text(one != nil ? "Мы проверили документы, а не качество услуги: о нём расскажут отзывы. Сам файл видит только модератор." : "Лицензия относится только к своей услуге. Мы проверили документы, а не качество работы.")
                    .font(.on(14)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
                Button("Понятно") { dismiss() }.buttonStyle(TButton(kind: .dark))
            }
            .padding(.horizontal, 18).padding(.top, 26).padding(.bottom, 18)
        }
        .background(T.bg.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(30)
        .onAppear { if docs.list.count == 1 { picked = docs.list[0].id } }
    }

    private var person: [(String, String)] {
        ((docs.biz ?? "").isEmpty ? [] : [(docs.biz ?? "", "По ИНН в реестре ФНС")]) + (docs.email == true ? [("Почта подтверждена", "Кодом из письма")] : [])
    }
    private func facts(_ d: UserDocs.Item) -> String {
        let r = d.registry ?? ""
        return (r.isEmpty ? "" : r.prefix(1).uppercased() + r.dropFirst() + "\n") + "№ \(d.number)\nНа кого: \(d.holder)"
    }

    private func head(_ t: String, _ s: String) -> some View {
        VStack(spacing: 2) {
            DocMedal(size: 84, animated: true).padding(.bottom, 8)
            Text(t).font(.on(23, .heavy)).foregroundStyle(D.ink)
            Text(s).font(.on(14.5, .medium)).foregroundStyle(D.sub)
        }
        .multilineTextAlignment(.center)
        .padding(.top, 22).padding(.bottom, 18).padding(.horizontal, 14).frame(maxWidth: .infinity)
        .background {
            DocNet(count: 11).stroke(D.net, lineWidth: 0.8)
                .mask(LinearGradient(stops: [.init(color: .black, location: 0.45), .init(color: .clear, location: 0.64)], startPoint: .top, endPoint: .bottom))
                .background(D.bg)
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
    }

    private func steps(_ list: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(list.indices, id: \.self) { i in
                HStack(alignment: .top, spacing: 13) {
                    VStack(spacing: 0) {
                        Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(.white).frame(width: 26, height: 26).background(Circle().fill(D.dot))
                        if i < list.count - 1 { T.line.frame(width: 2).frame(maxHeight: .infinity) }
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(list[i].0).font(.on(16, .semibold)).foregroundStyle(T.text)
                        Text(list[i].1).font(.on(14)).foregroundStyle(T.muted)
                    }
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 2).padding(.bottom, i < list.count - 1 ? 16 : 0)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raised))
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
                    if let u = link(d) { Button("Посмотреть в реестре") { openURL(u) }.font(.on(14.5, .semibold)).foregroundStyle(T.accent).buttonStyle(.plain).frame(minHeight: 40) }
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

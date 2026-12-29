import SwiftUI

// 1.77.0: «Мои сделки» — продавцу: какие сделки за 12 месяцев засчитаны, а какие нет и почему (GET /api/my/deals,
// как раздел «Мои сделки» в разделе «Отзывы и сделки» сайта). Причины пишет сервер (lib/rep-check.js) — одни для всех.
struct MyDealsView: View {
    @EnvironmentObject private var nav: Nav
    @State private var d: MyDeals?
    @State private var error: String?
    @State private var tab = "all"

    private static let tabs = [("all", "Все"), ("counted", "Засчитаны"), ("off", "Не засчитаны"), ("review", "На проверке")]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageCover(title: "Мои сделки", sub: "За 12 месяцев: засчитаны или нет — и почему", icon: "list.bullet.rectangle.fill", tone: .blue)
                if let d {
                    chips(d.counts)
                    let list = d.items.filter(inTab)
                    if list.isEmpty {
                        Text(d.items.isEmpty ? "Подтверждённых сделок пока нет. Они появятся, когда вы и покупатель нажмёте «Сделка состоялась» в чате." : "Здесь пусто")
                            .font(.on(14.5)).foregroundStyle(T.muted).padding(.vertical, 20)
                    }
                    VStack(spacing: 0) { ForEach(list) { row($0) } }
                    Label("Причины видите только вы. Покупатели видят уровень и число засчитанных сделок.", systemImage: "info.circle")
                        .font(.on(13.5)).foregroundStyle(T.text2)
                        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.accentSoft))
                } else if let error {
                    LoadFailed(error: error) { await load() }
                } else {
                    LoadingView()
                }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .sitePage()
        .task { await load() }
        .refreshable { await load() }
    }

    private func inTab(_ x: MyDeal) -> Bool {
        tab == "all" || x.status == tab || (tab == "off" && x.status == "removed") || (tab == "review" && x.status == "wait")
    }

    private func chips(_ c: MyDeals.Counts) -> some View {
        let n = ["all": c.all, "counted": c.counted, "off": c.off, "review": c.review]
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Self.tabs, id: \.0) { k, title in
                    let on = tab == k
                    Button { tab = k; Haptic.soft() } label: {
                        HStack(spacing: 6) {
                            Text(title).font(.on(14, .semibold))
                            Text("\(n[k] ?? 0)").font(.on(14, .bold)).opacity(0.7)
                        }
                        .foregroundStyle(on ? .white : T.text2)
                        .padding(.horizontal, 13).frame(height: 34)
                        .background(Capsule().fill(on ? T.accentFill : T.surface))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }

    private func row(_ x: MyDeal) -> some View {
        let st: (String, TagTone) = switch x.status {
        case "counted": ("Засчитана", .ok)
        case "wait": ("Засчитается", .wait)
        case "review": ("На проверке", .wait)
        case "removed": ("Снята", .off)
        default: ("Не засчитана", .off)
        }
        let note = !x.reason.isEmpty ? x.reason : x.`repeat` ? "**Повторная покупка** — уже покупал(а) у вас" : x.newBuyer ? "**Новый покупатель** — засчитано сразу" : ""
        return Button { nav.push(.chat(x.conversationId)) } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    Text(x.title.isEmpty ? "Объявление удалено" : x.title).font(.on(15, .bold)).foregroundStyle(T.text).lineLimit(1)
                    Spacer(minLength: 6)
                    StatusTag(tag: st)
                }
                Text("\(x.buyer.name) · \(Fmt.day(x.at))").font(.on(13)).foregroundStyle(T.muted)
                if !note.isEmpty {
                    Text(LocalizedStringKey(note)).font(.on(13)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 11).padding(.vertical, 9).frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(T.sunken))
                        .padding(.top, 4)
                }
            }
            .padding(.vertical, 12)
            .overlay(alignment: .bottom) { T.line.frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func load() async {
        do { d = try await API.shared.get("/api/my/deals"); error = nil }
        catch is CancellationError {} catch { if d == nil { self.error = error.userMessage() } }
    }
}

// MARK: - Ответ сервера (GET /api/my/deals)

struct MyDeals: Decodable {
    struct Counts: Decodable { let all: Int; let counted: Int; let off: Int; let review: Int }
    let items: [MyDeal]
    let counts: Counts
}

struct MyDeal: Decodable, Identifiable {
    struct Buyer: Decodable { let id: Int; let name: String }
    let id: Int
    let conversationId: Int
    let title: String
    let at: Double
    let buyer: Buyer
    /// counted | wait | review | off | removed
    let status: String
    let reason: String
    let `repeat`: Bool
    let newBuyer: Bool
}

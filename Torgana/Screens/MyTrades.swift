import SwiftUI

// Свои «Отзывы и сделки» (вкладка профиля, /profile/reviews — renderMyTrades сайта). 21.12: отзывы обо мне (с ответом
// продавца и сбросом оценки за накрутку — его видит только сам продавец), «Мои сделки» (1.77.0: засчитаны или нет и
// почему), жалобы по сделкам — на меня и мои.
struct MyTradesPanel: View {
    @EnvironmentObject private var nav: Nav
    @State private var d: MyTrades?
    @State private var error: String?
    @State private var replyTo: DealIssue?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let d {
                if let me = AppState.shared.me { ReviewsPanel(userId: me.id, mine: true) }
                Button { nav.push(.myDeals) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "list.bullet.rectangle").font(.system(size: 16, weight: .semibold)).foregroundStyle(T.accent).frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Мои сделки").font(.on(15.5, .bold)).foregroundStyle(T.text)
                            Text("Какие засчитаны, а какие нет — и почему").font(.on(13)).foregroundStyle(T.muted)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.faint)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.raised))
                }
                .buttonStyle(.plain)
                if !d.against.isEmpty || !d.mine.isEmpty { issues(d) }
            } else if let error {
                LoadFailed(error: error) { await load() }
            } else {
                LoadingView()
            }
        }
        .task { await load() }
        .sheet(item: $replyTo) { x in
            TextAskSheet(title: "Ваше объяснение", text: "Увидит только модератор. Ответить можно один раз.", placeholder: "Как всё было") { text in
                _ = try await API.shared.post("/api/issues/\(x.id)/reply", ["text": text], as: JSONValue.self)
                AppState.shared.show("Отправлено модератору")
                await load()
            }
        }
    }

    // Жалобы по сделкам (.tr-issues сайта).
    private func issues(_ d: MyTrades) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Жалобы по сделкам").font(.on(18, .bold)).foregroundStyle(T.text).padding(.top, 8)
            ForEach(d.against) { issueRow($0, mine: false) }
            ForEach(d.mine) { issueRow($0, mine: true) }
        }
    }

    private func issueRow(_ x: DealIssue, mine: Bool) -> some View {
        let states: [String: (String, TagTone)] = ["open": ("У модератора", .wait), "confirmed": ("Подтверждена", .bad), "dismissed": ("Не подтвердилась", .ok)]
        let st = states[x.status] ?? ("У модератора", .wait)
        return VStack(alignment: .leading, spacing: 6) {
            StatusTag(tag: (st.0, st.1))
            Text("\(mine ? "Вы пожаловались" : "На вас пожаловались"): \(x.reason ?? "")").font(.on(15, .bold)).foregroundStyle(T.text)
                .fixedSize(horizontal: false, vertical: true)
            Text(["«\(x.title ?? "")»", Fmt.dayTime(x.at), x.note].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.on(13)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            if let r = x.reply, !r.isEmpty { Text("Ваше объяснение: \(r)").font(.on(13)).foregroundStyle(T.text2) }
            if x.canReply == true {
                Button("Объяснить модератору") { replyTo = x }.buttonStyle(TButton(kind: .soft, height: 40, full: false)).padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(radius: 20, padding: 14)
    }

    private func load() async {
        do { d = try await API.shared.get("/api/my/trades"); error = nil }
        catch is CancellationError {} catch { if d == nil { self.error = error.userMessage() } }
    }
}

// MARK: - Ответ сервера (GET /api/my/trades)

struct MyTrades: Decodable {
    let rep: SellerFacts?
    let against: [DealIssue]
    let mine: [DealIssue]
}

struct DealIssue: Decodable, Identifiable {
    let id: Int
    let title: String?
    let reason: String?
    let status: String
    let reply: String?
    let note: String?
    let at: Double?
    let canReply: Bool?
}

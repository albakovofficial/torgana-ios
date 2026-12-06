import SwiftUI

// Своя репутация (вкладка «Репутация» профиля, /profile/reputation — renderMyRep сайта): как её видят другие,
// задания до следующего уровня, «Как считается», жалобы по сделкам — на меня (можно один раз объясниться) и мои.
struct MyReputationPanel: View {
    @EnvironmentObject private var nav: Nav
    @State private var d: MyRep?
    @State private var error: String?
    @State private var replyTo: RepIssue?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let d {
                RepCard(rep: d.rep)
                tasks(d.next)
                RepHow(level: d.rep?.level ?? 0)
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

    /// Задания до следующего уровня (.rep-tasks): галочка, текст, прогресс «3/5»; телефон и фото — ссылкой в профиль.
    @ViewBuilder private func tasks(_ next: MyRep.Next?) -> some View {
        if let next {
            let done = next.tasks.filter(\.done).count
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    LevelCoin(level: next.level, size: 36)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Задания до уровня").font(.on(12.5)).foregroundStyle(T.muted)
                        Text(next.name).font(.on(17, .heavy)).foregroundStyle(T.text)
                    }
                    Spacer()
                    Text("\(done) из \(next.tasks.count)").font(.on(13, .bold)).foregroundStyle(T.accent)
                        .padding(.horizontal, 10).frame(height: 28).background(Capsule().fill(T.accentSoft))
                }
                .padding(14)
                ForEach(next.tasks, id: \.key) { t in
                    // Телефон и фото — в настройках профиля: невыполненное задание ведёт туда.
                    Group {
                        if !t.done && (t.key == "phone" || t.key == "photo") {
                            Button { nav.push(.settings(.profile)) } label: { taskRow(t, link: true) }.buttonStyle(.plain)
                        } else {
                            taskRow(t, link: false)
                        }
                    }
                    .overlay(alignment: .top) { T.line.opacity(0.6).frame(height: 1).padding(.leading, 50) }
                }
            }
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.card))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(T.line, lineWidth: 1))
        } else {
            HStack(spacing: 12) {
                LevelCoin(level: 3, size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Все задания выполнены").font(.on(12.5)).foregroundStyle(T.muted)
                    Text("Высший уровень").font(.on(17, .heavy)).foregroundStyle(T.text)
                }
                Spacer()
            }
            .panel(radius: 20, padding: 14)
        }
    }

    private func taskRow(_ t: MyRep.Step, link: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark").font(.system(size: 12, weight: .heavy)).foregroundStyle(t.done ? .white : .clear)
                .frame(width: 24, height: 24)
                .background(Circle().fill(t.done ? AnyShapeStyle(T.good) : AnyShapeStyle(T.surface)))
                .overlay(Circle().strokeBorder(t.done ? .clear : T.line, lineWidth: 1.5))
            VStack(alignment: .leading, spacing: 6) {
                Text(t.text).font(.on(14.5, t.done ? .regular : .medium)).foregroundStyle(t.done ? T.muted : T.text)
                    .strikethrough(t.done, color: T.faint).fixedSize(horizontal: false, vertical: true)
                if let need = t.need, need > 0, !t.done {
                    HStack(spacing: 8) {
                        StatTrack(fraction: Double(t.have ?? 0) / Double(need), dark: true)
                        Text("\(t.have ?? 0)/\(need)").font(.on(12, .semibold)).foregroundStyle(T.muted).monospacedDigit()
                    }
                }
            }
            Spacer(minLength: 4)
            if link { Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.faint) }
        }
        .padding(.horizontal, 14).padding(.vertical, 12).contentShape(Rectangle())
    }

    // Жалобы по сделкам (.rep-issues).
    private func issues(_ d: MyRep) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Жалобы по сделкам").font(.on(18, .bold)).foregroundStyle(T.text).padding(.top, 8)
            ForEach(d.against) { issueRow($0, mine: false) }
            ForEach(d.mine) { issueRow($0, mine: true) }
        }
    }

    private func issueRow(_ x: RepIssue, mine: Bool) -> some View {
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
        do { d = try await API.shared.get("/api/my/reputation"); error = nil }
        catch is CancellationError {} catch { if d == nil { self.error = error.userMessage() } }
    }
}

// MARK: - Ответ сервера (GET /api/my/reputation)

struct MyRep: Decodable {
    struct Step: Decodable { let key: String; let text: String; let done: Bool; let have: Int?; let need: Int? }
    struct Next: Decodable { let level: Int; let name: String; let tasks: [Step] }
    let rep: Rep?
    let next: Next?
    let against: [RepIssue]
    let mine: [RepIssue]
}

struct RepIssue: Decodable, Identifiable {
    let id: Int
    let title: String?
    let reason: String?
    let status: String
    let reply: String?
    let note: String?
    let at: Double?
    let canReply: Bool?
}

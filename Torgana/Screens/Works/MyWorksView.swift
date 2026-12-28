import SwiftUI

// «Мои работы» (/profile/works сайта): состояние каждой, порядок, закрепление, цифры за 30 дней. О тарифах здесь ни слова.
struct MyWorksView: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @State private var d: MyWorks?
    @State private var error: String?
    @State private var order = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageCover(title: "Мои работы", icon: "photo.on.rectangle", tone: .teal)
                if let d {
                    if !d.can {
                        EmptyState(icon: "photo.on.rectangle", title: "Портфолио — для услуг", text: "Разместите объявление об услуге, и здесь можно будет показать свои работы.",
                                   button: "Разместить услугу") { nav.open(path: "/new") }
                    } else {
                        if let s = d.stats { stats(s) }
                        if d.items.isEmpty { first } else { head(d); list(d) }
                    }
                } else if let error { LoadFailed(error: error) { await load() } } else { LoadingView() }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .sitePage()
        .onAppear { Task { await load() } }   // вернулись из формы — свежий список
        .refreshable { await load() }
    }

    private func stats(_ s: MyWorks.Stats) -> some View {
        let rows: [(String, Int)] = [("Просмотры работ", s.views), ("«Хочу так же»", s.asks)] + (s.deals.map { [("Сделки", $0)] } ?? [])
        return VStack(alignment: .leading, spacing: 8) {
            Text(s.deals == nil ? "За 30 дней" : "Путь покупателя за 30 дней").font(.on(20, .heavy)).foregroundStyle(T.text).padding(.bottom, 4)
            ForEach(rows, id: \.0) { t, n in
                HStack { Text(t).font(.on(15.5)); Spacer(); Text("\(n)").font(.on(16, .heavy)).monospacedDigit() }
                    .foregroundStyle(T.text).padding(.horizontal, 14).frame(minHeight: 46)
                    .background(alignment: .leading) {
                        GeometryReader { g in T.accentSoft2.frame(width: g.size.width * max(0.015, s.views > 0 ? min(1, CGFloat(n) / CGFloat(s.views)) : 0)) }
                    }
                    .background(T.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .panel(radius: 26, padding: 18)
    }

    private var first: some View {
        VStack(spacing: 10) {
            Image(systemName: "photo.on.rectangle").font(.system(size: 30, weight: .medium)).foregroundStyle(T.accent)
                .frame(width: 76, height: 76).background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(T.accentSoft))
            Text("Покажите, как вы работаете").font(.on(22, .heavy)).foregroundStyle(T.text)
            Text("Клиенты выбирают по примерам. Добавьте фото, срок и стоимость — работа появится в профиле и в объявлениях об этой услуге.")
                .font(.on(15.5)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true)
            Button("Добавить работу") { nav.push(.workForm(nil)) }.buttonStyle(TButton(kind: .accent)).padding(.top, 6)
        }
        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
        .panel(radius: 26, padding: 26)
    }

    private func head(_ d: MyWorks) -> some View {
        let full = d.items.count >= d.limits.works
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("\(d.items.count) из \(d.limits.works)").font(.on(21, .heavy)).foregroundStyle(T.text)
                Spacer()
                if d.items.count > 1 { Button(order ? "Готово" : "Порядок") { withAnimation(.snappy) { order.toggle() }; Haptic.select() }.buttonStyle(TButton(kind: .soft, height: 44, full: false)) }
                if !full && !order { Button { nav.push(.workForm(nil)) } label: { Label("Добавить", systemImage: "plus") }.buttonStyle(TButton(kind: .accent, height: 44, full: false)) }
            }
            if full { Text("Чтобы добавить новую, уберите одну.").font(.on(15)).foregroundStyle(T.muted) }
        }
    }

    private func list(_ d: MyWorks) -> some View {
        VStack(spacing: 8) {
            ForEach(Array(d.items.enumerated()), id: \.element.id) { i, w in row(w, i, d) }
        }
    }

    private func row(_ w: WorkCard, _ i: Int, _ d: MyWorks) -> some View {
        let live = w.status == "active" && w.hidden != true
        let tone: Color = w.hidden == true ? T.muted : w.status == "active" ? T.accent : w.status == "pending" ? T.warn : T.danger
        return HStack(spacing: 8) {
            Button { nav.push(live ? .work(w.id) : .workForm(w.id)) } label: {
                HStack(spacing: 12) {
                    RemoteImage(url: API.shared.media(w.photo)).frame(width: 80, height: 80).background(T.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                        .overlay(alignment: .topLeading) { if w.pinned == true && d.limits.pins > 0 { WorkTag(icon: "pin.fill").scaleEffect(0.86).padding(3) } }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(w.title).font(.on(16, .bold)).foregroundStyle(T.text)
                        Text(w.photosText + (w.video ? ", видео" : "")).font(.on(14)).foregroundStyle(T.muted)
                        HStack(spacing: 6) { Circle().fill(tone).frame(width: 7, height: 7); Text(w.statusText ?? "").font(.on(13.5, .semibold)).foregroundStyle(tone) }
                        if let n = w.note, !n.isEmpty { Text(n).font(.on(14)).foregroundStyle(T.text2) }
                    }
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if order {
                if d.limits.pins > 0, w.status == "active" { round(w.pinned == true ? "pin.fill" : "pin", w.pinned == true ? "Открепить" : "Закрепить", on: w.pinned == true) { act("/api/me/works/\(w.id)/pin", ["on": .bool(w.pinned != true)]) } }
                round("chevron.up", "Выше") { move(i, -1) }.disabled(i == 0).opacity(i == 0 ? 0.35 : 1)
                round("chevron.down", "Ниже") { move(i, 1) }.disabled(i == d.items.count - 1).opacity(i == d.items.count - 1 ? 0.35 : 1)
            } else {
                round("pencil", "Изменить") { nav.push(.workForm(w.id)) }
            }
        }
        .padding(8).padding(.trailing, 4)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.raised))
    }
    private func round(_ icon: String, _ label: String, on: Bool = false, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(on ? T.accent : T.text)
                .frame(width: 40, height: 40).background(Circle().fill(on ? T.accentSoft : T.surface))
        }
        .buttonStyle(.plain).accessibilityLabel(label)
    }

    private func move(_ i: Int, _ by: Int) {
        guard var ids = d?.items.map(\.id), ids.indices.contains(i + by) else { return }
        ids.swapAt(i, i + by)
        withAnimation(.snappy) { d?.items.swapAt(i, i + by) }
        act("/api/me/works/order", ["ids": .array(ids.map { .number(Double($0)) })])
    }
    private func act(_ path: String, _ body: [String: JSONValue]) {
        Haptic.select()
        Task {
            do { let r: MyWorks = try await API.shared.post(path, body); withAnimation(.snappy) { d = r } } catch { app.fail(error); await load() }
        }
    }
    private func load() async {
        do { d = try await API.shared.get("/api/me/works"); error = nil } catch { if d == nil { self.error = error.userMessage() } }
    }
}

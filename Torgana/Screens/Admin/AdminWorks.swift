import SwiftUI

// Модерация → «Работы» (admin-works.js сайта): портфолио мастеров до показа и работы, на которые пожаловались.
struct AdminWorksView: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @State private var items: [AdminWork]?
    @State private var error: String?
    @State private var ask: ReasonAsk?
    @State private var busy: Int?

    private static let fix = ["Телефон, ссылка или QR-код на фото", "Контакты в тексте", "Похоже на чужие фото — покажите свою работу", "Фото не по этой услуге", "Нечёткие фото",
                              "Люди на фото: уберите или подтвердите согласие", "Обещание результата лечения"]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                PageCover(title: "Работы", icon: "photo.on.rectangle", tone: .teal)
                Text("Своя работа и свои фото, без телефонов и ссылок; фото подходят к виду услуги; у медицинских услуг нет «До и после» и обещаний вылечить.")
                    .font(.on(14.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                if let items {
                    if items.isEmpty { EmptyState(icon: "tray", title: "Очередь пуста", text: "Все работы проверены.") }
                    ForEach(items) { card($0) }
                } else if let error { LoadFailed(error: error) { await load() } } else { SkeletonRows(count: 3, image: 64) }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .sitePage()
        .task { await load() }
        .refreshable { await load() }
        .sheet(item: $ask) { a in ReasonSheet(ask: a) { await load() } }
    }

    private func card(_ w: AdminWork) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            WorkMedia(title: w.title, photos: w.photos, ba: w.ba, video: w.video, radius: 18, aspect: 4 / 3)
            Text("\(w.kind) · \(adminAgo(w.at ?? 0))").font(.on(14, .medium)).foregroundStyle(T.muted)
            Text(w.title).font(.on(21, .heavy)).foregroundStyle(T.text)
            Button { nav.push(.admin(.user(w.user.id))) } label: { Text(w.user.name).font(.on(15, .semibold)).foregroundStyle(T.accent).frame(minHeight: 32) }.buttonStyle(.plain)
            if w.dealAsked == true { note("Заказ на Торгане: после одобрения спросим клиента", "person.crop.circle.badge.questionmark", warn: false) }
            if let n = w.reported, n > 0 { note("Жалоб: \(n)" + ((w.reports ?? []).isEmpty ? "" : ". " + (w.reports ?? []).joined(separator: "; ")), "flag.fill", warn: true) }
            ForEach(w.checks, id: \.self) { c in note(c.text, c.kind == "photo" ? "photo" : "exclamationmark.triangle.fill", warn: true) }
            if w.checks.isEmpty { note("Автопроверка: контактов и чужих фото не нашли", "checkmark", warn: false) }
            if let t = w.text, !t.isEmpty { Text(t).font(.on(16)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true) }
            WorkFacts(days: w.days, price: w.price, month: w.done.flatMap(Work.month))
            HStack(spacing: 10) {
                Button(w.status == "active" ? "Нарушений нет" : "Одобрить") { approve(w) }.buttonStyle(TButton(kind: .accent, height: 48))
                Button { ask = ReasonAsk(title: "На исправление", hint: "Работа скроется. Мастер увидит причину и сможет исправить.", url: "/api/admin/works/\(w.id)", ok: "Отправить",
                                         reasons: Self.fix, placeholder: "Что исправить", extra: ["decision": .string("reject")]) } label: { Text("Исправить") }
                    .buttonStyle(TButton(kind: .soft, height: 48))
            }
            .disabled(busy == w.id).padding(.top, 4)
        }
        .panel(radius: 26, padding: 14)
    }
    private func note(_ t: String, _ icon: String, warn: Bool) -> some View {
        Label(t, systemImage: icon).font(.on(14.5, .semibold)).foregroundStyle(warn ? T.warn : T.text2).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12).padding(.vertical, 9).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(warn ? T.warnSoft : T.surface))
    }

    private func approve(_ w: AdminWork) {
        busy = w.id
        Task {
            do { _ = try await API.shared.post("/api/admin/works/\(w.id)", ["decision": "approve"], as: JSONValue.self); Haptic.success(); app.show("Готово"); await load() } catch { app.fail(error) }
            busy = nil
        }
    }
    private func load() async {
        do { let p: AdminWorksPage = try await API.shared.get("/api/admin/works"); items = p.items; error = nil } catch { if items == nil { self.error = error.userMessage() } }
    }
}

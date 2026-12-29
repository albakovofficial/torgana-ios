import SwiftUI

// Действия со своим объявлением — общие для крупной карточки (MyCard) и карточки Архива (ArchiveCard):
// меню «⋯» и окна, которые из него открываются.

/// Какое окно открыто.
struct MyAsk { var delete = false, appeal = false, sale = false, repost = false }

/// Меню «⋯» — как actionSheet сайта, в том же порядке.
struct MyActions: View {
    let l: MyListing
    @ObservedObject var store: MyListingsStore
    @Binding var ask: MyAsk
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var app: AppState

    private var pinned: Bool { app.me?.shop?.pins?.contains(l.id) == true }

    var body: some View {
        let s = l.myStatus
        Button { nav.push(.listing(l.id)) } label: { Label("Открыть объявление", systemImage: "eye") }
        if l.hasStats { Button { nav.push(.listingStats(l.id)) } label: { Label("Статистика", systemImage: "chart.bar") } }
        if !l.final { Button { nav.push(.edit(l.id)) } label: { Label(s == .rejected ? "Исправить" : "Изменить", systemImage: "pencil") } }
        if app.me?.shop?.canSale == true, l.price != nil, [.active, .pending, .scheduled, .archived].contains(s) {
            Button { ask.sale = true } label: { Label(l.sale.map { "Скидка −\($0.pct)%" } ?? "Поставить скидку", systemImage: "percent") }
        }
        if s == .active {
            Button { Task { await store.toArchive(l, sold: true) } } label: { Label("Отметить «Продано»", systemImage: "checkmark.circle") }
            Button { Task { await store.toArchive(l, sold: false) } } label: { Label("Снять с публикации", systemImage: "archivebox") }
        }
        if s == .sold || s == .archived {
            Button { ask.repost = true } label: { Label("Опубликовать снова", systemImage: "arrow.clockwise") }
        }
        if s == .scheduled {
            Button { Task { await store.setStatus(l, .active, "Опубликовано") } } label: { Label("Опубликовать сейчас", systemImage: "arrow.up.circle") }
            Button { Task { await store.setStatus(l, .archived, "Публикация отменена") } } label: { Label("Не публиковать", systemImage: "pause.circle") }
        }
        if s == .rejected && !l.final && l.appealAt == nil && (l.appealReply ?? "").isEmpty {
            Button { ask.appeal = true } label: { Label("Подать апелляцию", systemImage: "bubble.left") }
        }
        if s == .active {
            ShareButton(url: API.shared.url("/l/\(l.id)"), title: l.title, note: [l.priceText, l.city ?? ""].filter { !$0.isEmpty }.joined(separator: ", "), inMenu: true) {
                Label("Поделиться", systemImage: "square.and.arrow.up")
            }
            if app.me?.shop?.canPin == true {
                Button { Task { await store.pin(l, !pinned) } } label: {
                    Label(pinned ? "Открепить с витрины" : "Закрепить на витрине", systemImage: pinned ? "pin.slash" : "pin")
                }
            }
        }
        Divider()
        Button(role: .destructive) { ask.delete = true } label: { Label("Удалить", systemImage: "trash") }
    }
}

struct MyAskSheets: ViewModifier {
    let l: MyListing
    @ObservedObject var store: MyListingsStore
    @Binding var ask: MyAsk

    func body(content: Content) -> some View {
        content
            .confirmationDialog("Удалить объявление?", isPresented: $ask.delete, titleVisibility: .visible) {
                Button("Удалить", role: .destructive) { Task { await store.delete(l) } }
            } message: {
                Text("Объявление пропадёт с сайта, вернуть его нельзя. Переписки с покупателями сохранятся — в них будет пометка «Объявление удалено».")
            }
            .sheet(isPresented: $ask.sale) { SaleSheet(l: l) { store.setSale(l.id, $0) } }
            .sheet(isPresented: $ask.appeal) {
                TextAskSheet(title: "Апелляция", text: "Объясните, почему решение модерации стоит пересмотреть. Апелляцию рассмотрит человек.",
                             placeholder: "Например: на фото именно этот товар, вот ещё детали…", min: 10) { try await store.appeal(l, $0) }
            }
            .sheet(isPresented: $ask.repost) { RepostSheet(item: l.repost) { await store.load() } }
    }
}

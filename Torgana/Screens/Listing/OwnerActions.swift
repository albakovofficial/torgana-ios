import SwiftUI

// Своё объявление (карточка автора сайта, listing.js 1.22): главное действие крупно — «Опубликовать снова» или
// «Опубликовать сейчас», «Редактировать» («Исправить» у отклонённого); остальное плитками (.own-acts) —
// «Статистика», «Продано или снять» (RemoveSheet), «Не публиковать»; «Удалить объявление» — тихой ссылкой внизу.
struct OwnerActions: View {
    let l: Listing
    let removal: RemoveItem
    /// Прокрутить страницу к выбору цвета и размера.
    let showVariants: () -> Void
    let changed: () async -> Void
    @EnvironmentObject private var nav: Nav
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var askDelete = false
    @State private var repost = false
    @State private var remove = false

    private struct Tile: Identifiable { let id: String; let icon: String; let title: String; let run: () -> Void }

    private var tiles: [Tile] {
        let s = MyStatus(rawValue: l.status ?? "") ?? .archived
        var t: [Tile] = []
        if [.active, .sold, .archived].contains(s) { t.append(Tile(id: "stats", icon: "chart.bar", title: "Статистика") { nav.push(.listingStats(l.id)) }) }
        if s == .active {
            t.append(Tile(id: "remove", icon: "checkmark.circle", title: "Продано или снять") { remove = true })
        }
        if s == .scheduled { t.append(Tile(id: "cancel", icon: "pause.circle", title: "Не публиковать") { set(.archived, "Публикация отменена") }) }
        if s == .sold || (s == .archived && !l.expired) {
            t.append(Tile(id: "again", icon: "arrow.clockwise", title: "Опубликовать снова") { repost = true })
        }
        return t
    }

    var body: some View {
        VStack(spacing: 10) {
            if l.expired {
                Button { repost = true } label: { Label("Опубликовать снова", systemImage: "arrow.clockwise") }
                    .buttonStyle(TButton(kind: .accent, height: 58))
            }
            if l.status == "scheduled" {
                Button("Опубликовать сейчас") { set(.active, "Опубликовано") }.buttonStyle(TButton(kind: .accent, height: 58))
            }
            if l.rejectFinal != true {
                Button { nav.push(.edit(l.id)) } label: { Label(l.status == "rejected" ? "Исправить" : "Редактировать", systemImage: "pencil") }
                    .buttonStyle(TButton(kind: .dark, height: 58))
            }
            let list = tiles
            if !list.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: list.count == 1 ? 1 : list.count % 3 == 0 ? 3 : 2), spacing: 8) {
                    ForEach(list) { t in
                        Button(action: t.run) {
                            VStack(spacing: 6) {
                                Image(systemName: t.icon).font(.system(size: 19, weight: .regular))
                                Text(t.title).font(.on(13, .semibold)).multilineTextAlignment(.center).lineLimit(2)
                            }
                            .foregroundStyle(T.text)
                            .frame(maxWidth: .infinity, minHeight: 74)
                            .padding(.horizontal, 6)
                            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.sunken))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Button { askDelete = true } label: { Label("Удалить объявление", systemImage: "trash").font(.on(14.5, .semibold)).foregroundStyle(T.danger) }
                .buttonStyle(.plain).padding(.top, 4)
        }
        .disabled(busy)
        .sheet(isPresented: $remove) { RemoveSheet(item: removal, oneVariant: showVariants, done: changed) }
        #if DEBUG
        .task {   // снимки CI: «/l/…#sheet-sold», «…#sheet-sold-who», «…#sheet-sold-done»
            guard UserDefaults.standard.string(forKey: "sheet")?.hasPrefix("sold") == true, l.status == "active" else { return }
            try? await Task.sleep(for: .seconds(1)); remove = true
        }
        #endif
        .sheet(isPresented: $repost) {
            RepostSheet(item: .init(id: l.id, title: l.title, price: Fmt.price(l.price, unit: l.priceUnit), status: MyStatus(rawValue: l.status ?? "") ?? .archived, expired: l.expired,
                                    createdAt: l.createdAt, expiresAt: l.expiresAt, renewAt: l.renewAt, autoRenew: l.autoRenew == true), done: changed)
        }
        .confirmationDialog("Удалить объявление?", isPresented: $askDelete, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                Task { if await MyListingsStore.delete(l.id) { dismiss() } }
            }
        } message: {
            Text("Объявление пропадёт с сайта, вернуть его нельзя. Переписки с покупателями сохранятся — в них будет пометка «Объявление удалено».")
        }
    }

    private func set(_ s: MyStatus, _ done: String) {
        busy = true
        Task {
            if await MyListingsStore.setStatus(l.id, s, done) { await changed() }
            busy = false
        }
    }
}

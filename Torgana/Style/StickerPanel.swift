import SwiftUI

/// Стикеры под полем ввода: наборы внизу, нажатие — отправить. Набора ещё нет — его можно посмотреть.
struct StickerPanel: View {
    /// Последний открытый набор — помним до закрытия приложения.
    @MainActor static var last = "tag"
    let send: (String) -> Void
    @EnvironmentObject private var nav: Nav
    @ObservedObject private var store = StyleStore.shared
    @State private var pack = StickerPanel.last

    private var sets: [StyleItem] { StyleItem.list(.st).filter { !$0.isSeason || store.seasonOpen || store.has($0) } }
    var body: some View {
        let x = StyleItem.of(.st, pack)
        VStack(spacing: 8) {
            if store.has(x) {
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 4), spacing: 4) {
                        ForEach(Stickers.sets[pack] ?? [], id: \.self) { s in Button { send(s) } label: { StickerView(id: s, size: 82) }.buttonStyle(PressStyle()) }
                    }
                    .padding(.horizontal, 10)
                }
                .scrollIndicators(.hidden)
            } else {
                VStack(spacing: 10) {
                    HStack(spacing: 6) { ForEach((Stickers.sets[pack] ?? []).prefix(3), id: \.self) { StickerView(id: $0, size: 92) } }
                    Text("Набора «\(x.title)» пока нет в коллекции").font(.on(14)).foregroundStyle(T.muted)
                    Button("Посмотреть набор") { nav.push(.tryOn(.st, pack)) }.buttonStyle(TButton(kind: .tint, height: 40, full: false))
                }
                .frame(maxHeight: .infinity)
            }
            HStack(spacing: 8) {
                ForEach(sets) { s in
                    Button { pack = s.item; StickerPanel.last = s.item; Haptic.select() } label: {
                        StickerView(id: s.item == "tag" ? "hi" : (Stickers.sets[s.item]?.first ?? "hi"), size: 40, still: true).frame(width: 54, height: 46)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(pack == s.item ? T.accentSoft : .clear))
                            .overlay(alignment: .topTrailing) { if !store.has(s) { Image(systemName: "lock.fill").font(.system(size: 9, weight: .bold)).foregroundStyle(T.muted).frame(width: 18, height: 18).background(Circle().fill(T.surface2)) } }
                    }
                    .buttonStyle(.plain).accessibilityLabel("Набор «\(s.title)»").accessibilityAddTraits(pack == s.item ? .isSelected : [])
                }
                Spacer()
            }
            .padding(.horizontal, 12)
        }
        .padding(.bottom, 6).frame(height: 276)
        .task { if store.my == nil { await store.load() } }
    }
}

/// Эффект сделки в переписке показываем один раз на каждую сделку.
@MainActor
enum DealFx {
    private static let key = "deal-fx-seen"
    static func first(_ conv: Int) -> Bool {
        var seen = UserDefaults.standard.array(forKey: key) as? [Int] ?? []
        guard !seen.contains(conv) else { return false }
        seen.append(conv); UserDefaults.standard.set(Array(seen.suffix(300)), forKey: key)
        return true
    }
}

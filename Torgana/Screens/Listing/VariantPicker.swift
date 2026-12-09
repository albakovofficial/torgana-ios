import SwiftUI

/// Что выбрано на странице объявления: цвет (номер в списке) и значение оси («M», «256 ГБ»).
struct VariantPick: Equatable {
    var item = 0
    var size: String?

    /// Сначала — первый цвет, где что-то есть в наличии; у цвета одно значение — оно и выбрано.
    static func initial(_ v: ListingVariants, owner: Bool) -> VariantPick {
        var p = VariantPick(item: max(0, v.items.firstIndex(where: \.inStock) ?? 0))
        p.autoSize(v, owner: owner)
        return p
    }

    mutating func autoSize(_ v: ListingVariants, owner: Bool) {
        let ok = v.items[safe: item]?.sizes.filter { owner || $0.inStock } ?? []
        size = ok.count == 1 ? ok[0].v : nil
    }

    /// Для сообщения продавцу: «Бежевый, S».
    func text(_ v: ListingVariants) -> String {
        guard let it = v.items[safe: item] else { return "" }
        let s = size.flatMap { k in it.sizes.first { $0.v == k } }.map(v.caption)
        return [it.color.isEmpty ? nil : it.color, s].compactMap { $0 }.joined(separator: ", ")
    }
}

// Выбор цвета и размера (сайт 1.70.0, listing-variants.js): цвет — фото-плашками (листает галерею к своим фото),
// размер — плашками, «нет в наличии» — зачёркнут. Автору — «Нет в наличии» / «Снова в наличии» сразу, без проверки.
struct VariantPicker: View {
    let listingId: Int
    let owner: Bool
    @Binding var variants: ListingVariants
    @Binding var pick: VariantPick
    /// Выбрали цвет — показать его первое фото.
    let onColor: (String) -> Void

    @EnvironmentObject private var app: AppState
    @State private var saving = false

    private var item: VariantItem? { variants.items[safe: pick.item] }
    private var size: VariantSize? { pick.size.flatMap { k in item?.sizes.first { $0.v == k } } }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if variants.named, let item {
                VStack(alignment: .leading, spacing: 10) {
                    caption("Цвет", item.color + (item.inStock ? "" : " · нет в наличии"))
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(Array(variants.items.enumerated()), id: \.offset) { i, it in colorButton(it, i) }
                        }
                        .padding(3)
                    }
                    .padding(-3)
                }
            }
            if let item {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 0) {
                        caption(variants.axis.label, size.map(variants.caption))
                        if let size, size.inStock, let q = size.qty {
                            // 9.12: остаток — автор видит всегда, покупатель — когда осталось мало (до 5 шт.)
                            if owner { Text(" · на складе \(q) шт.").font(.on(15)).foregroundStyle(T.muted) }
                            else if q <= 5 { Text(" · осталось \(q) шт.").font(.on(15, .bold)).foregroundStyle(T.hot) }
                        }
                    }
                    FlowLayout(spacing: 8) {
                        ForEach(item.sizes) { s in sizeButton(s) }
                    }
                }
            }
            if owner, let size { stockButton(size) }
        }
        .animation(.snappy(duration: 0.2), value: pick)
    }

    private func caption(_ title: String, _ value: String?) -> some View {
        (Text(title) + Text(value == nil ? "" : ": ") + Text(value ?? "").font(.on(15, .semibold)).foregroundColor(T.text))
            .font(.on(15)).foregroundStyle(T.muted)
    }

    // Цвет: первое фото цвета плашкой 56×56; фото нет — кружок.
    private func colorButton(_ it: VariantItem, _ i: Int) -> some View {
        let on = i == pick.item
        let off = !it.inStock && !owner
        return Button {
            guard !on else { return }
            Haptic.select()
            pick.item = i
            pick.autoSize(variants, owner: owner)
            if let p = it.photos?.first { onColor(p) }
        } label: {
            Group {
                if let p = it.photos?.first {
                    RemoteImage(url: API.shared.media(p)).frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.surface))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? T.accent : .clear, lineWidth: 2.5).padding(-3))
                } else {
                    Swatch(color: it.color, size: 36)
                        .overlay(Circle().strokeBorder(on ? T.accent : .clear, lineWidth: 2.5).padding(-4))
                        .padding(4)
                }
            }
            .opacity(off ? 0.45 : 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(it.color + (off ? ", нет в наличии" : ""))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // Размер: плашка 52×46; своя цена (не общая) — подписью; нет в наличии — зачёркнут и серым.
    private func sizeButton(_ s: VariantSize) -> some View {
        let on = s.v == pick.size
        let own = s.price.flatMap { $0 != variants.base ? $0 : nil }
        return Button {
            if !s.inStock && !owner { app.show("\(variants.caption(s)) — нет в наличии"); return }
            Haptic.select()
            pick.size = on ? nil : s.v
        } label: {
            VStack(spacing: 1) {
                Text(variants.caption(s)).font(.on(15, .semibold)).strikethrough(!s.inStock)
                if let own { Text(Fmt.price(own)).font(.on(11.5)).opacity(0.75) }
            }
            .foregroundStyle(on ? T.onInk : s.inStock ? T.text : T.muted)
            .padding(.horizontal, 12)
            .frame(minWidth: 52, minHeight: 46)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(on ? T.ink : s.inStock ? T.card : T.surface))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on || !s.inStock ? .clear : T.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(variants.caption(s) + (s.inStock ? "" : ", нет в наличии") + (own.map { ", \(Fmt.price($0))" } ?? ""))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func stockButton(_ s: VariantSize) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { Task { await setStock(s) } } label: {
                HStack(spacing: 8) {
                    if saving { ProgressView() } else { Image(systemName: s.inStock ? "pause.circle" : "arrow.clockwise") }
                    Text(s.inStock ? "Нет в наличии" : "Снова в наличии")
                }
            }
            .buttonStyle(TButton(kind: .soft, height: 50))
            .disabled(saving)
            Text("Сразу, без проверки модератором. Покупатели увидят \(variants.axis.label.lowercased()) зачёркнутым.")
                .font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
        }
    }

    private struct StockResult: Decodable { let variants: ListingVariants? }

    private func setStock(_ s: VariantSize) async {
        guard let item else { return }
        saving = true
        defer { saving = false }
        let body: [String: JSONValue] = ["color": .string(item.color), "size": .string(s.v), "out": .bool(s.inStock)]
        do {
            let r: StockResult = try await API.shared.post("/api/listings/\(listingId)/stock", body)
            if let v = r.variants { variants = v }
            Haptic.success()
            app.show(s.inStock ? "Отмечено: нет в наличии" : "Снова в наличии")
        } catch {
            app.fail(error)
        }
    }
}

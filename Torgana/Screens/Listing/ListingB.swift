import SwiftUI

// 1.110.0: страница объявления — вариант B «Витрина» (холст 17.12, утверждено; сайт — .lb в listing.js).

/// Цена, название, место и время, плашки «Доставка / Торг» — по центру под фото.
struct ListingHead: View {
    let l: Listing
    let price: String
    let was: String?
    let sale: Sale?
    let tags: [(String, String)]
    let place: String
    var editPrice: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 8) {
            if l.price == nil && l.variants == nil {
                Text("Цена договорная").font(.on(30, .heavy)).foregroundStyle(T.text).kerning(-0.8)
            } else {
                Text(price).font(.on(40, .heavy)).foregroundStyle(sale == nil ? T.text : T.sale).kerning(-1.6).minimumScaleFactor(0.6).lineLimit(1)
            }
            if let sale, let was { HStack(spacing: 10) { OldPrice(text: was, size: 17); SaleChip(sale: sale) } }
            if let editPrice { Button("Изменить цену", action: editPrice).font(.on(14, .semibold)).foregroundStyle(T.accent).buttonStyle(QuietStyle()) }
            Text(l.title).font(.on(19, .medium)).foregroundStyle(T.text).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Text(place).font(.on(13.5)).foregroundStyle(T.muted).multilineTextAlignment(.center)
            if !tags.isEmpty {
                FlowLayout(spacing: 8) {
                    ForEach(tags, id: \.1) { t in
                        HStack(spacing: 6) {
                            Image(systemName: t.0).font(.system(size: 13, weight: .semibold)).accessibilityHidden(true)
                            Text(t.1).font(.on(13.5, .semibold))
                        }
                        .foregroundStyle(t.1 == "Торг уместен" ? T.good : T.text2)
                        .padding(.horizontal, 12).frame(height: 32)
                        .background(Capsule().fill(T.raised))
                    }
                }
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Главные характеристики одной белой лентой: значение крупно, подпись мелко.
struct SpecRibbon: View {
    let specs: [Spec]
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(specs.enumerated()), id: \.offset) { i, s in
                VStack(spacing: 3) {
                    Text(s.value ?? "").font(.on(16.5, .bold)).foregroundStyle(T.text).multilineTextAlignment(.center)
                        .lineLimit(2).minimumScaleFactor(0.8)   // 21.12: длинное («Провод высоковольтный 1533695») — в две строки, не «…»
                    Text((s.label ?? "").lowercased()).font(.on(12)).foregroundStyle(T.muted).lineLimit(1)
                }
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .leading) { if i > 0 { T.line.frame(width: 1, height: 30) } }
            }
        }
        .padding(.vertical, 16)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.raised))
        .accessibilityElement(children: .combine)
    }
}

/// «Описание» белой карточкой; длинное — свёрнуто до 4 строк, «Развернуть».
struct DescCard: View {
    let text: String
    var edit: (() -> Void)? = nil
    @State private var open = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Описание").font(.on(20, .bold)).foregroundStyle(T.text)
                Spacer()
                if let edit { Button("Изменить", action: edit).font(.on(15, .semibold)).foregroundStyle(T.accent).buttonStyle(QuietStyle()) }
            }
            Text(text).font(.on(16)).foregroundStyle(T.text).lineSpacing(5).lineLimit(open ? nil : 4).textSelection(.enabled)
            if text.count > 160 {
                Button { withAnimation(.snappy) { open.toggle() } } label: {
                    HStack(spacing: 4) { Text(open ? "Свернуть" : "Развернуть"); Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 12, weight: .bold)) }
                }
                .font(.on(15, .semibold)).foregroundStyle(T.accent).buttonStyle(.plain)
            }
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(T.raised))
    }
}

/// «Ещё о товаре»: остальные характеристики строками; рядом — раздел.
struct MoreSpecs: View {
    let path: String
    let specs: [Spec]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Ещё о товаре").font(.on(20, .bold)).foregroundStyle(T.text)
                if !path.isEmpty { Text(path).font(.on(13)).foregroundStyle(T.muted).lineLimit(1) }
            }
            .padding(.bottom, 4)
            ForEach(Array(specs.enumerated()), id: \.offset) { i, s in
                HStack(alignment: .firstTextBaseline) {
                    Text(s.label ?? "").font(.on(15)).foregroundStyle(T.muted)
                    Spacer(minLength: 12)
                    Text(s.value ?? "").font(.on(15, .semibold)).foregroundStyle(T.text).multilineTextAlignment(.trailing)
                }
                .padding(.vertical, 13)
                .overlay(alignment: .top) { if i > 0 { T.line.frame(height: 1) } }
            }
        }
        .padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 6)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(T.raised))
    }
}

/// Одна строка про безопасность вместо двух плашек.
struct SafetyLine: View {
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "checkmark.shield").font(.system(size: 16, weight: .semibold)).foregroundStyle(T.accent)
            Text("Переписывайтесь в чате Торганы. Не переходите в мессенджеры, не называйте коды из СМС и не платите по ссылке.")
                .font(.on(13)).foregroundStyle(T.muted).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 6)
    }
}

/// Плавающая капсула над нижним меню: цена, «Своя цена» (если торг уместен) и «Написать».
/// Владелец 19.12: цена с единицей («800 000 ₽ / сутки») обрезалась и упиралась в кнопку. Единица — второй строкой
/// («за сутки»); а если и сама цена не помещается, «Написать» сжимается до иконки.
struct ListingDock: View {
    let price: String
    /// «мес», «сутки», «час»… — в цену не входит, пишется под ней.
    var unit: String? = nil
    let note: String?
    let offer: Bool
    let writing: Bool
    let onOffer: () -> Void
    let onWrite: () -> Void
    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(compact: false)
            row(compact: true)
        }
        .padding(.leading, 20).padding(.trailing, 8)
        .frame(height: 68)
        .background(Capsule().fill(T.raised))   // мягкий стиль: капсула из того же материала
    }

    private var unitNote: String? {
        guard let unit, !unit.isEmpty else { return nil }
        switch unit {
        case "мес": return "за месяц"
        case "шт": return "за штуку"
        default: return "за \(unit)"
        }
    }

    private func row(compact: Bool) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(price).font(.on(20, .heavy)).foregroundStyle(T.text).kerning(-0.6).lineLimit(1).minimumScaleFactor(compact ? 0.7 : 1)
                if let unitNote { Text(unitNote).font(.on(12, .semibold)).foregroundStyle(T.muted).lineLimit(1) }
                else if let note { Text(note).font(.on(12, .semibold)).foregroundStyle(T.good).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if offer {
                Button(action: onOffer) {
                    Text("Торг").font(.on(16, .bold)).foregroundStyle(T.accent).fixedSize()
                        .padding(.horizontal, 16).frame(height: 52).background(Capsule().fill(T.btnTint))
                }
                    .buttonStyle(.plain).accessibilityLabel("Предложить свою цену")
            }
            Button(action: onWrite) {
                HStack(spacing: 8) {
                    if writing { ProgressView().tint(.white) } else { Image(systemName: "message") }
                    if !compact { Text("Написать").lineLimit(1).fixedSize() }   // 21.12: не «Напис…» — не влезает, станет значком
                }
            }
            .buttonStyle(TButton(kind: .accent, height: 52, full: false))
            .accessibilityLabel("Написать")
            .disabled(writing)
        }
    }
}

/// Фон страницы: голубоватый сверху, ниже — светло-серый (в тёмной теме — обычный фон).
struct ListingBackdrop: View {
    var body: some View {
        T.bg.ignoresSafeArea()   // мягкий стиль: ровный тёплый фон
    }
}

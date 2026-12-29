import SwiftUI

// Плашки в несколько строк.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, maxX: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > width + 0.5 { x = 0; y += row + spacing; row = 0 }
            x += s.width + spacing
            row = max(row, s.height)
            maxX = max(maxX, x - spacing)
        }
        return CGSize(width: min(maxX, width), height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        // 21.12: переносим по той же ширине, что и в sizeThatFits (+0,5 pt на округление). Иначе, когда ряд впритык,
        // bounds.width после округления до пикселя меньше, ряд переносится, а высота посчитана на один ряд —
        // метки наезжали на соседний блок («Отзывы»: «Всё как на фото» под фильтрами).
        let limit = max(proposal.width ?? bounds.width, bounds.width) + 0.5
        var rows: [[(LayoutSubview, CGSize)]] = [[]]
        var x: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > limit { rows.append([]); x = 0 }
            rows[rows.count - 1].append((v, s))
            x += s.width + spacing
        }
        var y = bounds.minY
        for r in rows {
            var x = bounds.minX
            for (v, s) in r { v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s)); x += s.width + spacing }
            y += (r.map(\.1.height).max() ?? 0) + spacing
        }
    }
}

/// Две колонки, ячейки в ряду — одной высоты (grid-auto-rows: 1fr сайта): плитки тем, «главное» документа, числа статистики.
/// Ячейка растягивается по высоте ряда, если её фон — внутри .frame(maxHeight: .infinity).
struct PairGrid<Item, Cell: View>: View {
    let items: [Item]
    var spacing: CGFloat = 10
    @ViewBuilder let cell: (Item) -> Cell

    var body: some View {
        Grid(horizontalSpacing: spacing, verticalSpacing: spacing) {
            ForEach(Array(stride(from: 0, to: items.count, by: 2)), id: \.self) { i in
                GridRow(alignment: .top) {
                    cell(items[i]).gridCellColumns(i + 1 < items.count ? 1 : 2)   // лишняя последняя — на всю ширину, без дыры
                    if i + 1 < items.count { cell(items[i + 1]) }
                }
            }
        }
    }
}

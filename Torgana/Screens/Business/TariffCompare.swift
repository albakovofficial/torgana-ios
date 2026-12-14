import SwiftUI

// «Сравнить все тарифы» под карточкой тарифов (как на сайте 1.94.0): что есть без тарифа, в «Магазине» и в «Про».
// Колонка выбранного в переключателе тарифа подсвечена. Только для информации — в приложении тариф не продаётся.
struct TariffCompare: View {
    let prices: BizPrices?
    let key: String
    @State private var open = false

    /// Строка: название и значения «Без тарифа», «Магазин», «Про»; ✓ — есть, — нет. Без значений — заголовок группы.
    private struct Row: Identifiable {
        let name: String
        var cells: [String] = []
        var id: String { name }
    }

    private var rows: [Row] {
        let budget = Int(prices?.proBudget ?? 0), off = Int(prices?.proDiscount ?? 0)
        return [Row(name: "Без тарифа тоже есть"),
                Row(name: "Объявления, чат и торг", cells: ["✓", "✓", "✓"]),
                Row(name: "Статистика объявления", cells: ["✓", "✓", "✓"]),
                Row(name: "Шаблоны ответов", cells: ["12", "30", "30"]),
                Row(name: "Магазин"),
                Row(name: "Витрина с обложкой", cells: ["—", "✓", "✓"]),
                Row(name: "Значок «Магазин» у имени", cells: ["—", "✓", "✓"]),
                Row(name: "Статистика магазина и Excel", cells: ["—", "✓", "✓"]),
                Row(name: "Скидки на товары", cells: ["—", "✓", "✓"]),
                Row(name: "Только «Про»"),
                Row(name: "Путь покупателя", cells: ["—", "—", "✓"]),
                Row(name: "Сотрудники в чатах", cells: ["—", "—", "до 3"]),
                Row(name: "Автоответ", cells: ["—", "—", "✓"]),
                Row(name: "Закреплённые на витрине", cells: ["—", "—", "3"])]
            + (budget > 0 ? [Row(name: "На продвижение", cells: ["—", "—", "\(Fmt.number(budget)) ₽/мес"])] : [])
            + (off > 0 ? [Row(name: "Реклама над поиском", cells: ["—", "—", "−\(off)%"])] : [])
            + [Row(name: "Поддержка", cells: ["обычная", "обычная", "первыми"])]
    }
    private var lit: Int { key == "pro" ? 2 : 1 }

    var body: some View {
        VStack(spacing: 0) {
            Button { Haptic.tap(); withAnimation(.snappy) { open.toggle() } } label: {
                HStack(spacing: 6) {
                    Text("Сравнить все тарифы").font(.on(15, .semibold)).foregroundStyle(T.text)
                    Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.muted)
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
                .frame(maxWidth: .infinity).frame(height: 50).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(open ? .isSelected : [])
            if open {
                VStack(spacing: 0) {
                    line(Row(name: "", cells: ["Без тарифа", "Магазин", "Про"]), head: true)
                    ForEach(rows) { r in
                        if r.cells.isEmpty {
                            Text(r.name.uppercased()).font(.on(11.5, .bold)).kerning(0.6).foregroundStyle(T.muted)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 6)
                        } else {
                            Divider().overlay(T.line)
                            line(r, head: false)
                        }
                    }
                }
                .padding(.bottom, 6)
                .transition(.opacity)
            }
        }
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.card))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(T.line, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func line(_ r: Row, head: Bool) -> some View {
        HStack(spacing: 0) {
            Text(r.name).font(.on(13.5)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 16).padding(.vertical, 10)
            ForEach(Array(r.cells.enumerated()), id: \.offset) { c, v in
                cell(v, head: head, on: c == lit)
                    .frame(width: 66).frame(maxHeight: .infinity)
                    .background(c == lit ? T.ink.opacity(0.06) : .clear)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func cell(_ v: String, head: Bool, on: Bool) -> some View {
        if head {
            Text(v).font(.on(12, .bold)).foregroundStyle(on ? T.text : T.muted).multilineTextAlignment(.center)
        } else if v == "✓" {
            Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(T.good).accessibilityLabel("есть")
        } else if v == "—" {
            Text("—").font(.on(13.5)).foregroundStyle(T.faint).accessibilityLabel("нет")
        } else {
            Text(v).font(.on(13, on ? .bold : .regular)).foregroundStyle(T.text).multilineTextAlignment(.center).minimumScaleFactor(0.8)
        }
    }
}

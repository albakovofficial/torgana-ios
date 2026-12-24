import SwiftUI

// «Полка раскрывается» (21.12) — выбор подраздела при подаче объявления: под рядом нажатой плитки выдвигается вдавленная
// полка с язычком к плитке — картинка и название раздела, подразделы выпуклыми плашками в две колонки.
struct SubShelf: View {
    let category: Category
    let subs: [Subcategory]
    let selected: String
    let column: Int?                       // столбец выбранной плитки (из трёх) — над ним язычок
    let onPick: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            head
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible(), spacing: 9)], spacing: 9) {
                ForEach(subs) { s in item(s) }
            }
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 16)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(T.sunken))
        .overlay(alignment: .top) { if let column { notch(column) } }
    }

    private var head: some View {
        HStack(spacing: 12) {
            if let img = SectionPic.category(category.id) {
                Image(uiImage: img).resizable().scaledToFit().frame(width: 52, height: 40)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(category.name).font(.on(19, .heavy)).foregroundStyle(T.text)
                Text("Выберите подраздел").font(.on(13, .semibold)).foregroundStyle(T.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 2)
    }

    private func item(_ s: Subcategory) -> some View {
        let on = selected == s.id
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button {
            Haptic.select()
            if !on { onPick(s.id) }
        } label: {
            Text(s.name).font(.on(14, .semibold)).lineLimit(2).multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(on ? T.accent : T.text)
                .padding(.leading, 14).padding(.trailing, 12)
                .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                .background { if on { shape.fill(T.sunken) } else { shape.fill(T.raisedSm) } }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Язычок над столбцом выбранной плитки: ромбик цвета полки, наполовину выглядывает над её верхом.
    private func notch(_ column: Int) -> some View {
        HStack(spacing: 8) {
            ForEach(0..<3, id: \.self) { i in
                Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
                    .overlay {
                        if i == column {
                            RoundedRectangle(cornerRadius: 3, style: .continuous).fill(T.surface)
                                .frame(width: 18, height: 18).rotationEffect(.degrees(45))
                                .shadow(color: T.shDark.opacity(0.5), radius: 1.5, x: 0, y: -1)
                                .mask(Rectangle().frame(width: 30, height: 15).offset(y: -7.5))
                        }
                    }
            }
        }
        .allowsHitTesting(false)
    }
}

import SwiftUI

/// Плитка раздела при подаче объявления (20.12, вариант Б): предмет стоит на плитке и выглядывает за её верх, название снизу;
/// выбранная — вдавлена, с тёмной рамкой. На главной и странице раздела — SectionTile.
struct ShelfTile: View {
    let id: String
    let name: String
    let on: Bool
    private let tile: CGFloat = 84

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        ZStack(alignment: .bottom) {
            Group { if on { shape.fill(T.sunken) } else { shape.fill(T.raisedSm) } }
                .frame(height: tile)
                .overlay(shape.strokeBorder(T.text, lineWidth: on ? 2 : 0))
            VStack(spacing: 4) {
                pic.frame(height: tile - 12, alignment: .bottom)
                Text(name).font(.on(12.5, .bold)).foregroundStyle(T.text).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 4).padding(.bottom, 8)
        }
        .frame(height: tile + 22, alignment: .bottom)
        .contentShape(shape)
    }

    @ViewBuilder private var pic: some View {
        if let img = SectionPic.category(id) {
            Image(uiImage: img).resizable().scaledToFit().padding(.horizontal, 4)
        } else {   // раздел без картинки — прежний значок плиткой
            ToneTile(icon: CatIcon.of(id), tone: CatTone.of(id), size: 50)
        }
    }
}

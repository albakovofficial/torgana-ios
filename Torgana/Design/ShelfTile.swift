import SwiftUI

/// «На полке»: серая плитка раздела с объёмной картинкой (Cat-<id> в Assets, свои 3D-рендеры) — предмет стоит на плитке
/// и выглядывает за её верх, название снизу. Одна плитка на главной (18.12) и при подаче объявления (20.12, вариант Б).
struct ShelfTile: View {
    enum Mark { case accent, ink }   // выбранный: на главной — синяя рамка, при подаче — белая плитка с тёмной рамкой

    let id: String
    let name: String
    let on: Bool
    var mark: Mark = .accent
    var tile: CGFloat = 78

    var body: some View {
        ZStack(alignment: .bottom) {
            // Мягкий стиль: плитка приподнята, выбранная — вдавлена (при подаче — с тёмной рамкой).
            Group {
                if on { RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.sunken) }
                else { RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.raisedSm) }
            }
            .frame(height: tile)
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(T.text, lineWidth: on && mark == .ink ? 2 : 0))
            VStack(spacing: 4) {
                pic.frame(height: tile - 12, alignment: .bottom)
                Text(name).font(.on(12.5, mark == .ink ? .bold : .semibold))
                    .foregroundStyle(on && mark == .accent ? T.accent : T.text).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 4).padding(.bottom, 8)
        }
        .frame(height: tile + 22, alignment: .bottom)
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    @ViewBuilder private var pic: some View {
        let name = "Cat-\(id)"
        if UIImage(named: name) != nil {
            Image(name).resizable().scaledToFit().padding(.horizontal, 4)
        } else {   // раздел без картинки — прежний значок плиткой
            ToneTile(icon: CatIcon.of(id), tone: CatTone.of(id), size: 50)
        }
    }
}

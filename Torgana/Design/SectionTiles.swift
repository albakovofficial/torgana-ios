import SwiftUI

/// Картинки разделов и подразделов — свои объёмные рендеры, те же, что на сайте (/assets/pics, tools/icons3d в репозитории
/// сайта): Resources/Pics/pic-<подраздел>.webp и pic-cat-<раздел>.webp. Раскодированные держим в памяти.
@MainActor
enum SectionPic {
    private static let cache = NSCache<NSString, UIImage>()

    static func category(_ id: String) -> UIImage? { load("pic-cat-\(id)") }
    static func sub(_ id: String) -> UIImage? { load("pic-\(id)") }

    private static func load(_ name: String) -> UIImage? {
        if let hit = cache.object(forKey: name as NSString) { return hit }
        guard let url = Bundle.main.url(forResource: name, withExtension: "webp"),
              let data = try? Data(contentsOf: url), let img = UIImage(data: data, scale: 3) else { return nil }
        let ready = img.preparingForDisplay() ?? img
        cache.setObject(ready, forKey: name as NSString)
        return ready
    }
}

/// Широкая плитка раздела (24.12, владелец; на сайте — .hb-shelf и .sc-t): название слева вверху, под ним число
/// объявлений, предмет справа внизу — виден целиком. Одна на главной и на странице раздела.
struct SectionTile: View {
    let name: String
    let pic: UIImage?
    /// nil — без строки с числом (главная); .some(nil) — число ещё не пришло.
    var count: Int?? = nil
    var on = false
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        VStack(alignment: .leading, spacing: 1) {
            Text(name).font(.on(14, .bold)).foregroundStyle(on ? T.accent : T.text).lineLimit(1).minimumScaleFactor(0.8)
            if let count {
                Text(count.map { Fmt.number($0) } ?? " ").font(.on(12.5)).foregroundStyle(on ? T.accent : T.muted)
                    .contentTransition(.numericText()).animation(.snappy, value: count)
            }
        }
        .padding(.horizontal, 13).padding(.top, 11)
        .frame(width: width, height: height, alignment: .topLeading)
        .background(alignment: .bottomTrailing) {
            if let pic {
                Image(uiImage: pic).resizable().scaledToFit()
                    .frame(width: min(112, width - 30), height: count == nil ? 72 : 74, alignment: .bottomTrailing)
                    .padding(.trailing, 7).padding(.bottom, 6)
                    .accessibilityHidden(true)
            }
        }
        .background(shape.fill(T.raisedSm))
        .overlay { if on { shape.strokeBorder(T.accent, lineWidth: 2.5) } }
        .contentShape(shape)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

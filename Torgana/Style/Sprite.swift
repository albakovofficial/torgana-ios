import SwiftUI

// Объёмные персонажи и кубки: кадры движения лежат одним листом, листает их сама система (Core Animation) — без работы
// процессора на каждый кадр. Маленькие и стоящие — отдельной лёгкой картинкой («-s»).
struct SpriteSheet: Equatable, Sendable {
    let name: String
    let cols: Int
    let count: Int
    var seconds = 2.0      // длина движения
    var rest = 0.0         // пауза на первом кадре
    var rows: Int { (count + cols - 1) / cols }
    func rect(_ i: Int) -> CGRect { CGRect(x: Double(i % cols) / Double(cols), y: Double(i / cols) / Double(rows), width: 1 / Double(cols), height: 1 / Double(rows)) }

    /// Аватарки: пауза между движениями и цвета круга.
    static let avatars: [String: (rest: Double, from: UInt32, to: UInt32)] = [
        "cat": (1.6, 0xFFE3C2, 0xF6B26B), "dog": (0.5, 0xD8EBFF, 0x8FBCEB), "owl": (1.8, 0xE4DDF8, 0xA896E0), "parrot": (1.2, 0xFFE9B8, 0xF2B84B),
        "robot": (1, 0xD5F0EA, 0x7CC8B8), "fox": (1.4, 0xFBE0E4, 0xE99AA8), "panda": (0.8, 0xDDF0D2, 0x9CCB86), "deer": (0, 0xD9ECFA, 0x6FA3CF)]
    static func avatar(_ id: String) -> SpriteSheet { SpriteSheet(name: "ava-\(id)", cols: 8, count: 40, seconds: 3.2, rest: avatars[id]?.rest ?? 1) }
    static func sticker(_ id: String) -> SpriteSheet { Stickers.isLive(id) ? SpriteSheet(name: "st-\(id)", cols: 5, count: 20, seconds: 1.8) : SpriteSheet(name: "st-\(id)", cols: 1, count: 1) }
    static func cup(_ id: String) -> SpriteSheet { SpriteSheet(name: "spin-\(id)", cols: 6, count: 24) }
}

/// Картинки коллекции из приложения: распакованные держим недолго и не больше 160 МБ.
enum StyleImages {
    private nonisolated(unsafe) static let cache: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.totalCostLimit = 160 << 20; return c }()
    static func cached(_ name: String) -> UIImage? { cache.object(forKey: name as NSString) }
    static func load(_ name: String) async -> UIImage? {
        if let c = cached(name) { return c }
        let img = await Task.detached(priority: .userInitiated) { read(name) }.value
        if let img { cache.setObject(img, forKey: name as NSString, cost: Int(img.size.width * img.scale * img.size.height * img.scale * 4)) }
        return img
    }
    private static func read(_ name: String) -> UIImage? { Bundle.main.path(forResource: name, ofType: "webp").flatMap { UIImage(contentsOfFile: $0)?.preparingForDisplay() } }
}

/// Неподвижная картинка коллекции, вписанная целиком (fill — на всё место). VoiceOver её не читает: название есть у кнопки или рядом.
struct StyleImage: View {
    let name: String
    var fill = true
    @State private var img: UIImage?
    var body: some View {
        Group {
            if let i = img ?? StyleImages.cached(name) { Image(uiImage: i).resizable().interpolation(.high).aspectRatio(contentMode: fill ? .fill : .fit).accessibilityHidden(true) } else { Color.clear }
        }
        .task(id: name) { img = await StyleImages.load(name) }
    }
}

struct Sprite: UIViewRepresentable {
    let sheet: SpriteSheet
    var playing = true
    /// Стоящий кадр (кубок поворачивают пальцем).
    var index = 0
    /// Один оборот при появлении.
    var entrance = false
    func makeUIView(context: Context) -> SpriteUIView { let v = SpriteUIView(); v.isUserInteractionEnabled = false; return v }
    func updateUIView(_ v: SpriteUIView, context: Context) { v.show(sheet, playing: playing && sheet.count > 1, index: index, entrance: entrance) }
}

final class SpriteUIView: UIView {
    private let pic = CALayer()
    private var sheet: SpriteSheet?
    private var job: Task<Void, Never>?
    private var entered = false

    override init(frame: CGRect) { super.init(frame: frame); pic.contentsGravity = .resizeAspect; pic.minificationFilter = .trilinear; layer.addSublayer(pic) }
    required init?(coder: NSCoder) { nil }
    override func layoutSubviews() { super.layoutSubviews(); CATransaction.begin(); CATransaction.setDisableActions(true); pic.frame = bounds; CATransaction.commit() }

    func show(_ s: SpriteSheet, playing: Bool, index: Int, entrance: Bool) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        pic.contentsRect = s.rect(((index % s.count) + s.count) % s.count)
        if sheet?.name != s.name {
            sheet = s; pic.contents = StyleImages.cached(s.name)?.cgImage; job?.cancel()
            if pic.contents == nil {
                job = Task { [weak self] in
                    let img = await StyleImages.load(s.name)
                    guard let self, !Task.isCancelled, self.sheet?.name == s.name else { return }
                    CATransaction.begin(); CATransaction.setDisableActions(true); self.pic.contents = img?.cgImage; CATransaction.commit()
                    if entrance { self.enter(s) }
                }
            }
        }
        CATransaction.commit()
        if entrance, pic.contents != nil { enter(s) }
        let calm = UIAccessibility.isReduceMotionEnabled
        if playing, !calm { if pic.animation(forKey: "play") == nil { pic.add(movie(s), forKey: "play") } } else { pic.removeAnimation(forKey: "play") }
    }
    /// Оборот с замедлением: начало каждого кадра — где плавная кривая проходит его номер.
    private func enter(_ s: SpriteSheet) {
        guard !entered, !UIAccessibility.isReduceMotionEnabled else { return }
        entered = true
        let a = CAKeyframeAnimation(keyPath: "contentsRect")
        a.values = (0..<s.count).map { NSValue(cgRect: s.rect($0)) }
        a.keyTimes = (0...s.count).map { NSNumber(value: 1 - pow(1 - Double($0) / Double(s.count), 1.0 / 3)) }
        a.calculationMode = .discrete; a.duration = 1.5
        pic.add(a, forKey: "enter")
    }
    private func movie(_ s: SpriteSheet) -> CAAnimation {
        let a = CAKeyframeAnimation(keyPath: "contentsRect"), all = s.seconds + s.rest, part = s.seconds / all
        var values = (0..<s.count).map { NSValue(cgRect: s.rect($0)) }, times = (0..<s.count).map { NSNumber(value: Double($0) / Double(s.count) * part) }
        if s.rest > 0 { values.append(NSValue(cgRect: s.rect(0))); times.append(NSNumber(value: part)) }
        times.append(1)
        a.values = values; a.keyTimes = times; a.calculationMode = .discrete; a.duration = all; a.repeatCount = .infinity; a.isRemovedOnCompletion = false
        return a
    }
}

/// Стикер: живой набор движется, базовый стоит.
struct StickerView: View {
    let id: String
    var size: CGFloat = 148
    var still = false
    var body: some View {
        Group { if still || !Stickers.isLive(id) && size < 90 { StyleImage(name: "st-\(id)-s", fill: false) } else { Sprite(sheet: .sticker(id)) } }
            .frame(width: size, height: size)
            .accessibilityElement().accessibilityLabel("Стикер «\(Stickers.text[id] ?? "")»")
    }
}

/// Лицо 3D-аватарки в круге; маленькая — стоит.
struct AvaFace: View {
    let id: String
    let size: CGFloat
    var body: some View {
        let c = SpriteSheet.avatars[id]
        ZStack {
            LinearGradient(colors: [Color(hex: c?.from ?? 0xDFE3F3), Color(hex: c?.to ?? 0xCDD4EE)], startPoint: .top, endPoint: .bottom)
            if size >= 40 { Sprite(sheet: .avatar(id)) } else { StyleImage(name: "ava-\(id)-s", fill: false) }
        }
        .frame(width: size, height: size).clipShape(Circle())
    }
}

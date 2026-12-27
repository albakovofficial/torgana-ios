import SwiftUI

// Живой рисунок: время идёт, только пока его видно — экран открыт, вкладка выбрана, приложение на переднем плане.
// «Уменьшение движения» в настройках iPhone — рисунок стоит.
private struct TabShownKey: EnvironmentKey { static let defaultValue = true }
extension EnvironmentValues { var tabShown: Bool { get { self[TabShownKey.self] } set { self[TabShownKey.self] = newValue } } }

struct Living<Content: View>: View {
    var fps: Double = 30
    @ViewBuilder let content: (Double) -> Content
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.scenePhase) private var phase
    @Environment(\.tabShown) private var tabShown
    @State private var near = true
    @State private var open = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / fps, paused: calm || !open || !near || !tabShown || phase == .background)) { c in
            content(calm ? 9.3 : fmod(c.date.timeIntervalSinceReferenceDate, 7200) + 7)
        }
        .onGeometryChange(for: Bool.self) { g in let f = g.frame(in: .global); return f.maxY > -20 && f.minY < 1000 && f.maxX > -20 && f.minX < 480 } action: { near = $0 }
        .onAppear { open = true }
        .onDisappear { open = false }
    }
}

/// Рамка вокруг аватарки: слой позади неё и слой впереди.
struct FrameLayer: View {
    let id: String
    let front: Bool
    var body: some View {
        if let draw = FrameArt.named(id) {
            Living { t in
                Canvas { g, size in
                    g.withCGContext { cg in
                        cg.translateBy(x: size.width / 2, y: size.height / 2)
                        cg.scaleBy(x: size.width / 340, y: size.width / 340)
                        let pen = Pen(cg); pen.muted = front
                        draw(pen, t) { pen.muted = !front }
                    }
                }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

/// Обложка профиля: живая сцена или картинка за награду. Сцена 390×270 прижата к низу и закрывает место целиком.
struct StyleCover: View {
    let id: String
    nonisolated static func known(_ id: String) -> Bool { CoverArt(rawValue: id) != nil || id == "mount" || id == "space" }
    nonisolated static func lightTop(_ id: String) -> Bool { id == "mount" || CoverArt(rawValue: id)?.lightTop == true }

    var body: some View {
        if let art = CoverArt(rawValue: id) {
            GeometryReader { g in   // неподвижное — обычной картинкой, каждый кадр рисуется только движение
                let s = max(g.size.width / 390, g.size.height / 270)
                ZStack {
                    if let base = CoverBase.image(art) { Image(decorative: base, scale: 3).resizable() }
                    Living { t in Canvas { g, size in g.withCGContext { cg in cg.scaleBy(x: size.width / 390, y: size.height / 270); art.live(Pen(cg), t) } } }
                }
                .frame(width: 390 * s, height: 270 * s)
                .frame(width: g.size.width, height: g.size.height, alignment: .bottom)
            }
            .clipped().allowsHitTesting(false).accessibilityHidden(true)
        } else {
            StyleImage(name: "cover-\(id)").allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

/// Неподвижная часть сцены рисуется один раз.
enum CoverBase {
    private nonisolated(unsafe) static let cache = NSCache<NSString, CGImage>()
    static func image(_ art: CoverArt) -> CGImage? {
        if let c = cache.object(forKey: art.rawValue as NSString) { return c }
        let f = UIGraphicsImageRendererFormat(); f.scale = 3; f.opaque = true
        let img = UIGraphicsImageRenderer(size: CGSize(width: 390, height: 270), format: f).image { art.base(Pen($0.cgContext)) }.cgImage
        if let img { cache.setObject(img, forKey: art.rawValue as NSString) }
        return img
    }
}

/// Эффект сделки поверх экрана: пять секунд и гаснет; loop — в примерке повторяется.
struct DealEffect: View {
    let art: DealArt
    var loop = false
    var done: () -> Void = {}
    @State private var start = Date()   // при перерисовке экрана эффект не начинается заново
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        Group {
            if loop { Living { t in picture(calm ? 1.8 : fmod(t, DealArt.length + 0.4)) } }   // в карточке — только пока видно
            else { TimelineView(.animation(minimumInterval: 1 / 60, paused: calm)) { c in picture(calm ? 1.8 : c.date.timeIntervalSince(start)) } }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
        .task { guard !loop else { return }; try? await Task.sleep(nanoseconds: UInt64(DealArt.length * 1_000_000_000)); done() }
    }
    private func picture(_ t: Double) -> some View {
        Canvas { g, size in
            guard t >= 0, t < DealArt.length else { return }
            let s = size.width / 390
            g.withCGContext { cg in cg.scaleBy(x: s, y: s); art.draw(Pen(cg), t, 390, size.height / s) }
        }
        .opacity(min(1, max(0, (DealArt.length - t) / 0.8)))
    }
}

/// Имя с переливом; без перелива — обычный текст. onDark — на обложке: оттенки светлее.
struct ShinyName: View {
    let text: String
    let id: String?
    var size: CGFloat = 16
    var weight: Font.Weight = .heavy
    var onDark = false
    var color: Color = T.text
    @Environment(\.colorScheme) private var scheme

    /// Положение, светлая тема, тёмная тема. Начало и конец одного цвета — перелив без шва.
    nonisolated static let palettes: [String: [(Double, UInt32, UInt32)]] = [
        "gold": [(0, 0xA06A08, 0xE3A52C), (0.34, 0xC98A12, 0xF2BE4A), (0.48, 0xF2C24A, 0xFFF6CF), (0.62, 0xC98A12, 0xF2BE4A), (1, 0xA06A08, 0xE3A52C)],
        "rainbow": [(0, 0xD93A35, 0xFF8A80), (0.2, 0xC96A00, 0xFFC05C), (0.4, 0x2B8A46, 0x7BE08F), (0.6, 0x2563C9, 0x7DB6FF), (0.8, 0x8B3FC2, 0xD59BFF), (1, 0xD93A35, 0xFF8A80)],
        "aurora": [(0, 0x0B8468, 0x5CEBC0), (0.35, 0x2B6FD0, 0x7CBBFF), (0.65, 0x7A3FD0, 0xC49BFF), (1, 0x0B8468, 0x5CEBC0)],
        "lava": [(0, 0xB3201A, 0xFF6A55), (0.35, 0xE0521B, 0xFF9A4A), (0.55, 0xD98A00, 0xFFE07A), (0.75, 0xE0521B, 0xFF9A4A), (1, 0xB3201A, 0xFF6A55)],
        "ice": [(0, 0x1F6E9E, 0x8ED6FF), (0.38, 0x3E96C6, 0xC6EEFF), (0.5, 0x7CC4E6, 0xFFFFFF), (0.62, 0x3E96C6, 0xC6EEFF), (1, 0x1F6E9E, 0x8ED6FF)]
    ]
    var body: some View {
        if let id, let p = Self.palettes[id] {
            let dark = onDark || scheme == .dark
            let one = p.map { (CGFloat($0.0) / 2, Color(hex: dark ? $0.2 : $0.1)) }
            let stops = (one + one.map { ($0.0 + 0.5, $0.1) }).map { Gradient.Stop(color: $0.1, location: $0.0) }
            Living(fps: 24) { t in
                let k = fmod(t, 5) / 5 * 2
                Text(text).font(.on(size, weight)).lineLimit(1)
                    .foregroundStyle(LinearGradient(stops: stops, startPoint: UnitPoint(x: -k, y: 0.5), endPoint: UnitPoint(x: 4 - k, y: 0.5)))
            }
            .shadow(color: .black.opacity(onDark ? 0.45 : 0), radius: 2, y: 1)
        } else {
            Text(text).font(.on(size, weight)).foregroundStyle(onDark ? .white : color).lineLimit(1)
                .shadow(color: .black.opacity(onDark ? 0.45 : 0), radius: 2, y: 1)
        }
    }
}

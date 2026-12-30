import CoreImage
import ImageIO
import SwiftUI
import UIKit

// MARK: - Картинки с сервера.
// Картинка раскодируется сразу в нужном размере (ImageIO, не на главном потоке): превью 170 pt — около 600 точек,
// а не весь снимок с телефона продавца — меньше памяти и плавнее прокрутка. В памяти — NSCache по настоящему весу
// (ширина × высота × 4), файлы — в дисковом кэше URLSession; одна загрузка на адрес, сколько бы экранов её ни ждали.
// При нехватке памяти кэш в памяти очищается. Поля — потокобезопасные (NSCache, URLSession) или под замком (inflight).
final class ImageCache: @unchecked Sendable {
    static let shared = ImageCache()
    private let memory = NSCache<NSString, UIImage>()
    private let lock = NSLock()
    private var inflight: [String: Task<UIImage?, Never>] = [:]
    private let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.urlCache = URLCache(memoryCapacity: 16 << 20, diskCapacity: 400 << 20)
        cfg.requestCachePolicy = .returnCacheDataElseLoad
        // Одним соединением: по HTTP/2 в нём идут все картинки сразу. Залп из многих фильтры провайдеров принимают за VPN
        // и замораживают связь (27.12).
        cfg.httpMaximumConnectionsPerHost = 1
        return URLSession(configuration: cfg)
    }()

    private init() {
        memory.totalCostLimit = 120 << 20
        NotificationCenter.default.addObserver(forName: NSNotification.Name("UIApplicationDidReceiveMemoryWarningNotification"), object: nil, queue: nil) { [weak self] _ in
            self?.memory.removeAllObjects()
        }
    }

    private static func key(_ url: URL, _ px: Int) -> NSString { "\(px)|\(url.absoluteString)" as NSString }

    func cached(_ url: URL, px: Int) -> UIImage? { memory.object(forKey: Self.key(url, px)) }

    func load(_ url: URL, px: Int) async -> UIImage? {
        let key = Self.key(url, px)
        if let img = memory.object(forKey: key) { return img }
        let task: Task<UIImage?, Never> = lock.withLock {
            if let t = inflight[key as String] { return t }
            let t = Task.detached(priority: .userInitiated) { [session] () -> UIImage? in
                guard let (data, _) = try? await session.data(from: url) else { return nil }
                return Self.downsample(data, maxPixel: px)
            }
            inflight[key as String] = t
            return t
        }
        let img = await task.value
        lock.withLock { inflight[key as String] = nil }
        if let img, let cg = img.cgImage { memory.setObject(img, forKey: key, cost: cg.bytesPerRow * cg.height) }
        return img
    }

    /// Раскодировать сразу в нужном размере (не больше maxPixel по длинной стороне, без увеличения).
    static func downsample(_ data: Data, maxPixel: Int) -> UIImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                     kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: maxPixel]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return UIImage(data: data) }
        return UIImage(cgImage: cg)
    }

    // 1.2 (плавная прокрутка): размытая подложка под фото карточки — маленькая копия, размытая один раз и сохранённая.
    // Раньше это был .blur(radius: 22) прямо на картинке: размытие считалось заново на каждом кадре прокрутки ленты.
    private static let blurPx = 128
    private let ci = CIContext(options: [.cacheIntermediates: false])   // потокобезопасен; класс — @unchecked Sendable
    private static func blurKey(_ url: URL) -> NSString { "blur|\(url.absoluteString)" as NSString }

    func cachedBlur(_ url: URL) -> UIImage? { memory.object(forKey: Self.blurKey(url)) }

    func blurred(_ url: URL) async -> UIImage? {
        if let b = cachedBlur(url) { return b }
        guard let small = await load(url, px: Self.blurPx) else { return nil }
        let out = await Task.detached(priority: .utility) { [self] in blur(small) }.value
        if let out, let cg = out.cgImage { memory.setObject(out, forKey: Self.blurKey(url), cost: cg.bytesPerRow * cg.height) }
        return out
    }

    /// Размытие (как у сайта: blur 22 и насыщенность 1,15) на копии 128 px — по краям карточки разницы не видно.
    private func blur(_ img: UIImage) -> UIImage? {
        guard let cg = img.cgImage else { return nil }
        let input = CIImage(cgImage: cg)
        let sigma = Double(max(cg.width, cg.height)) / 32
        let out = input.clampedToExtent().applyingGaussianBlur(sigma: sigma)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.15])
            .cropped(to: input.extent)
        guard let res = ci.createCGImage(out, from: input.extent) else { return nil }
        return UIImage(cgImage: res)
    }
}

/// Картинка с сервера: размер раскодирования — по месту на экране (ступенями по 256 точек, чтобы соседние размеры
/// делили кэш); maxPixel — свой (галерея: под приближение). Пока грузится — фон --surface, потом плавно проявляется.
struct RemoteImage: View {
    let url: URL?
    var contentMode: ContentMode = .fill
    var maxPixel: Int? = nil

    @Environment(\.displayScale) private var scale
    @State private var image: UIImage?
    @State private var loaded: URL?     // чья это картинка: адрес сменился — старую не показываем
    @State private var px = 0
    @ObservedObject private var net = Connectivity.shared

    /// Что грузить; retry — не загрузилась без сети: когда сеть вернётся, загрузить снова.
    private struct Want: Hashable { let url: URL?; let px: Int; var retry = 0 }

    var body: some View {
        let s = scale
        let want = maxPixel ?? px
        let shown = (loaded == url ? image : nil) ?? url.flatMap { want > 0 ? ImageCache.shared.cached($0, px: want) : nil }
        ZStack {
            if let shown {
                Image(uiImage: shown).resizable().aspectRatio(contentMode: contentMode)
            } else {
                T.surface
                if url == nil {
                    Image(systemName: "photo").font(.system(size: 26, weight: .regular)).foregroundStyle(T.faint)
                }
            }
        }
        .onGeometryChange(for: Int.self) { g in Self.bucket(max(g.size.width, g.size.height) * s) } action: { grow($0) }
        .task(id: Want(url: url, px: want, retry: shown == nil ? net.restored : 0)) {
            guard let url else { image = nil; loaded = nil; return }
            guard want > 0 else { return }
            if let c = ImageCache.shared.cached(url, px: want) { image = c; loaded = url; return }
            let img = await ImageCache.shared.load(url, px: want)
            guard !Task.isCancelled, let img else { return }
            withAnimation(.easeOut(duration: 0.2)) { image = img; loaded = url }
        }
    }

    /// Картинка «во всю рамку» сама раздвигает то, что мы меряем, поэтому размер только растёт, а показанная копия остаётся, пока грузится
    /// крупная. До 2.3 копия из памяти в одном размере без следующего давала «есть фото — нет фото» без конца: приложение замирало.
    private func grow(_ new: Int) {
        guard new > px else { return }
        if loaded != url, let url, let c = ImageCache.shared.cached(url, px: px) { image = c; loaded = url }
        px = new
    }

    nonisolated static func bucket(_ px: CGFloat) -> Int {
        guard px > 1 else { return 0 }
        return min(2400, Int((px / 256).rounded(.up)) * 256)
    }
}

// MARK: - Фото товара целиком (как на сайте, .card-img.ph): само фото без обрезки, по краям — оно же, размытое.
struct FullPhoto: View {
    let url: URL?
    var maxPixel: Int? = nil

    // Оба слоя — поверх Color.clear: размер задаёт только место под фото. В ZStack размытый слой (заполнение)
    // раздувал рамку под размер картинки, и чёткий слой вписывался уже в неё — вертикальное фото снова обрезалось.
    var body: some View {
        Color.clear
            .overlay(BlurredBackdrop(url: url).opacity(0.55))
            .overlay(RemoteImage(url: url, contentMode: .fit, maxPixel: maxPixel))
            .background(T.surface)
            .clipped()
    }
}

/// Размытая подложка FullPhoto: готовое размытое изображение из ImageCache — прокрутке ничего не нужно пересчитывать.
private struct BlurredBackdrop: View {
    let url: URL?
    @State private var image: UIImage?
    @State private var loaded: URL?

    var body: some View {
        let shown = (loaded == url ? image : nil) ?? url.flatMap { ImageCache.shared.cachedBlur($0) }
        ZStack {
            if let shown { Image(uiImage: shown).resizable().interpolation(.medium).scaledToFill() }
        }
        .task(id: url) {
            guard let url else { image = nil; loaded = nil; return }
            if let c = ImageCache.shared.cachedBlur(url) { image = c; loaded = url; return }
            let b = await ImageCache.shared.blurred(url)
            guard !Task.isCancelled, let b else { return }
            withAnimation(.easeOut(duration: 0.2)) { image = b; loaded = url }
        }
    }
}

/// То же для фото, выбранного с телефона (черновик объявления).
struct FullLocalPhoto: View {
    let image: UIImage

    var body: some View {
        Color.clear
            .overlay(Image(uiImage: image).resizable().scaledToFill().blur(radius: 22).saturation(1.15).opacity(0.55))
            .overlay(Image(uiImage: image).resizable().scaledToFit())
            .background(T.surface)
            .clipped()
    }
}

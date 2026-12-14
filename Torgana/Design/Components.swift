import SwiftUI
import UIKit
import ImageIO
import CoreImage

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
        cfg.httpMaximumConnectionsPerHost = 6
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
        .onGeometryChange(for: Int.self) { g in Self.bucket(max(g.size.width, g.size.height) * s) } action: { px = $0 }
        .task(id: Want(url: url, px: want, retry: shown == nil ? net.restored : 0)) {
            guard let url else { image = nil; loaded = nil; return }
            guard want > 0 else { return }
            if let c = ImageCache.shared.cached(url, px: want) { image = c; loaded = url; return }
            let img = await ImageCache.shared.load(url, px: want)
            guard !Task.isCancelled, let img else { return }
            withAnimation(.easeOut(duration: 0.2)) { image = img; loaded = url }
        }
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

// MARK: - Аватар: фото или первая буква на фирменном градиенте.
struct Avatar: View {
    let name: String
    let url: String?
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            if let u = API.shared.media(url) {
                RemoteImage(url: u)
            } else {
                T.grad
                Text(String(name.prefix(1)).uppercased())
                    .font(.on(size * 0.42, .bold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

// MARK: - Сердечко «в избранное» (.fav-btn сайта): белый круг, сердце с переходом #FF6B6B → #E0115F — контуром или залитое.
// В ленте — 38 с сердцем 22 и без тени (как на телефоне); нажатие — «пульс» сердца и лёгкий отклик.
struct FavButton: View {
    let id: Int
    let initial: Bool?
    var size: CGFloat = 38
    var shadow = false
    var fill: Color = T.card
    @EnvironmentObject private var app: AppState
    @State private var pulse = 0

    static let heart = LinearGradient(colors: [Color(hex: 0xFF7A6E), Color(hex: 0xFF5A4E)], startPoint: .topLeading, endPoint: .bottomTrailing)

    var body: some View {
        let on = app.isFav(id, initial)
        Button {
            pulse += 1
            Task { _ = await app.toggleFav(id, current: on) }
        } label: {
            Image(systemName: on ? "heart.fill" : "heart")
                .font(.system(size: size * 0.55, weight: .medium))
                .foregroundStyle(Self.heart)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: pulse)
                .frame(width: size, height: size)
                .background(Circle().fill(fill))
                .shadow(color: .black.opacity(shadow ? 0.06 : 0), radius: 5, y: 2)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(on ? "Убрать из избранного" : "В избранное")
    }
}

/// «Пример» на фото — у примеров объявлений (сайт 1.67.0, .demo-badge).
struct DemoBadge: View {
    var big = false
    var body: some View {
        Text("Пример").font(.on(big ? 13.5 : 12, .bold)).foregroundStyle(T.accent)
            .padding(.horizontal, big ? 14 : 10).frame(height: big ? 32 : 26)
            .background(Capsule().fill(T.card.opacity(0.92)))
            .shadow(color: .black.opacity(0.08), radius: 4, y: 1)
            .padding(big ? 14 : 8)
            .accessibilityLabel("Пример объявления")
    }
}

// MARK: - Карточка объявления в ленте (.card сайта): фото 1:1 со скруглением 20, цена 17/750, название 14.5/500,
// характеристики и город — 12.5, «Доставка» — синим, продавец — аватарка 20 и имя.
struct ListingCardView: View {
    let item: ListingCard
    /// Строка продавца под карточкой; на странице продавца она не нужна (все объявления — его).
    var seller = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topTrailing) {
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay(FullPhoto(url: API.shared.media(item.photo)))   // фото целиком, без обрезки
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .zoomSource(item.id)     // из фото карточки «вырастает» объявление
                    .overlay(alignment: .topLeading) { if item.demo == true { DemoBadge() } }
                    .overlay(alignment: .bottomLeading) {
                        if let s = item.sale, item.status != "sold" { SaleBadge(pct: s.pct).padding(10).padding(.bottom, item.hasVideo == true ? 32 : 0) }
                    }
                    .overlay(alignment: .bottomLeading) {
                        if item.hasVideo == true {
                            Label("Видео", systemImage: "play.fill")
                                .font(.on(12, .semibold))
                                .padding(.horizontal, 9).frame(height: 26)
                                .background(Capsule().fill(.black.opacity(0.55)))
                                .foregroundStyle(.white)
                                .padding(10)
                        }
                    }
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(item.boost?.frame == true ? T.accentFill : .clear, lineWidth: 2.5)
                    )
                FavButton(id: item.id, initial: item.isFav, size: 38)
                    .padding(6)
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    let sale = item.status == "sold" ? nil : item.sale
                    Text(VariantText.price(sale?.price ?? item.price, unit: item.priceUnit, from: item.variants?.priceFrom == true)).font(.on(17, .bold)).foregroundStyle(sale == nil ? T.text : T.sale).kerning(-0.17)
                    if sale != nil, let p = item.price { OldPrice(text: Fmt.price(p), size: 12.5) }
                }
                .lineLimit(1)
                .padding(.bottom, 3)
                Text(item.title)
                    .font(.on(14.5, .medium)).foregroundStyle(T.text).lineSpacing(1.5)
                    .lineLimit(2).multilineTextAlignment(.leading)
                    .padding(.bottom, 3)
                if let v = item.variants { CardVariantsRow(v: v).padding(.bottom, 3) }
                if let sum = item.summary, !sum.isEmpty {
                    Text(sum).font(.on(12.5)).foregroundStyle(T.text2).lineLimit(1).padding(.bottom, 3)
                }
                Text([item.metro.flatMap { $0.isEmpty ? nil : "м. \($0)" } ?? item.city, Fmt.day(item.createdAt)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.on(12.5)).foregroundStyle(T.muted).lineLimit(1)
                if item.goodPrice == true {
                    Text("Хорошая цена").font(.on(12.5, .semibold)).foregroundStyle(T.good).padding(.top, 3)
                }
                if item.delivery == true {
                    Label("Доставка", systemImage: "truck.box").font(.on(12.5, .semibold)).foregroundStyle(T.accent)
                        .labelStyle(TightLabel()).padding(.top, 3)
                }
                // Продавец прижат к низу карточки: в ряду строки продавцов на одной линии (.card-seller, margin-top: auto).
                Spacer(minLength: 0)
                if seller, let s = item.seller {
                    HStack(spacing: 6) {
                        Avatar(name: s.name, url: s.avatar, size: 20)
                        Text(s.name).font(.on(12.5)).foregroundStyle(T.text2).lineLimit(1)
                        if s.shop == true { Verified(size: 14) }
                    }
                    .padding(.top, 8)
                }
            }
            .padding(.horizontal, 2)
            .padding(.top, 10)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
    }
}

/// Нажатие на строку списка (переписка, настройки): подсветка фона, как у ячеек iPhone.
struct RowPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(T.surface.opacity(configuration.isPressed ? 1 : 0))
            .animation(.easeOut(duration: configuration.isPressed ? 0.05 : 0.25), value: configuration.isPressed)
    }
}

/// Нажатие на карточку: лёгкое «утапливание» (как :active сайта, scale .98) с пружиной — карточка отзывается на палец.
struct CardPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Значок и текст вплотную (4 точки), значок поменьше — как иконки в строках сайта.
struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.font(.system(size: 11, weight: .semibold))
            configuration.title
        }
    }
}

// Лента в две колонки (.feed .grid сайта на телефоне: 2 колонки, 26 × 12): по рядам, ряд — по самой высокой карточке,
// чтобы строки продавцов стояли на одной линии. Ряды ленивые — в памяти только видимые; у последнего ряда — подгрузка.
struct ListingGrid: View {
    let items: [ListingCard]
    var seller = true
    var onAppearLast: (() -> Void)? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Самый крупный шрифт — одна карточка в ряд: в две колонки цена и название не помещались бы.
        let cols = typeSize.isAccessibilitySize ? 1 : 2
        LazyVStack(spacing: 26) {
            ForEach(Array(stride(from: 0, to: items.count, by: cols)), id: \.self) { i in
                HStack(alignment: .top, spacing: 12) {
                    cell(items[i])
                    if cols == 2 {
                        if i + 1 < items.count { cell(items[i + 1]) } else { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .onAppear { if i + cols >= items.count { onAppearLast?() } }
            }
        }
    }

    private func cell(_ item: ListingCard) -> some View {
        NavigationLink(value: Route.listing(item.id)) { ListingCardView(item: item, seller: seller) }
            .buttonStyle(CardPress())
            .frame(maxWidth: .infinity)
    }
}

// MARK: - Плашка-фильтр (.cat-pill сайта): 38 точек, 13.5/600; выбранная — синяя с тонкой синей обводкой.
struct Chip: View {
    let title: String
    var icon: String? = nil
    var on = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let icon { Image(systemName: icon).font(.system(size: 14, weight: .medium)) }
                Text(title).font(.on(13.5, .semibold)).lineLimit(1)
            }
            .padding(.leading, icon == nil ? 14 : 11).padding(.trailing, 14)
            .frame(height: 38)
            .foregroundStyle(on ? T.accent : T.text)
            .background(Capsule().fill(on ? T.accentFill.opacity(0.10) : T.surface))
            .overlay(Capsule().strokeBorder(on ? T.accent : .clear, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Пустой экран (.empty сайта): панель --surface со скруглением 28, заголовок 22/700, текст 16, тёмная кнопка.
// Сверху — значок на белой плитке с мягкой тенью; появляется плавно (не «выпрыгивает» после загрузки).
struct EmptyState: View {
    var icon: String = "sparkles"
    let title: String
    var text: String = ""
    var button: String? = nil
    var action: (() -> Void)? = nil
    @State private var shown = false

    var body: some View {
        VStack(spacing: 10) {
            Glyph(name: icon, size: 30, weight: .medium).foregroundStyle(T.accent)
                .frame(width: 84, height: 84)
                .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(T.card).shadow(color: Color.black.opacity(0.07), radius: 12, y: 8))
                .scaleEffect(shown ? 1 : 0.86)
                .padding(.bottom, 6)
            Text(title).font(.on(22, .bold)).foregroundStyle(T.text).multilineTextAlignment(.center)
            if !text.isEmpty { Text(text).font(.on(16)).foregroundStyle(T.muted).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }
            if let button, let action {
                Button(button, action: action).buttonStyle(TButton(kind: .dark, height: 48, full: false)).padding(.top, 12)
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 48)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(T.surface))
        .opacity(shown ? 1 : 0)
        .onAppear { withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { shown = true } }
    }
}

/// Не загрузилось или не открылось: причина и «Повторить» — одинаково на всех экранах; нет связи — свой значок.
struct LoadFailed: View {
    var title = "Не загрузилось"
    let error: String
    var retry: (() async -> Void)? = nil
    @ObservedObject private var net = Connectivity.shared

    private var icon: String { error == APIError.offline.message ? "wifi.slash" : "exclamationmark.triangle" }

    var body: some View {
        Group {
            if let retry {
                EmptyState(icon: icon, title: title, text: error, button: "Повторить") { Haptic.tap(); Task { await retry() } }
            } else {
                EmptyState(icon: icon, title: title, text: error)
            }
        }
        // Сеть вернулась — повторить самим, без нажатия.
        .onChange(of: net.restored) { _, _ in if let retry { Task { await retry() } } }
    }
}

/// Загрузка раздела — скелетон из блоков-карточек (Skeleton.swift); у ленты, объявления, чата и профиля — свои формы.
struct LoadingView: View {
    var body: some View { SkeletonPage() }
}

// Всплывающее сообщение снизу (как toast на сайте).
struct ToastHost: ViewModifier {
    @EnvironmentObject private var app: AppState

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let t = app.toast {
                Text(t.text)
                    .font(.on(15, .medium))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20).padding(.vertical, 14)
                    .background(Capsule().fill(t.bad ? Color(hex: 0xA8322A) : Color(hex: 0x161A2B)))
                    .padding(.horizontal, 24)
                    .padding(.bottom, 110)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .id(t.id)
                    .task(id: t.id) {
                        try? await Task.sleep(nanoseconds: 2_800_000_000)
                        if app.toast?.id == t.id { withAnimation { app.toast = nil } }
                    }
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: app.toast)
    }
}

// Значки разделов — как на сайте (там свои рисунки; здесь — ближайшие системные).
enum CatIcon {
    static func of(_ id: String) -> String {
        switch id {
        case "transport": return "car"
        case "realty": return "house"
        case "jobs": return "briefcase"
        case "services": return "wrench.and.screwdriver"
        case "electronics": return "iphone"
        case "personal": return "tshirt"
        case "home": return "sofa"
        case "hobby": return "bicycle"
        case "collectibles": return "medal"
        case "animals": return "pawprint"
        case "business": return "building.2"
        default: return "square.grid.2x2"
        }
    }
}

// MARK: - Блокировка: своё окно вместо системного меню — что произойдёт, и одна крупная кнопка.
struct BlockSheet: View {
    let name: String
    let avatar: String?
    let blocked: Bool
    let onConfirm: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottomTrailing) {
                Avatar(name: name, url: avatar, size: 76)
                Image(systemName: blocked ? "hand.raised.slash.fill" : "hand.raised.fill")
                    .font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(blocked ? AnyShapeStyle(T.grad) : AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xF0645A), Color(hex: 0xC8322A)], startPoint: .top, endPoint: .bottom))))
                    .overlay(Circle().strokeBorder(T.bg, lineWidth: 3))
                    .offset(x: 6, y: 4)
            }
            .padding(.top, 28)
            Text(blocked ? "Разблокировать \(name)?" : "Заблокировать \(name)?")
                .font(.on(22, .heavy)).foregroundStyle(T.text).multilineTextAlignment(.center)
                .padding(.top, 16).padding(.horizontal, 20)
            VStack(alignment: .leading, spacing: 12) {
                if blocked {
                    point("message", "Снова сможет писать вам")
                    point("square.grid.2x2", "Его объявления вернутся в выдачу")
                } else {
                    point("message.badge.filled.fill", "Не сможет писать вам — ни в старых, ни в новых переписках")
                    point("eye.slash", "Его объявления пропадут из вашей выдачи")
                    point("arrow.uturn.backward", "Разблокировать можно в любой момент — здесь же")
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.surface))
            .padding(.horizontal, 20).padding(.top, 18)
            Spacer(minLength: 16)
            VStack(spacing: 8) {
                Button {
                    Task { busy = true; await onConfirm(); busy = false; dismiss() }
                } label: {
                    if busy { ProgressView().tint(.white) } else { Text(blocked ? "Разблокировать" : "Заблокировать") }
                }
                .buttonStyle(TButton(kind: blocked ? .accent : .red))
                .disabled(busy)
                Button("Отмена") { dismiss() }.buttonStyle(TButton(kind: .soft))
            }
            .padding(.horizontal, 20).padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity)
        .background(T.bg.ignoresSafeArea())
        .presentationDetents([.height(blocked ? 430 : 500)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
    }

    private func point(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold))
                .foregroundStyle(blocked ? T.accent : T.danger)
                .frame(width: 30, height: 30)
                .background(Circle().fill(blocked ? T.accentSoft : T.dangerSoft))
            Text(text).font(.on(15)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 5)
        }
    }
}

extension Array {
    /// Элемент или nil, если индекса нет.
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

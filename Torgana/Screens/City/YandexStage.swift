import SwiftUI
@preconcurrency import YandexMapsMobile

/// Карта Яндекса (2.01.2027, владелец: «один в один как в Яндексе»): дома, улицы, подписи, цвета и жесты — их, товары, фото и точка человека — наши.
/// Ключ приходит при сборке (секрет YANDEX_MAPKIT_KEY → Info.plist), в коде его нет. Логотип Яндекса закрывать нельзя — условие их карты.
@MainActor
final class YandexStage: NSObject {
    private static let key = (Bundle.main.object(forInfoDictionaryKey: "YandexMapKitKey") as? String) ?? ""
    /// Без ключа карту не создаём: вместо неё экран объясняет, чего не хватает.
    static var ready: Bool { key.count > 10 && !key.contains("$") }
    private static let kit: YMKMapKit = {
        YMKMapKit.setApiKey(key)
        YMKMapKit.setLocale("ru_RU")
        return YMKMapKit.sharedInstance()
    }()

    var onMove: (Meters) -> Void = { _ in }
    var onTouch: () -> Void = {}
    var onPick: (CityPlace?) -> Void = { _ in }
    private(set) var target = Meters(0, 0)
    private(set) var distance: Float = 900
    let view: YMKMapView?
    private var map: YMKMap? { view?.mapWindow?.map }
    private var grid = CityGrid(lat: 55.7558, lng: 37.6173)
    private var azimuth: Float = 0, tilt: Float = YandexStage.slope
    private var dark = false
    private var tall: CGFloat = 800
    private var running = false
    private var places: [Spot] = []
    private var bunches: [(at: Meters, mark: YMKPlacemarkMapObject)] = []
    private var level: Float = -1
    /// Открываем под углом, чтобы дома стояли объёмными; дальше наклон — двумя пальцами, как в Яндекс Картах.
    private static let slope: Float = 50
    /// Выше — товары кружками с числом: модели оттуда уже не видны.
    private static let high: Float = 2400
    private var me: (dot: YMKPlacemarkMapObject, ring: YMKCircleMapObject)?
    private var meWords = ""
    private var person: (at: Meters, accuracy: Float)?
    private var shown: Int?

    /// Место на карте: круг, объёмная модель раздела и фото, которое встаёт вместо неё.
    private struct Spot {
        let place: CityPlace
        let ring: YMKCircleMapObject, model: YMKPlacemarkMapObject, top: YMKPlacemarkMapObject
    }

    /// У каждого экрана карта своя: общая доставалась не тому экрану, когда навигация собирает его дважды.
    private static func make() -> YMKMapView? {
        #if targetEnvironment(simulator) && arch(arm64)
        YMKMapView(frame: .zero, vulkanPreferred: true, transparencySupport: false)   // на таком симуляторе другой графики нет
        #else
        YMKMapView(frame: .zero)
        #endif
    }

    override init() {
        if Self.ready {
            _ = Self.kit
            view = Self.make()
        } else { view = nil }
        super.init()
        guard let map else { return }
        view?.mapWindow?.addSizeChangedListener(with: self)
        map.addInputListener(with: self)
        map.addCameraListener(with: self)
        map.mapObjects.addTapListener(with: self)
    }

    /// Светлая или ночная карта — родная у Яндекса; наши плашки и модели перекрашиваем вслед.
    func night(_ on: Bool) {
        map?.isNightModeEnabled = on
        guard on != dark else { return }
        dark = on
        let list = places.map(\.place), item = list.flatMap(\.items).first { $0.id == shown }
        place(list)
        if let item { select(item) }
        if let p = person { meWords = ""; setMe(p.at, accuracy: p.accuracy) }
    }

    /// Карта работает, только пока экран открыт.
    func run(_ on: Bool) {
        guard Self.ready, on != running else { return }
        running = on
        if on { Self.kit.onStart() } else { Self.kit.onStop() }
    }

    /// Товар должен стоять в свободной части — между кнопками сверху и карточкой снизу. Размер берём у самой карты:
    /// она узнаёт его позже экрана, а область за её краем считает ошибкой и закрывает приложение.
    func fit() {
        guard let view, let window = view.mapWindow, let map, view.bounds.width > 10 else { return }
        let w = Float(window.width()), h = Float(window.height()), k = w / Float(view.bounds.width)
        let low = h - 290 * k, top = 110 * k
        guard w > 10, low > top + 100 else { return }
        window.focusRect = YMKScreenRect(topLeft: YMKScreenPoint(x: 0, y: top), bottomRight: YMKScreenPoint(x: w - 1, y: low))
        map.logo.setAlignmentWith(YMKLogoAlignment(horizontalAlignment: .center, verticalAlignment: .top))
        map.logo.setPaddingWith(YMKLogoPadding(horizontalPadding: 0, verticalPadding: UInt(74 * k)))
        guard tall != view.bounds.height else { return }
        tall = view.bounds.height
        aim(target, seconds: 0)   // масштаб зависит от высоты экрана
    }

    // MARK: Камера

    private func point(_ m: Meters) -> YMKPoint { let d = grid.degrees(m); return YMKPoint(latitude: d.lat, longitude: d.lng) }
    /// Наше расстояние до камеры ↔ масштаб Яндекса: сколько метров помещается в экран по высоте.
    private var zoomBase: Double { log2(156_543.03 * cos(grid.lat * .pi / 180) * max(600, tall) / 0.536) }

    func open(_ g: CityGrid) { grid = g }

    func aim(_ p: Meters, _ d: Float? = nil, seconds: Double) {
        target = p
        distance = min(3e7, max(60, d ?? distance))
        let to = YMKCameraPosition(target: point(p), zoom: Float(zoomBase - log2(Double(distance))), azimuth: azimuth, tilt: tilt)
        if seconds > 0 { map?.move(with: to, animation: YMKAnimation(type: .smooth, duration: Float(seconds))) } else { map?.move(with: to) }
    }

    /// Кнопки «+» и «−»: на один шаг масштаба, как в Яндекс Картах.
    func zoom(_ step: Float) {
        guard let map else { return }
        let c = map.cameraPosition
        map.move(with: YMKCameraPosition(target: c.target, zoom: c.zoom + step, azimuth: c.azimuth, tilt: c.tilt), animation: YMKAnimation(type: .smooth, duration: 0.3))
    }

    /// Человек и ближайший товар в одном кадре. Север — наверху, как всегда открываются Яндекс Карты.
    func overview(_ me: Meters, _ thing: Meters?, seconds: Double) {
        (tilt, azimuth) = (Self.slope, 0)
        guard let t = thing, (30..<1100).contains((t - me).length) else { aim(me, 900, seconds: seconds); return }
        let d = t - me
        // Экран узкий: в сторону товар отъезжает от человека быстрее, чем вверх.
        aim(me + d * 0.5, min(2300, max(abs(d.x) * 2.6, abs(d.y) * 1.7) + 520), seconds: seconds)
    }

    // MARK: Товары и человек

    func clear() {
        map?.mapObjects.clear()
        places = []
        bunches = []
        level = -1
        me = nil
        person = nil
        meWords = ""
        shown = nil
    }

    func place(_ list: [CityPlace]) {
        guard let all = map?.mapObjects else { return }
        for s in places { all.remove(with: s.ring); all.remove(with: s.model); all.remove(with: s.top) }
        places = list.enumerated().map { n, p in
            let at = point(p.at), ring = all.addCircle(with: YMKCircle(center: at, radius: CityPlace.radius))
            ring.strokeColor = CityInk.ring(dark)
            ring.strokeWidth = 2
            ring.fillColor = CityInk.ring(dark).withAlphaComponent(0.14)
            let model = all.addPlacemark(), id = p.items[0].card.subcategory ?? "all"
            model.geometry = at
            let m = model.useModel()
            m.modelStyle = YMKModelStyle(scale: 1, unitType: .meter, renderMode: .building, variantName: nil)
            m.setDataWithGltfDataProvider(ModelFile(id: id, dark: dark))
            let top = all.addPlacemark()
            top.geometry = at
            top.zIndex = 20
            for o in [ring, model, top] as [YMKMapObject] { o.userData = NSNumber(value: n) }
            let s = Spot(place: p, ring: ring, model: model, top: top)
            idle(s)
            return s
        }
        level = -1
        gather()
    }

    /// Издалека — кружки с числом вместо моделей. Пересобираем, только когда масштаб заметно сменился.
    private func gather() {
        guard let all = map?.mapObjects, let zoom = map?.cameraPosition.zoom else { return }
        let d = Float(pow(2, zoomBase - Double(zoom))), now = d < Self.high ? 0 : (log2(d) * 2).rounded() / 2
        guard now != level else { return }
        level = now
        for b in bunches { all.remove(with: b.mark) }
        for s in places { s.ring.isVisible = now == 0; idle(s) }
        bunches = now == 0 ? [] : CityPlace.bunch(places.map(\.place), d * 0.536 / Float(max(600, tall)) * 46).map { b in
            let m = all.addPlacemark()
            m.geometry = point(b.at)
            m.zIndex = 31   // над точкой человека: число должно читаться
            m.setIconWith(CityInk.bunch(b.count, dark: dark))
            m.userData = NSNumber(value: -1)
            return (b.at, m)
        }
    }

    /// Пока место не выбрано: модель, а если объявлений несколько — их число.
    private func idle(_ s: Spot) {
        if let shown, s.place.items.contains(where: { $0.id == shown }) { return }   // выбранный товар виден с любой высоты
        s.model.isVisible = level <= 0
        s.top.isVisible = level <= 0 && s.place.items.count > 1
        if s.place.items.count > 1 { set(s.top, CityInk.plate(String(s.place.items.count), dark: dark, bright: true), y: 2.4) }
    }

    private func set(_ o: YMKPlacemarkMapObject, _ img: UIImage, y: CGFloat) {
        let st = YMKIconStyle()
        st.anchor = NSValue(cgPoint: CGPoint(x: 0.5, y: y))
        o.setIconWith(img, style: st)
    }

    func select(_ item: CityItem?) {
        shown = item?.id
        for s in places {
            guard let item, s.place.items.contains(item) else { idle(s); continue }
            s.model.isVisible = false
            s.top.isVisible = true
            set(s.top, CityInk.card(item.price, nil, dark: dark), y: 1)
            guard let url = API.shared.media(item.card.photo) else { continue }
            Task { [weak self] in
                guard let img = await ImageCache.shared.load(url, px: 768), let self, self.shown == item.id else { return }
                self.set(s.top, CityInk.card(item.price, img, dark: self.dark), y: 1)
            }
        }
    }

    func setMe(_ p: Meters?, accuracy: Float) {
        guard let all = map?.mapObjects else { return }
        person = p.map { ($0, accuracy) }
        guard let p else { me?.dot.isVisible = false; me?.ring.isVisible = false; return }
        let rough = accuracy > 80, r: Float = rough ? min(accuracy, 3000) : 15, at = point(p), words = rough ? "Вы примерно здесь" : "Вы здесь"
        if me == nil {
            let ring = all.addCircle(with: YMKCircle(center: at, radius: r)), dot = all.addPlacemark()
            dot.zIndex = 30
            me = (dot, ring)
        }
        guard let me else { return }
        me.dot.geometry = at
        me.ring.geometry = YMKCircle(center: at, radius: r)
        let ink = UIColor(hex: dark ? 0xFFFFFF : 0x15171C)
        me.ring.strokeColor = ink.withAlphaComponent(rough ? 0.35 : 0.6)
        me.ring.strokeWidth = 1.5
        me.ring.fillColor = ink.withAlphaComponent(rough ? 0.04 : 0.1)
        me.dot.isVisible = true
        me.ring.isVisible = true
        guard words != meWords else { return }
        meWords = words
        let img = CityInk.person(words, dark: dark)
        set(me.dot, img, y: (img.size.height - 11) / img.size.height)   // середина точки — на месте человека
    }
}

/// Модель для карты Яндекса: читает её на своём потоке, поэтому файл готовим заранее.
private final class ModelFile: NSObject, YRTDataProviderWithId {
    private let name: String, data: Data
    @MainActor init(id: String, dark: Bool) { name = "torgana-\(id)-\(dark)"; data = CityModels.glb(id, size: 42, dark: dark) ?? Data() }
    func providerId() -> String { name }
    func load() -> Data { data }
}

// Карта зовёт эти методы на главном потоке (правило MapKit).
extension YandexStage: @preconcurrency YMKMapInputListener, @preconcurrency YMKMapObjectTapListener, @preconcurrency YMKMapCameraListener, @preconcurrency YMKMapSizeChangedListener {
    func onMapWindowSizeChanged(with mapWindow: YMKMapWindow, newWidth: Int, newHeight: Int) { fit() }

    func onMapTap(with map: YMKMap, point: YMKPoint) { onPick(nil) }
    func onMapLongTap(with map: YMKMap, point: YMKPoint) {}

    func onMapObjectTap(with mapObject: YMKMapObject, point: YMKPoint) -> Bool {
        guard let n = (mapObject.userData as? NSNumber)?.intValue else { return false }
        if n < 0 {   // кружок — подлетаем к его товарам
            onTouch()
            let to = grid.meters(point.latitude, point.longitude), at = bunches.min { ($0.at - to).length < ($1.at - to).length }?.at ?? to
            aim(at, distance > 6000 ? distance / 3.5 : 1300, seconds: 0.7)
            return true
        }
        guard places.indices.contains(n) else { return false }
        onPick(places[n].place)
        return true
    }

    func onCameraPositionChanged(with map: YMKMap, cameraPosition c: YMKCameraPosition, cameraUpdateReason: YMKCameraUpdateReason, finished: Bool) {
        gather()
        if cameraUpdateReason == .gestures { onTouch() }
        // Полёт по нашей команде сообщает и промежуточные места — цель уже записана, берём только итог.
        guard cameraUpdateReason == .gestures || finished else { return }
        target = grid.meters(c.target.latitude, c.target.longitude)
        azimuth = c.azimuth
        tilt = c.tilt
        distance = Float(pow(2, zoomBase - Double(c.zoom)))
        if finished { onMove(target) }
    }
}

/// Окно карты Яндекса.
struct YandexCanvas: UIViewRepresentable {
    let city: YandexStage
    let playing: Bool
    let dark: Bool
    let onTouch: () -> Void
    let onPick: (CityPlace?) -> Void

    func makeUIView(context: Context) -> Frame {
        let v = Frame()
        v.backgroundColor = .clear
        v.city = city
        if let m = city.view {
            m.frame = v.bounds
            m.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            v.addSubview(m)
        }
        return v
    }

    func updateUIView(_ v: Frame, context: Context) {
        city.onTouch = onTouch
        city.onPick = onPick
        city.night(dark)
        city.run(playing)
    }

    static func dismantleUIView(_ v: Frame, coordinator: ()) { v.city?.run(false) }

    final class Frame: UIView {
        weak var city: YandexStage?
        override func layoutSubviews() {
            super.layoutSubviews()
            city?.view?.layoutIfNeeded()
            city?.fit()
        }
    }
}

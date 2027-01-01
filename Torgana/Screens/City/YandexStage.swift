import SwiftUI
@preconcurrency import YandexMapsMobile

/// Проба (1.01.2027, владелец: «Пробный экран сделай»): «Город» на карте Яндекса. Дома, улицы и подписи — их, товары, фото и точка человека — наши.
/// Ключ приходит при сборке (секрет YANDEX_MAPKIT_KEY → Info.plist), в коде его нет. Логотип Яндекса закрывать нельзя — условие их карты.
@MainActor
final class YandexStage: NSObject, CityStage {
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
    private var azimuth: Float = 0
    private var tall: CGFloat = 800
    private var running = false
    private var places: [Spot] = []
    private var me: (dot: YMKPlacemarkMapObject, ring: YMKCircleMapObject)?
    private var meWords = ""
    private var shown: Int?

    /// Место на карте: круг, объёмная модель раздела и фото, которое встаёт вместо неё.
    private struct Spot {
        let place: CityPlace
        let ring: YMKCircleMapObject, model: YMKPlacemarkMapObject, top: YMKPlacemarkMapObject
    }

    /// Одна карта на всё время работы приложения: создавать и разбирать её при каждом переключении дорого, и видеочип не успевает закончить кадр.
    private static var window: YMKMapView?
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
            let v = Self.window ?? Self.make()
            Self.window = v
            view = v
        } else { view = nil }
        super.init()
        map?.mapObjects.clear()
        guard let map else { return }
        view?.mapWindow?.addSizeChangedListener(with: self)
        map.isNightModeEnabled = true
        if !map.setMapStyleWithStyle(Self.graphite) { assertionFailure("стиль карты не принят") }
        map.poiLimit = 0   // чужие кафе и магазины не спорят с нашими товарами
        map.isTiltGesturesEnabled = false
        map.addInputListener(with: self)
        map.addCameraListener(with: self)
        map.mapObjects.addTapListener(with: self)
    }

    /// Ночная карта Яндекса синяя и пёстрая — красим в графит нашего «Города» и убираем мелочи: разметку, светофоры, шлагбаумы, остановки, заборы.
    private static let graphite: String = {
        let rule = { (any: [String], elements: String?, stylers: [String: Any], types: String?) -> [String: Any] in
            var r: [String: Any] = ["tags": ["any": any], "stylers": stylers]
            if let elements { r["elements"] = elements }
            if let types { r["types"] = types }
            return r
        }
        let paint = { (any: [String], color: String) in rule(any, "geometry", ["color": color], nil) }
        let off: [String: Any] = ["visibility": "off"]
        let rules: [[String: Any]] = [
            paint(["landscape"], "#24262C"), paint(["vegetation", "park", "national_park", "cemetery"], "#13251B"), paint(["water"], "#142836"),
            paint(["road"], "#15161A"), rule(["road"], "geometry.outline", ["color": "#2E3038"], nil), paint(["path"], "#2B2D34"),
            paint(["building"], "#3B3C46"), rule(["building"], "geometry.outline", ["color": "#565866"], nil), paint(["transit"], "#33353D"),
            rule(["road", "admin", "water", "landscape"], "label.text.fill", ["color": "#B9BBC4"], nil),
            rule(["road", "admin", "water", "landscape"], "label.text.outline", ["color": "#15161A"], nil),
            rule(["address"], "label.text.fill", ["color": "#7E818C"], nil),
            rule(["road_marking", "crosswalk", "traffic_light", "transit_stop", "transit_schema", "fence", "entrance", "poi"], nil, off, nil),
            rule(["road"], "label.icon", off, "point"),
        ]
        return (try? JSONSerialization.data(withJSONObject: rules)).map { String(decoding: $0, as: UTF8.self) } ?? "[]"
    }()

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
        let low = h - 290 * k, high = 110 * k
        guard w > 10, low > high + 100 else { return }
        window.focusRect = YMKScreenRect(topLeft: YMKScreenPoint(x: 0, y: high), bottomRight: YMKScreenPoint(x: w - 1, y: low))
        map.logo.setAlignmentWith(YMKLogoAlignment(horizontalAlignment: .center, verticalAlignment: .top))
        map.logo.setPaddingWith(YMKLogoPadding(horizontalPadding: 0, verticalPadding: UInt(116 * k)))
        guard tall != view.bounds.height else { return }
        tall = view.bounds.height
        aim(target, seconds: 0)   // масштаб зависит от высоты экрана
    }

    // MARK: Камера

    private func point(_ m: Meters) -> YMKPoint { let d = grid.degrees(m); return YMKPoint(latitude: d.lat, longitude: d.lng) }
    /// Наше расстояние до камеры ↔ масштаб Яндекса: сколько метров помещается в экран по высоте.
    private var zoomBase: Double { log2(156_543.03 * cos(grid.lat * .pi / 180) * max(600, tall) / 0.536) }

    func open(_ g: CityGrid) { grid = g }

    func aim(_ p: Meters, _ d: Float?, seconds: Double) {
        target = p
        distance = min(CityScene.far, max(CityScene.near, d ?? distance))
        let to = YMKCameraPosition(target: point(p), zoom: Float(zoomBase - log2(Double(distance))), azimuth: azimuth, tilt: 52)
        if seconds > 0 { map?.move(with: to, animation: YMKAnimation(type: .smooth, duration: Float(seconds))) } else { map?.move(with: to) }
        onMove(p)
    }

    func overview(_ me: Meters, _ thing: Meters?, seconds: Double) {
        guard let t = thing, (30..<1100).contains(CityShape.length(t - me)) else { aim(me, 900, seconds: seconds); return }
        let d = t - me
        azimuth = (atan2(d.x, -d.y) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
        aim(me + d * 0.55, CityShape.length(d) * 1.8 + 460, seconds: seconds)
    }

    func face(_ p: Meters) {}   // высоты домов Яндекса нам неизвестны — сторону оставляем прежней

    // MARK: Товары и человек

    func clear() {
        map?.mapObjects.clear()
        places = []
        me = nil
        meWords = ""
        shown = nil
    }

    func place(_ list: [CityPlace]) {
        guard let all = map?.mapObjects else { return }
        for s in places { all.remove(with: s.ring); all.remove(with: s.model); all.remove(with: s.top) }
        places = list.enumerated().map { n, p in
            let at = point(p.at), ring = all.addCircle(with: YMKCircle(center: at, radius: CityPlace.radius))
            ring.strokeColor = CityInk.lime
            ring.strokeWidth = 2
            ring.fillColor = CityInk.lime.withAlphaComponent(0.16)
            let model = all.addPlacemark(), id = p.items[0].card.subcategory ?? "all"
            model.geometry = at
            let m = model.useModel()
            m.modelStyle = YMKModelStyle(scale: 1, unitType: .meter, renderMode: .building, variantName: nil)
            m.setDataWithGltfDataProvider(ModelFile(id: id))
            let top = all.addPlacemark()
            top.geometry = at
            top.zIndex = 20
            for o in [ring, model, top] as [YMKMapObject] { o.userData = NSNumber(value: n) }
            let s = Spot(place: p, ring: ring, model: model, top: top)
            idle(s)
            return s
        }
    }

    /// Пока место не выбрано: модель, а если объявлений несколько — их число.
    private func idle(_ s: Spot) {
        s.model.isVisible = true
        s.top.isVisible = s.place.items.count > 1
        if s.place.items.count > 1 { set(s.top, CityInk.plate(String(s.place.items.count), fill: CityInk.lime, ink: CityInk.onLime), y: 2.4) }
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
            set(s.top, Self.card(item.price, nil), y: 1)
            guard let url = API.shared.media(item.card.photo) else { continue }
            Task { [weak self] in
                guard let img = await ImageCache.shared.load(url, px: 768), let self, self.shown == item.id else { return }
                self.set(s.top, Self.card(item.price, img), y: 1)
            }
        }
    }

    /// Та же карточка, что в нашем «Городе»: цена, фото в тонкой рамке, ножка.
    private static func card(_ price: String, _ photo: UIImage?) -> UIImage {
        let ratio = photo.map { min(1.25, max(0.75, $0.size.width / max(1, $0.size.height))) } ?? 0.85
        let h: CGFloat = ratio > 1 ? 124 : 146, w = h * ratio, plate = CityInk.plate(price, fill: CityInk.lime, ink: CityInk.onLime)
        let full = CGSize(width: max(w + 6, plate.size.width), height: plate.size.height + 8 + h + 6 + 24)
        return CityInk.draw(full) { r, ctx in
            plate.draw(at: CGPoint(x: (r.width - plate.size.width) / 2, y: 0))
            let box = CGRect(x: (r.width - w) / 2, y: plate.size.height + 11, width: w, height: h)
            CityInk.lime.setFill()
            UIRectFill(CGRect(x: r.midX - 1.5, y: box.maxY, width: 3, height: 27))
            UIBezierPath(roundedRect: box.insetBy(dx: -3, dy: -3), cornerRadius: 15).fill()
            UIBezierPath(roundedRect: box, cornerRadius: 12).addClip()
            UIColor(hex: 0x24262C).setFill()
            UIRectFill(box)
            guard let photo else { return }
            let k = max(w / photo.size.width, h / photo.size.height), s = CGSize(width: photo.size.width * k, height: photo.size.height * k)
            photo.draw(in: CGRect(x: box.midX - s.width / 2, y: box.midY - s.height / 2, width: s.width, height: s.height))
        }
    }

    func setMe(_ p: Meters?, accuracy: Float) {
        guard let all = map?.mapObjects else { return }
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
        me.ring.strokeColor = UIColor.white.withAlphaComponent(rough ? 0.45 : 0.75)
        me.ring.strokeWidth = 1.5
        me.ring.fillColor = UIColor.white.withAlphaComponent(rough ? 0.05 : 0.12)
        me.dot.isVisible = true
        me.ring.isVisible = true
        guard words != meWords else { return }
        meWords = words
        let plate = CityInk.plate(words, fill: UIColor(hex: 0x17181C, alpha: 0.94), ink: .white), h = plate.size.height + 8 + 20
        let img = CityInk.draw(CGSize(width: plate.size.width, height: h)) { q, _ in
            plate.draw(at: .zero)
            UIColor.white.setFill()
            UIBezierPath(ovalIn: CGRect(x: q.midX - 10, y: h - 20, width: 20, height: 20)).fill()
        }
        set(me.dot, img, y: (h - 10) / h)   // середина белой точки — на месте человека
    }
}

/// Модель для карты Яндекса: читает её на своём потоке, поэтому файл готовим заранее.
private final class ModelFile: NSObject, YRTDataProviderWithId {
    private let name: String, data: Data
    @MainActor init(id: String) { name = "torgana-\(id)"; data = CityModels.glb(id, size: 42) ?? Data() }
    func providerId() -> String { name }
    func load() -> Data { data }
}

// Карта зовёт эти методы на главном потоке (правило MapKit).
extension YandexStage: @preconcurrency YMKMapInputListener, @preconcurrency YMKMapObjectTapListener, @preconcurrency YMKMapCameraListener, @preconcurrency YMKMapSizeChangedListener {
    func onMapWindowSizeChanged(with mapWindow: YMKMapWindow, newWidth: Int, newHeight: Int) { fit() }

    func onMapTap(with map: YMKMap, point: YMKPoint) { onPick(nil) }
    func onMapLongTap(with map: YMKMap, point: YMKPoint) {}

    func onMapObjectTap(with mapObject: YMKMapObject, point: YMKPoint) -> Bool {
        guard let n = (mapObject.userData as? NSNumber)?.intValue, places.indices.contains(n) else { return false }
        onPick(places[n].place)
        return true
    }

    func onCameraPositionChanged(with map: YMKMap, cameraPosition c: YMKCameraPosition, cameraUpdateReason: YMKCameraUpdateReason, finished: Bool) {
        guard cameraUpdateReason == .gestures else { return }
        onTouch()
        target = grid.meters(c.target.latitude, c.target.longitude)
        azimuth = c.azimuth
        distance = min(CityScene.far, max(CityScene.near, Float(pow(2, zoomBase - Double(c.zoom)))))
    }
}

/// Окно карты Яндекса.
struct YandexCanvas: UIViewRepresentable {
    let city: YandexStage
    let playing: Bool
    let onTouch: () -> Void
    let onPick: (CityPlace?) -> Void

    func makeUIView(context: Context) -> Frame {
        let v = Frame()
        v.backgroundColor = CityInk.sky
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

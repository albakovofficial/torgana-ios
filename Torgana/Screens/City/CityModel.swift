import CoreLocation
import SwiftUI

/// «Город»: что рядом, где человек и какие дома уже построены.
/// Точное место живёт только здесь, на телефоне: серверу Торганы уходит округлённое до ~100 м, как в «Рядом», карте — номер квадрата.
@MainActor
final class CityModel: ObservableObject {
    enum Phase: Equatable { case loading, ask, ready, failed(String) }

    @Published private(set) var phase: Phase = .loading
    @Published private(set) var items: [CityItem] = []
    @Published private(set) var picked: CityItem?
    @Published private(set) var me: Meters?
    /// Точное место выключено в настройках iPhone (или его не удаётся определить точнее) — показываем круг.
    @Published private(set) var rough = false
    @Published private(set) var following = true
    @Published private(set) var broken = false
    /// Переезд к далёкому товару: город гаснет, пока строятся дома на новом месте.
    @Published private(set) var veil = true
    @Published private(set) var hasWay = false

    let city: CityScene
    private var grid: CityGrid?
    private var spot: CLLocation?
    private var listener: Task<Void, Never>?
    private var loads: [CityCell: Task<Void, Never>] = [:]
    private var lastNeed: Meters?
    private var lastHigh: Float = 0
    private var queue: [CityCell] = []
    private var wayFrom: Meters?
    private var wayTask: Task<Void, Never>?

    init(_ paint: CityPaint) {
        city = CityScene(paint)
        city.onMove = { [weak self] p in self?.moved(p) }
    }

    // MARK: Начало

    func start(city name: String) async {
        guard phase != .ready else { return }
        phase = .loading
        if allowed {
            listen()
            for _ in 0..<50 where spot == nil { try? await Task.sleep(for: .milliseconds(100)) }
        }
        // Нет геопозиции — считаем оттуда же, откуда «Рядом»: сохранённое место, метро или центр города.
        var ask = NearModel().ask(city: name)
        if let c = spot?.coordinate { ask = NearAsk(lat: (c.latitude * 1000).rounded() / 1000, lng: (c.longitude * 1000).rounded() / 1000, km: 50, category: "") }
        ask.km = 50
        guard ask.lat != nil || ask.city?.isEmpty == false else { phase = .ask; return }
        do {
            let (cards, points, place) = try await Self.fetch(ask)
            guard let at = spot.map({ Spot(lat: $0.coordinate.latitude, lng: $0.coordinate.longitude) }) ?? place ?? points.first.map({ Spot(lat: $0.lat, lng: $0.lng) }) else {
                phase = .failed("Этого города пока нет на карте")
                return
            }
            let g = CityGrid(lat: at.lat, lng: at.lng)
            grid = g
            survey(g)
            items = points.compactMap { p in cards[p.id].map { CityItem(card: $0, place: p.place, at: g.meters(p.lat, p.lng)) } }
                .sorted { CityShape.length($0.at) < CityShape.length($1.at) }
            city.place(Self.group(items))
            showMe()
            phase = .ready
            city.overview(me ?? Meters(0, 0), nearest?.at, seconds: 0)
            await wait(for: Meters(0, 0), seconds: 8)
            try? await Task.sleep(for: .milliseconds(250))   // первый кадр видеочип собирает дольше остальных — пусть под заставкой
            withAnimation(.easeOut(duration: 0.5)) { veil = false }
            #if DEBUG
            if let n = Int(UserDefaults.standard.string(forKey: "cityPick") ?? ""), items.indices.contains(n) { await select(items[n]) }   // снимки CI
            #endif
        } catch {
            if !error.isCancellation { phase = .failed(error.userMessage()) }
        }
    }

    /// Карточки (по ним видно раздел) и точки — те же ответы, что у «Рядом» и его карты.
    private static func fetch(_ ask: NearAsk) async throws -> ([Int: ListingCard], [NearPoint], Spot?) {
        var body = ask
        body.limit = 48
        async let map: NearPoints = API.shared.post("/api/near/map", ask)
        let near: NearResponse = try await API.shared.post("/api/near", body)
        var cards = near.groups.flatMap(\.items)
        for g in near.groups {
            var have = g.items.count
            while have < min(g.total, 120) {
                body.group = g.id
                body.offset = have
                guard let page: ListingsPage = try? await API.shared.post("/api/near", body), !page.items.isEmpty else { break }
                cards += page.items
                have += page.items.count
            }
        }
        return (Dictionary(cards.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }), try await map.items, near.place.at)
    }

    /// Объявления ближе полусотни метров друг к другу (одно метро, один дом) — одно место.
    private static func group(_ items: [CityItem]) -> [CityPlace] {
        var spots: [(Meters, [CityItem])] = []
        for i in items {
            if let k = spots.firstIndex(where: { CityShape.length($0.0 - i.at) < CityPlace.radius * 2 }) { spots[k].1.append(i) } else { spots.append((i.at, [i])) }
        }
        return spots.map { CityPlace(at: $0.0, items: $0.1) }
    }

    // MARK: Где человек

    private var allowed: Bool {
        #if DEBUG
        if fake != nil { return true }
        #endif
        return OneShotLocation.shared.allowed
    }

    #if DEBUG
    /// Снимки CI: «-cityAt 55.7895,49.1185».
    private var fake: CLLocation? {
        let p = (UserDefaults.standard.string(forKey: "cityAt") ?? "").split(separator: ",").compactMap { Double($0) }
        let wide = UserDefaults.standard.bool(forKey: "cityRough")
        return p.count == 2 ? CLLocation(coordinate: .init(latitude: p[0], longitude: p[1]), altitude: 0, horizontalAccuracy: wide ? 400 : 8, verticalAccuracy: 1, timestamp: .now) : nil
    }
    #endif

    /// «Показать, где я»: спросить доступ и начать заново уже от человека.
    func locate(city name: String) async throws {
        _ = try await OneShotLocation.shared.spot()
        stop()
        spot = nil
        veil = true
        phase = .loading
        drop()
        await start(city: name)
    }

    func listen() {
        guard listener == nil, allowed else { return }
        #if DEBUG
        if let fake { got(fake); return }
        #endif
        listener = Task { [weak self] in
            do {
                for try await u in CLLocationUpdate.liveUpdates() {
                    if Task.isCancelled { return }
                    if let l = u.location { self?.got(l) }
                }
            } catch { self?.listener = nil }
        }
    }

    /// Экран закрыт — место больше не определяем.
    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func got(_ l: CLLocation) {
        guard l.horizontalAccuracy >= 0 else { return }
        if let s = spot, l.distance(from: s) < 3, abs(l.horizontalAccuracy - s.horizontalAccuracy) < s.horizontalAccuracy * 0.2 { return }
        spot = l
        showMe()
    }

    private func showMe() {
        guard let g = grid, let l = spot else { return }
        let p = g.meters(l.coordinate.latitude, l.coordinate.longitude)
        let step = me.map { p - $0 }
        me = p
        rough = l.horizontalAccuracy > 80
        city.setMe(p, accuracy: Float(l.horizontalAccuracy))
        if following, picked == nil, !veil, let step { city.aim(city.target + step, seconds: 0.9) }   // человек идёт — город едет с ним
        if let i = picked, wayFrom.map({ CityShape.length($0 - p) > 12 }) ?? true { lead(to: i) }
    }

    // MARK: Дома

    private func moved(_ p: Meters) {
        let d = city.distance
        if let l = lastNeed, CityShape.length(l - p) < d * 0.07, abs(d - lastHigh) < lastHigh * 0.1 { return }
        need()
    }

    /// Какие квадраты видны и каких не хватает: вблизи — с объёмными домами, выше — лёгкие, плоские.
    private func need() {
        guard let g = grid, phase == .ready else { return }
        (lastNeed, lastHigh) = (city.target, city.distance)
        guard city.distance < CityLook.plates.upperBound else { queue = []; city.want([]); return }   // отсюда видны только улицы — они уже есть
        let f = city.frame, cells = CityCell.seen(f.grown(1.1), grid: g)
        city.want(cells)
        city.keep(Set(CityCell.seen(f.grown(city.distance < 1000 ? 2.4 : 1.5), grid: g)))
        queue = cells.filter { !city.has($0, full: full) }
        pump()
    }

    private var full: Bool { city.distance < CityLook.sink.upperBound }

    /// Строим по три квадрата сразу, ближние первыми: уехали — лишние из очереди выпадают.
    private func pump() {
        while loads.count < 3, !queue.isEmpty, let g = grid { build(queue.removeFirst(), g) }
    }

    /// Город издалека — из файла в приложении. Где файла нет, выше домов не поднимаемся.
    private func survey(_ g: CityGrid) {
        let c = CityCell(lat: g.lat, lng: g.lng)
        Task { [weak self, city] in
            let far = await Task.detached(priority: .userInitiated) { CityPack.far(c, grid: g).map(CityFarShapes.init) }.value
            guard let self, self.grid == g else { return }
            await city.set(far: far)
            #if DEBUG
            if let d = Float(UserDefaults.standard.string(forKey: "cityHigh") ?? "") {   // снимки CI с заданной высоты
                try? await Task.sleep(for: .seconds(6))
                city.aim(city.target, d, seconds: 1)
            }
            #endif
        }
    }

    /// Кнопки «+» и «−».
    func zoom(_ k: Float) {
        touched()
        city.aim(city.target, city.distance / k, seconds: 0.35)
    }

    @discardableResult
    private func build(_ c: CityCell, _ g: CityGrid) -> Task<Void, Never>? {
        if let t = loads[c] { return t }
        let full = full
        guard !city.has(c, full: full) else { return nil }
        let clear = items.map(\.at)
        let t = Task { [weak self, city] in
            do {
                let b = try await CityMap.shared.block(c, grid: g, clear: clear, radius: CityPlace.radius * 0.8, full: full)
                guard let self, self.grid == g, !Task.isCancelled else { return }
                await city.add(b)
            } catch {
                if !error.isCancellation, let self, self.grid == g { self.broken = true }
            }
            guard let self, self.grid == g else { return }
            self.loads[c] = nil
            if self.full != full { self.need() } else { self.pump() }   // пока строили, приблизились — теперь нужны объёмные
        }
        loads[c] = t
        return t
    }

    func retry() {
        broken = false
        need()
    }

    /// Дождаться ближнего квадрата, но не дольше seconds: медленная карта не должна держать пустой экран.
    private func wait(for p: Meters, seconds: Double) async {
        guard let g = grid, let c = CityCell.around(p, r: 1, grid: g).first else { return }
        let end = Date.now.addingTimeInterval(seconds)
        build(c, g)
        while loads[c] != nil, Date.now < end { try? await Task.sleep(for: .milliseconds(100)) }
    }

    private func drop() {
        loads.values.forEach { $0.cancel() }
        loads = [:]
        picked = nil
        lastNeed = nil
        following = true
        hasWay = false
        queue = []
        city.setWay(nil)
        city.clear()
    }

    // MARK: Товары

    func km(_ i: CityItem) -> Double? { me.map { Double(CityShape.length($0 - i.at)) / 1000 } ?? i.card.km }

    /// «≈ 900 м» — в том же виде, что в «Рядом».
    func far(_ i: CityItem) -> String? {
        var c = i.card
        c.km = km(i)
        return c.kmText
    }

    func touched() { following = false }

    func home() {
        Task {
            await close()
            following = true
            let p = me ?? Meters(0, 0)
            await go(p) { $0.overview(p, self.nearest?.at, seconds: $1) }
        }
    }

    func close() async {
        guard picked != nil else { return }
        wayTask?.cancel()
        hasWay = false
        city.setWay(nil)
        city.select(nil)
        withAnimation(.smooth(duration: 0.3)) { picked = nil }
        city.aim(city.target, max(city.distance, 760), seconds: 0.7)
    }

    /// Ближайшее к человеку, а без геопозиции — к центру.
    var nearest: CityItem? { items.min { (km($0) ?? .infinity) < (km($1) ?? .infinity) } }

    func step(_ d: Int) {
        guard let p = picked, let i = items.firstIndex(of: p) else { return }
        Task { await select(items[(i + d + items.count) % items.count]) }
    }

    func select(_ i: CityItem) async {
        following = false
        wayTask?.cancel()
        hasWay = false
        wayFrom = nil
        city.setWay(nil)
        city.select(i)
        withAnimation(.smooth(duration: 0.3)) { picked = i }
        await go(i.at) { c, s in c.face(i.at); c.aim(i.at, 620, seconds: s) }
        if picked == i { lead(to: i) }
    }

    /// Рядом — плавно подлетаем, далеко — гасим и открываем уже на месте.
    private func go(_ p: Meters, look: (CityScene, Double) -> Void) async {
        if CityShape.length(p - city.target) < 1600 { look(city, 1.0); return }
        withAnimation(.easeIn(duration: 0.22)) { veil = true }
        try? await Task.sleep(for: .milliseconds(240))
        look(city, 0)
        await wait(for: p, seconds: 6)
        look(city, 0)   // дома появились — теперь видно, с какой стороны смотреть
        withAnimation(.easeOut(duration: 0.45)) { veil = false }
    }

    /// Путь по улицам — если до товара можно дойти (до двух километров) и точка человека точная.
    private func lead(to i: CityItem) {
        guard let p = me, !rough, let g = grid else { return }
        let m = CityShape.length(p - i.at)
        guard m < 2000, m > CityPlace.radius else { return }
        wayFrom = p
        wayTask?.cancel()
        wayTask = Task { [weak self] in
            guard let self else { return }
            var cells = Set<CityCell>()
            for k in stride(from: Float(0), through: 1, by: 0.25) { cells.formUnion(CityCell.around(p + (i.at - p) * k, r: 150, grid: g)) }
            for t in cells.compactMap({ self.build($0, g) }) { await t.value }
            let streets = city.streets
            let line = await Task.detached { () -> [Meters]? in
                var w = CityWay()
                w.add(streets)
                return w.path(from: p, to: i.at, stop: CityPlace.radius)
            }.value
            guard !Task.isCancelled, self.picked == i else { return }
            city.setWay(line)
            self.hasWay = line != nil
        }
    }
}

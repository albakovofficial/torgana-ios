import CoreLocation
import SwiftUI

/// «Город»: что рядом и где человек. Карту рисует Яндекс (YandexStage), здесь — товары, место и выбор.
/// Точное место живёт только здесь, на телефоне: серверу Торганы уходит округлённое до ~100 м, как в «Рядом».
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
    /// Смотрят другой город: товары — оттуда, а «рядом со мной» уже не про них.
    @Published private(set) var away = false
    @Published private(set) var veil = true

    let city = YandexStage()
    private var grid: CityGrid?
    private var spot: CLLocation?
    private var listener: Task<Void, Never>?
    /// Вокруг какой точки загружены товары.
    private var center = Meters(0, 0)
    private var roaming: Task<Void, Never>?

    init() { city.onMove = { [weak self] p in self?.roam(to: p) } }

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
            city.open(g)
            center = Meters(0, 0)
            away = false
            show(cards, points, g)
            showMe()
            phase = .ready
            city.overview(me ?? Meters(0, 0), nearest?.at, seconds: 0)
            withAnimation(.easeOut(duration: 0.5)) { veil = false }
            #if DEBUG
            if let n = Int(UserDefaults.standard.string(forKey: "cityPick") ?? ""), items.indices.contains(n) { select(items[n]) }   // снимки CI
            if let d = Float(UserDefaults.standard.string(forKey: "cityHigh") ?? "") { city.aim(city.target, d, seconds: 0) }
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

    private func show(_ cards: [Int: ListingCard], _ points: [NearPoint], _ g: CityGrid) {
        items = points.compactMap { p in cards[p.id].map { CityItem(card: $0, place: p.place, at: g.meters(p.lat, p.lng)) } }
            .sorted { ($0.at - center).length < ($1.at - center).length }
        city.place(CityPlace.group(items))
    }

    /// Перелетели в другой город — показываем товары оттуда. Область и страна целиком новых товаров не просят: с такой высоты виден не город.
    private func roam(to p: Meters) {
        roaming?.cancel()
        guard let g = grid, phase == .ready, picked == nil, city.distance < 60_000, (p - center).length > 30_000 else { return }
        roaming = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))   // карту ещё ведут — ждём остановки
            guard !Task.isCancelled else { return }
            let at = g.degrees(p)
            let ask = NearAsk(lat: (at.lat * 1000).rounded() / 1000, lng: (at.lng * 1000).rounded() / 1000, km: 50, category: "")
            guard let (cards, points, _) = try? await Self.fetch(ask), let self, !Task.isCancelled, self.grid == g, self.picked == nil else { return }
            self.center = p
            self.away = (p - (self.me ?? Meters(0, 0))).length > 30_000
            self.show(cards, points, g)
        }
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
    }

    private func drop() {
        roaming?.cancel()
        picked = nil
        items = []
        following = true
        city.clear()
    }

    // MARK: Товары

    func km(_ i: CityItem) -> Double? { me.map { Double(($0 - i.at).length) / 1000 } ?? i.card.km }

    /// «≈ 900 м» — в том же виде, что в «Рядом».
    func far(_ i: CityItem) -> String? {
        var c = i.card
        c.km = km(i)
        return c.kmText
    }

    func touched() { following = false }

    /// Кнопки «+» и «−».
    func zoom(_ step: Float) {
        touched()
        city.zoom(step)
    }

    func home() {
        close(back: false)
        following = true
        let p = me ?? Meters(0, 0)
        city.overview(p, away ? nil : nearest?.at, seconds: (p - city.target).length < 3000 ? 0.9 : 1.5)
    }

    func close(back: Bool = true) {
        guard picked != nil else { return }
        city.select(nil)
        withAnimation(.smooth(duration: 0.3)) { picked = nil }
        if back, city.distance < 760 { city.aim(city.target, 900, seconds: 0.6) }
    }

    /// Ближайшее к человеку; без геопозиции — к центру, в другом городе — к тому месту, куда смотрят.
    var nearest: CityItem? {
        if away { return items.min { ($0.at - city.target).length < ($1.at - city.target).length } }
        return items.min { (km($0) ?? .infinity) < (km($1) ?? .infinity) }
    }

    func step(_ d: Int) {
        guard let p = picked, let i = items.firstIndex(of: p) else { return }
        select(items[(i + d + items.count) % items.count])
    }

    func select(_ i: CityItem) {
        following = false
        city.select(i)
        withAnimation(.smooth(duration: 0.3)) { picked = i }
        city.aim(i.at, 620, seconds: (i.at - city.target).length < 3000 ? 1 : 1.5)
    }
}

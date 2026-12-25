import CoreLocation
import SwiftUI

// «Рядом» (25.12, вариант А «Круг», карта — по кнопке), как на сайте (near.js): всё считает сервер (lib/near.js) —
// группы по удалённости, соседние города и координаты круга.

struct Spot: Codable, Equatable, Hashable {
    let lat: Double
    let lng: Double
    var coordinate: CLLocationCoordinate2D { .init(latitude: lat, longitude: lng) }
}

/// Запрос «Рядом». Геопозиция уходит в теле запроса, сервер её не хранит.
struct NearAsk: Encodable, Equatable {
    var city: String?
    var metro: String?
    var lat: Double?
    var lng: Double?
    var km: Int
    var category: String
    var limit: Int?
    var group: String?
    var offset: Int?
}

struct NearResponse: Decodable {
    struct Place: Decodable { let city: String; let metro: String; let by: String; let known: Bool; let at: Spot? }
    struct Group: Decodable, Identifiable { let id: String; let total: Int; var items: [ListingCard] }
    let place: Place
    let km: Int
    let total: Int
    let cities: Int
    let radar: NearRadar
    let groups: [Group]
}

/// Круг: кольца (доли радиуса) и до четырёх городов — точка и подпись, в координатах рамки w × h.
struct NearRadar: Decodable, Equatable {
    struct Town: Decodable, Equatable, Identifiable {
        let name: String
        let n: Int, km: Int
        let dx: Double, dy: Double, x: Double, y: Double, w: Double
        var id: String { name }
    }
    let w: Double, h: Double, rx: Double, ry: Double
    let rings: [Double]
    let towns: [Town]
}

struct NearPoint: Decodable, Identifiable, Hashable {
    let id: Int
    let lat: Double, lng: Double
    let title: String
    let price: Int?
    let priceUnit: String?
    let photo: String?
    let place: String
}

struct NearPoints: Decodable { let items: [NearPoint] }

@MainActor
final class NearModel: ObservableObject {
    static let stops = [3, 10, 25, 50, 100]
    private static let store = UserDefaults.standard

    @Published var km: Int { didSet { Self.store.set(km, forKey: "nearKm") } }
    @Published var category = ""
    @Published private(set) var metro: String { didSet { Self.store.set(metro, forKey: "nearMetro") } }
    /// Место определяют один раз (владелец, 26.12): помним на этом iPhone, заново — только по кнопке «Уточнить». На сервере не хранится.
    @Published private(set) var here: Spot? {
        didSet { Self.store.set(here.map { [$0.lat, $0.lng] }, forKey: "nearHere") }
    }
    @Published private(set) var data: NearResponse?
    @Published private(set) var groups: [NearResponse.Group] = []
    @Published private(set) var loading = false
    @Published private(set) var locating = false
    @Published private(set) var error: String?
    @Published private(set) var expanding = ""
    private var triedHere = false
    private var gen = 0

    init() {
        let saved = Self.store.integer(forKey: "nearKm")
        km = Self.stops.contains(saved) ? saved : 50
        metro = Self.store.string(forKey: "nearMetro") ?? ""
        if let p = Self.store.array(forKey: "nearHere") as? [Double], p.count == 2 { here = Spot(lat: p[0], lng: p[1]) }
    }

    func ask(city: String) -> NearAsk {
        if let here { return NearAsk(lat: here.lat, lng: here.lng, km: km, category: category) }
        return NearAsk(city: city, metro: metro.isEmpty ? nil : metro, km: km, category: category)
    }

    /// Чистая загрузка; ползунок двигают подряд — ждём, пока остановится.
    func load(city: String) async {
        if !triedHere {
            triedHere = true
            // Определяли в прежней сборке, когда место не запоминалось, — молча в последний раз.
            if here == nil, Self.store.bool(forKey: "nearGeo"), OneShotLocation.shared.allowed { here = try? await OneShotLocation.shared.spot() }
        }
        guard here != nil || !city.isEmpty else { data = nil; groups = []; return }
        if data != nil {
            try? await Task.sleep(for: .milliseconds(250))
            if Task.isCancelled { return }
        }
        gen += 1
        let g = gen
        loading = true
        var body = ask(city: city)
        body.limit = 4
        do {
            let r: NearResponse = try await API.shared.post("/api/near", body)
            guard g == gen else { return }
            data = r
            groups = r.groups
            error = nil
        } catch {
            // Отмена — запрос сменился, ответ покажет следующий.
            if g == gen && !error.isCancellation { self.error = error.userMessage() }
        }
        if g == gen { loading = false }
    }

    /// «Все N ›» и «Показать ещё»: следующие карточки группы — на месте.
    func expand(_ id: String, city: String) async throws {
        guard expanding.isEmpty, let i = groups.firstIndex(where: { $0.id == id }) else { return }
        expanding = id
        defer { expanding = "" }
        let g = gen
        var body = ask(city: city)
        body.group = id
        body.offset = groups[i].items.count
        body.limit = 24
        let page: ListingsPage = try await API.shared.post("/api/near", body)
        guard g == gen, groups.indices.contains(i), groups[i].id == id else { return }
        let have = Set(groups[i].items.map(\.id))
        groups[i].items += page.items.filter { !have.contains($0.id) }
    }

    func locate() async throws {
        locating = true
        defer { locating = false }
        here = try await OneShotLocation.shared.spot()
        Self.store.set(true, forKey: "nearGeo")
    }

    func setMetro(_ name: String) { forgetHere(); metro = name }
    func cityChanged() { forgetHere(); metro = "" }
    private func forgetHere() {
        here = nil
        Self.store.set(false, forKey: "nearGeo")
    }
}

/// Одно определение места по нажатию. Точность — до сотни метров: сервер всё равно считает до метро и центров городов.
@MainActor
final class OneShotLocation: NSObject, CLLocationManagerDelegate {
    static let shared = OneShotLocation()
    private let manager = CLLocationManager()
    private var waiting: CheckedContinuation<Spot, Error>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    var allowed: Bool { [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus) }

    func spot() async throws -> Spot {
        guard waiting == nil else { throw APIError(status: 0, message: "Уже определяем место") }
        return try await withCheckedThrowingContinuation { c in
            waiting = c
            if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() } else { proceed() }
        }
    }

    private func proceed() {
        guard waiting != nil, manager.authorizationStatus != .notDetermined else { return }
        if allowed { manager.requestLocation() } else {
            finish(.failure(APIError(status: 0, message: "Доступ к геопозиции закрыт. Его можно открыть в Настройках iPhone, раздел «Торгана»")))
        }
    }

    private func finish(_ r: Result<Spot, Error>) {
        waiting?.resume(with: r)
        waiting = nil
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated { proceed() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let c = locations.last?.coordinate else { return }
        // До тысячных градуса (около 100 м): точнее не нужно.
        let spot = Spot(lat: (c.latitude * 1000).rounded() / 1000, lng: (c.longitude * 1000).rounded() / 1000)
        MainActor.assumeIsolated { finish(.success(spot)) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        MainActor.assumeIsolated { finish(.failure(APIError(status: 0, message: "Не получилось определить место"))) }
    }
}

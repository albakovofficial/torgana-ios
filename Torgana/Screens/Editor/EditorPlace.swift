import CoreLocation
import MapKit
import SwiftUI

// Место объявления (26.12, сайт 1.132.0): улица или район и точка на карте до 100 м. По ней объявление стоит на карте и в «Рядом».
// Номер дома не спрашиваем: точный адрес продавец сообщает в чате.
struct EditorPlace: Codable, Equatable {
    var text = ""
    var spot: Spot?
    var isEmpty: Bool { text.isEmpty && spot == nil }
    var title: String { text.isEmpty ? "Точка на карте" : text }
    /// Для сервера и черновика: null — места нет.
    var json: [String: JSONValue] {
        ["district": .string(text), "point": spot.map { JSONValue.object(["lat": .number($0.lat), "lng": .number($0.lng)]) } ?? .null]
    }

    init(text: String = "", spot: Spot? = nil) { self.text = text; self.spot = spot }
    init(json x: [String: JSONValue]) {
        text = x["district"]?.string ?? ""
        if case .number(let a)? = x["point"]?["lat"], case .number(let b)? = x["point"]?["lng"] { spot = Spot(lat: a, lng: b) }
    }
}

/// Карты Apple: место по словам и название улицы по точке. Ответы разбираем сразу — наружу уходят только строки и числа.
enum PlaceFinder {
    static func find(_ q: String, near c: Spot?) async -> Spot? {
        await withCheckedContinuation { done in
            let r = MKLocalSearch.Request()
            r.naturalLanguageQuery = q
            if let c { r.region = MKCoordinateRegion(center: c.coordinate, latitudinalMeters: 40_000, longitudinalMeters: 40_000) }
            MKLocalSearch(request: r).start { a, _ in
                done.resume(returning: a?.mapItems.first.map { Spot(lat: $0.placemark.coordinate.latitude, lng: $0.placemark.coordinate.longitude) })
            }
        }
    }

    /// Улица без номера дома, нет её — район.
    static func name(_ s: Spot) async -> String? {
        await withCheckedContinuation { done in
            CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: s.lat, longitude: s.lng), preferredLocale: Locale(identifier: "ru_RU")) { a, _ in
                done.resume(returning: a?.first.flatMap { $0.thoroughfare ?? $0.subLocality })
            }
        }
    }
}

/// Подсказки улиц, пока печатают.
@MainActor
final class PlaceHints: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    struct Hint: Identifiable, Equatable { let title: String; let sub: String; var id: String { title + sub } }
    @Published var list: [Hint] = []
    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = .address
    }

    func ask(_ q: String, city: String, near c: Spot?) {
        guard q.count >= 3 else { list = []; return }
        if let c { completer.region = MKCoordinateRegion(center: c.coordinate, latitudinalMeters: 40_000, longitudinalMeters: 40_000) }
        completer.queryFragment = "\(city), \(q)"
    }

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        MainActor.assumeIsolated { list = self.completer.results.prefix(4).map { Hint(title: $0.title, sub: $0.subtitle) } }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        MainActor.assumeIsolated { list = [] }
    }
}

/// «Где товар?»: поле с подсказками и карта, метка стоит посередине — двигают карту.
struct EditorPlaceSheet: View {
    let city: String
    @Binding var place: EditorPlace
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var app: AppState
    @StateObject private var hints = PlaceHints()
    @State private var text = ""
    @State private var spot: Spot?
    @State private var center: Spot?      // центр города — откуда искать
    @State private var camera: MapCameraPosition = .automatic
    @State private var aimed: Spot?       // куда карту поставили мы сами
    @State private var arrived = false    // и она туда доехала
    @State private var ready = false
    @State private var typed = false      // написали сами и ещё не искали
    @State private var lost = false       // на карте не нашлось
    @FocusState private var focus: Bool

    private struct Center: Decodable { let at: Spot? }

    var body: some View {
        VStack(spacing: 0) {
            SoftSheetHeader(title: "Где товар?", left: ("Закрыть", { dismiss() }), right: ("Готово", { Task { if typed { await go(text) }; save() } }))
            VStack(alignment: .leading, spacing: 12) {
                Text("Улица или район. Номер дома не нужен: покупатели увидят место примерно.")
                    .font(.on(14.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .semibold)).foregroundStyle(T.muted)
                    TextField("Например: Невский проспект", text: $text).font(.on(16)).focused($focus).submitLabel(.search)
                        .onSubmit { Task { await go(text) } }
                    if !text.isEmpty {
                        Button { text = ""; typed = false; hints.list = [] } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 17)).foregroundStyle(T.faint) }
                            .buttonStyle(QuietStyle()).accessibilityLabel("Очистить")
                    }
                }
                .padding(.horizontal, 16).frame(height: 52)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.sunken))
                if focus && !hints.list.isEmpty { hintList }
                if !app.maps {
                    Label("Карта пока отключена: объявление встанет по метро или центру города", systemImage: "info.circle")
                        .font(.on(13.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true).padding(.top, 2)
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 14)
            if app.maps { map } else { Spacer(minLength: 0) }
        }
        .background(T.bg.ignoresSafeArea())
        .presentationBackground(T.bg)
        .presentationDragIndicator(.visible)
        .presentationDetents(app.maps ? [.large] : [.medium])
        .interactiveDismissDisabled(app.maps)   // карту двигают пальцем — шторка не должна закрываться от того же жеста
        .onChange(of: text) { _, q in if focus && app.maps { typed = !q.isEmpty; hints.ask(q, city: city, near: center) } }
        .task { await start() }
    }

    private var hintList: some View {
        VStack(spacing: 0) {
            ForEach(hints.list) { h in
                Button { Task { await go("\(h.title), \(h.sub)") } } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(h.title).font(.on(15, .semibold)).foregroundStyle(T.text)
                        if !h.sub.isEmpty { Text(h.sub).font(.on(12.5)).foregroundStyle(T.muted) }
                    }
                    .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16).frame(height: 50).contentShape(Rectangle())
                    .overlay(alignment: .bottom) { if h != hints.list.last { T.line.frame(height: 1).padding(.leading, 16) } }
                }
                .buttonStyle(.plain)
            }
        }
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.card))
    }

    private var map: some View {
        Map(position: $camera)
            .mapStyle(.standard(pointsOfInterest: .excludingAll))
            .mapControlVisibility(.hidden)
            .onMapCameraChange(frequency: .onEnd) { c in moved(Spot(lat: rounded(c.region.center.latitude), lng: rounded(c.region.center.longitude))) }
            .overlay {
                Image(systemName: "mappin").font(.system(size: 38, weight: .bold)).foregroundStyle(T.accentFill)
                    .offset(y: -19).allowsHitTesting(false).accessibilityHidden(true)
            }
            .overlay(alignment: .bottom) {
                Text(lost ? "Не нашлось — подвиньте карту сами" : "Двигайте карту — метка останется посередине").font(.on(13, .semibold)).foregroundStyle(T.text2)
                    .padding(.horizontal, 14).frame(height: 34).background(Capsule().fill(T.card)).padding(.bottom, 24).allowsHitTesting(false)
            }
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24, style: .continuous))
            .ignoresSafeArea(edges: .bottom)
    }

    private func rounded(_ x: Double) -> Double { (x * 1000).rounded() / 1000 }

    private func start() async {
        text = place.text
        spot = place.spot
        guard app.maps else { focus = text.isEmpty; return }
        center = (try? await API.shared.get("/api/cities/center", query: ["city": city]) as Center)?.at
        if center == nil { center = await PlaceFinder.find(city, near: nil) }
        if let s = place.spot { aim(s, km: 1.2) } else if !text.isEmpty { await go(text) } else if let center { aim(center, km: 9) }
        ready = true
    }

    private func aim(_ s: Spot, km: Double) {
        aimed = s
        arrived = false
        Task { try? await Task.sleep(for: .seconds(1.5)); if aimed == s { arrived = true } }   // карта уже стояла там — ждать нечего
        withAnimation { camera = .region(MKCoordinateRegion(center: s.coordinate, latitudinalMeters: km * 1000, longitudinalMeters: km * 1000)) }
    }

    /// Нашли улицу — карта переезжает туда; название берём по точке, без номера дома.
    private func go(_ q: String) async {
        focus = false
        typed = false
        hints.list = []
        guard !q.isEmpty, app.maps else { return }
        guard let s = await PlaceFinder.find("\(city), \(q)", near: center) else { lost = true; return }
        lost = false
        let r = Spot(lat: rounded(s.lat), lng: rounded(s.lng))
        spot = r
        aim(r, km: 1.2)
        if let n = await PlaceFinder.name(r) { text = n }
    }

    /// Карта остановилась: если двигал человек — место его, и название по точке.
    private func moved(_ s: Spot) {
        // Карта доложила о месте, куда её поставили мы (иногда с опозданием), — это не выбор человека.
        if let a = aimed, abs(a.lat - s.lat) < 0.0015, abs(a.lng - s.lng) < 0.0025 { arrived = true; return }
        guard ready, arrived, s != spot else { return }
        aimed = nil
        lost = false; typed = false
        spot = s
        Task { if let n = await PlaceFinder.name(s), spot == s, !focus { text = n } }
    }

    private func save() {
        let t = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        // Без карты точку не найти: прежняя остаётся, только если улицу не меняли.
        place = EditorPlace(text: t, spot: app.maps || t == place.text ? spot : nil)
        Haptic.success()
        dismiss()
    }
}

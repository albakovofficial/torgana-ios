import MapKit
import SwiftUI

/// Карта «Рядом» — родная карта iPhone. Точка стоит у метро или в центре города: точный адрес не показываем никогда.
/// Близкие точки собраны в одну с числом: нажали — карта приближается, а если место одно — внизу ряд карточек.
struct NearMap: View {
    let ask: NearAsk
    let origin: Spot?
    /// Место определили по геопозиции — показываем точку «я здесь»; от центра города или метро хватает круга.
    let me: Bool
    let km: Int
    @State private var points: [NearPoint] = []
    @State private var camera: MapCameraPosition = .automatic
    @State private var span = 1.0
    @State private var picked: [NearPoint] = []
    @State private var failed = false

    private struct Cluster: Identifiable {
        let points: [NearPoint]
        var id: String { "\(points.count)-\(points[0].id)" }
        var at: CLLocationCoordinate2D {
            .init(latitude: points.map(\.lat).reduce(0, +) / Double(points.count), longitude: points.map(\.lng).reduce(0, +) / Double(points.count))
        }
        var single: Bool { Set(points.map { Spot(lat: $0.lat, lng: $0.lng) }).count == 1 }
    }

    /// Точка входит в ближайшую группу, если их метки на экране налезли бы друг на друга (цена — до пятой части ширины карты).
    private var clusters: [Cluster] {
        var groups: [[NearPoint]] = []
        for p in points {
            let k = cos(p.lat * .pi / 180)
            if let i = groups.firstIndex(where: { abs($0[0].lng - p.lng) < span * 0.21 && abs($0[0].lat - p.lat) < span * k * 0.11 }) { groups[i].append(p) } else { groups.append([p]) }
        }
        return groups.map(Cluster.init)
    }

    var body: some View {
        VStack(spacing: 12) {
            Map(position: $camera) {
                if let origin {
                    MapCircle(center: origin.coordinate, radius: CLLocationDistance(km * 1000))
                        .foregroundStyle(T.accentFill.opacity(0.07)).stroke(T.accentFill.opacity(0.4), lineWidth: 1.5)
                    if me {
                        Annotation("", coordinate: origin.coordinate) {
                            Circle().fill(T.orange).frame(width: 16, height: 16).overlay(Circle().strokeBorder(.white, lineWidth: 3)).accessibilityHidden(true)
                        }
                    }
                }
                ForEach(clusters) { c in
                    Annotation("", coordinate: c.at) { Button { tap(c) } label: { pin(c) }.buttonStyle(.plain) }
                }
            }
            .mapStyle(.standard(emphasis: .muted, pointsOfInterest: .excludingAll))
            .mapControlVisibility(.hidden)
            .onMapCameraChange(frequency: .onEnd) { ctx in span = ctx.region.span.longitudeDelta }
            .frame(height: 330)
            .overlay {
                if failed { Text("Карта сейчас не загрузилась").font(.on(14, .semibold)).foregroundStyle(T.text2).padding(12).background(Capsule().fill(T.card)) }
            }
            if !picked.isEmpty { cards }
        }
        .task(id: ask) { await load() }
    }

    private func load() async {
        picked = []
        aim(origin?.coordinate, km: Double(km))
        do {
            let r: NearPoints = try await API.shared.post("/api/near/map", ask)
            points = r.items
            failed = false
        } catch { if !error.isCancellation { failed = true } }
    }

    private func aim(_ center: CLLocationCoordinate2D?, km: Double) {
        guard let center else { return }
        camera = .region(MKCoordinateRegion(center: center, latitudinalMeters: km * 2300, longitudinalMeters: km * 2300))
        span = km * 2.3 / (111 * max(0.2, cos(center.latitude * .pi / 180)))
    }

    private func tap(_ c: Cluster) {
        Haptic.select()
        if c.single { withAnimation(.smooth(duration: 0.25)) { picked = c.points }; return }
        let lats = c.points.map(\.lat), lngs = c.points.map(\.lng)
        let height = ((lats.max() ?? 0) - (lats.min() ?? 0)) * 111
        let width = ((lngs.max() ?? 0) - (lngs.min() ?? 0)) * 111 * cos(c.at.latitude * .pi / 180)
        withAnimation { aim(c.at, km: max(0.6, max(height, width) * 0.7)) }
    }

    private func pin(_ c: Cluster) -> some View {
        let on = !picked.isEmpty && picked == c.points
        return Group {
            if c.points.count == 1 {
                Text(Fmt.price(c.points[0].price)).font(.on(12.5, .bold)).foregroundStyle(on ? .white : T.text).fixedSize()
                    .padding(.horizontal, 10).frame(height: 28)
                    .background(Capsule().fill(on ? T.accentFill : T.card)).shadow(color: .black.opacity(0.18), radius: 4, y: 2)
            } else {
                Text(Fmt.number(c.points.count)).font(.on(13, .bold)).foregroundStyle(.white).fixedSize()
                    .padding(.horizontal, 9).frame(minWidth: 34, minHeight: 34)
                    .background(Capsule().fill(T.accentFill)).padding(4).background(Capsule().fill(T.accentFill.opacity(0.2)))
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityLabel(c.points.count == 1 ? "\(c.points[0].title), \(Fmt.price(c.points[0].price))" : "Объявлений: \(c.points.count), \(c.points[0].place)")
    }

    private var cards: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 10) {
                ForEach(picked) { p in
                    NavigationLink(value: Route.listing(p.id)) {
                        HStack(spacing: 10) {
                            RemoteImage(url: API.shared.media(p.photo)).frame(width: 58, height: 58).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Fmt.price(p.price, unit: p.priceUnit)).font(.on(15, .heavy)).foregroundStyle(T.text)
                                Text(p.title).font(.on(13)).foregroundStyle(T.text2)
                                Text(p.place).font(.on(12)).foregroundStyle(T.muted)
                            }
                            .lineLimit(1).frame(width: 150, alignment: .leading)
                        }
                        .padding(8).background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.surface))
                    }
                    .buttonStyle(CardPress())
                }
            }
            .padding(.horizontal, 16)
        }
        .frame(height: 76)
    }
}

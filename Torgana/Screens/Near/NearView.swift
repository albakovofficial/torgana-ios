import SwiftUI

// Вкладка «Рядом» на главной (25.12): круг с соседними городами и ползунок 3–100 км, разделы строкой и объявления
// по удалённости — «Можно дойти», «По городу», «Соседние города». Как на сайте (near.js).
struct NearView: View {
    @ObservedObject var m: NearModel
    let onCity: () -> Void
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @State private var map = UserDefaults.standard.bool(forKey: "nearMap")   // снимки CI: «-nearMap YES»
    @State private var placeOpen = false

    private struct Key: Equatable { let ask: NearAsk; let city: String }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if app.city.isEmpty && m.here == nil {
                askPanel
                CityEntry().padding(.top, 12)
            } else {
                panel
                CityEntry().padding(.top, 12)
                chips.padding(.top, 14)
                content.id("near-list")
            }
        }
        .task(id: Key(ask: m.ask(city: app.city), city: app.city)) { await m.load(city: app.city) }
        .onChange(of: app.city) { _, _ in m.cityChanged() }
        .sheet(isPresented: $placeOpen) { NearPlaceSheet(m: m, city: app.city, onCity: onCity) }
    }

    // MARK: Круг и ползунок

    private var cityName: String { m.here == nil ? app.city : (m.data?.place.city ?? "") }

    private var panel: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(cityName.isEmpty ? "\(m.km) км вокруг" : "\(cityName) и \(m.km) км вокруг")
                        .font(.on(18.5, .heavy)).foregroundStyle(T.text).lineLimit(2).minimumScaleFactor(0.8)
                    Text(summary).font(.on(13)).foregroundStyle(T.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if app.maps {
                    Button { Haptic.select(); withAnimation(.smooth(duration: 0.25)) { map.toggle() } } label: {
                        Image(systemName: "map").font(.system(size: 17, weight: .semibold)).foregroundStyle(map ? .white : T.accent)
                            .frame(width: 42, height: 42).background(Circle().fill(map ? T.accentFill : T.accentSoft))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(map ? "Показать круг" : "Показать на карте")
                }
            }
            .padding(.horizontal, 18)
            Group {
                if map && app.maps { NearMap(ask: m.ask(city: app.city), origin: m.here ?? m.data?.place.at, me: m.here != nil, km: m.km).padding(.top, 12).padding(.bottom, 4) }
                else if let r = m.data?.radar { NearCircle(r: r) { town in openCity(town) } }
                else { Color.clear.aspectRatio(350.0 / 244.0, contentMode: .fit) }
            }
            slider.padding(.horizontal, 22)
            Button { placeOpen = true } label: {
                HStack(spacing: 7) {
                    Image(systemName: "mappin.and.ellipse").font(.system(size: 14, weight: .semibold)).foregroundStyle(T.accent)
                    Text(from).font(.on(14)).foregroundStyle(T.text2).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 8)
                    Text("Уточнить").font(.on(14, .bold)).foregroundStyle(T.accent)
                }
                .padding(.top, 13).padding(.bottom, 1)
                .overlay(alignment: .top) { SoftDivider() }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 22).padding(.top, 12)
        }
        .padding(.vertical, 16)
        .panel(padding: 0)
    }

    private var summary: String {
        guard let d = m.data else { return m.loading ? "Считаем…" : " " }
        if d.total == 0 { return "Пока ничего нет" }
        let n = "\(Fmt.number(d.total)) \(Fmt.plural(d.total, "объявление", "объявления", "объявлений"))"
        return d.cities > 1 ? "\(n) в \(d.cities) \(Fmt.plural(d.cities, "городе", "городах", "городах"))" : n
    }

    private var from: String {
        guard let p = m.data?.place else { return "От центра города" }
        switch p.by {
        case "geo": return "От вашего места"
        case "metro": return "От метро «\(p.metro)»"
        default: return p.known ? "От центра города" : "Город не нашёлся на карте"
        }
    }

    private var slider: some View {
        let stops = NearModel.stops
        let i = Double(stops.firstIndex(of: m.km) ?? 3)
        return VStack(spacing: 2) {
            Slider(value: Binding(get: { i }, set: { v in
                let k = stops[min(stops.count - 1, max(0, Int(v.rounded())))]
                if k != m.km { Haptic.select(); m.km = k }
            }), in: 0...Double(stops.count - 1), step: 1)
            .tint(T.accentFill)
            .accessibilityLabel("Как далеко искать").accessibilityValue("\(m.km) километров")
            HStack(spacing: 0) {
                ForEach(stops, id: \.self) { k in
                    Button { if k != m.km { Haptic.select(); m.km = k } } label: {
                        Text("\(k) км").font(.on(12.5, k == m.km ? .heavy : .semibold)).foregroundStyle(k == m.km ? T.accent : T.muted)
                            .fixedSize().frame(minWidth: 40, minHeight: 28).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if k != stops.last { Spacer(minLength: 0) }
                }
            }
            .padding(.horizontal, -10)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityHidden(true)
        }
    }

    // MARK: Разделы и объявления

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("", "Все разделы", nil)
                ForEach(app.config?.categories ?? []) { c in chip(c.id, c.name, SectionPic.category(c.id)) }
            }
            .padding(.horizontal, 20)
        }
        .scrollClipDisabled()
        .padding(.horizontal, -20)
    }

    private func chip(_ id: String, _ name: String, _ pic: UIImage?) -> some View {
        let on = m.category == id
        return Button { Haptic.select(); m.category = id } label: {
            HStack(spacing: 6) {
                if let pic { Image(uiImage: pic).resizable().scaledToFit().frame(width: 30, height: 30).accessibilityHidden(true) }
                Text(name).font(.on(13.5, .semibold)).lineLimit(1)
            }
            .foregroundStyle(on ? .white : T.text)
            .padding(.leading, pic == nil ? 15 : 9).padding(.trailing, 15).frame(height: 42)
            .background { if on { Capsule().fill(T.accentFill) } else { Capsule().fill(T.raisedSm) } }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder private var content: some View {
        if m.data == nil {
            if let e = m.error { LoadFailed(error: e) { await m.load(city: app.city) }.padding(.top, 22) } else { SkeletonGrid().padding(.top, 24) }
        } else if m.groups.isEmpty {
            EmptyState(icon: "mappin.and.ellipse", title: "Рядом пока ничего нет",
                       text: m.km < 100 ? "Попробуйте искать дальше или выберите другой раздел." : "Разместите своё — это бесплатно и займёт пару минут.",
                       button: m.km < 100 ? "Искать до 100 км" : "Разместить объявление") {
                if m.km < 100 { m.km = 100 } else { nav.open(path: "/new") }
            }
            .padding(.top, 22)
        } else {
            VStack(alignment: .leading, spacing: 0) { ForEach(m.groups) { g in section(g) } }
                .opacity(m.loading ? 0.5 : 1)
                .animation(.easeOut(duration: 0.2), value: m.loading)
        }
    }

    private func section(_ g: NearResponse.Group) -> some View {
        let t = title(g.id), left = g.items.count < g.total, first = g.items.count <= 4
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.0).font(.on(21, .heavy)).foregroundStyle(T.text)
                    Text(t.1).font(.on(13)).foregroundStyle(T.muted)
                }
                Spacer()
                if left && first {
                    Button("Все \(Fmt.number(g.total)) ›") { expand(g.id) }.font(.on(14, .bold)).foregroundStyle(T.accent).disabled(!m.expanding.isEmpty)
                }
            }
            ListingGrid(items: g.items)
            if left && !first {
                Button(m.expanding == g.id ? "Загружаем…" : "Показать ещё") { expand(g.id) }
                    .buttonStyle(TButton(kind: .soft)).disabled(!m.expanding.isEmpty).padding(.top, 8)
            }
        }
        .padding(.top, 24)
    }

    private func title(_ id: String) -> (String, String) {
        switch id {
        case "walk":
            let metro = m.data?.place.by == "metro" ? m.data?.place.metro : nil
            return ("Можно дойти", metro.map { "До 2 км от метро «\($0)»" } ?? "До 2 км от вас")
        case "city": return ("По городу", m.data?.place.city ?? app.city)
        default: return ("Соседние города", "До \(m.data?.km ?? m.km) км, сначала ближние")
        }
    }

    private func expand(_ id: String) {
        Task { do { try await m.expand(id, city: app.city) } catch { app.fail(error) } }
    }

    private func openCity(_ name: String) {
        var q = SearchQuery()
        q.city = name
        q.sort = "new"
        q.category = m.category
        nav.push(.search(q))
    }

    // MARK: Город не выбран

    private var askPanel: some View {
        VStack(spacing: 8) {
            Image(systemName: "mappin.and.ellipse").font(.system(size: 28, weight: .semibold)).foregroundStyle(T.accent)
            Text("Что продают рядом?").font(.on(22, .heavy)).foregroundStyle(T.text)
            Text("Покажем объявления вашего города и соседних — от ближних к дальним.")
                .font(.on(15)).foregroundStyle(T.muted).multilineTextAlignment(.center)
            LocateButton(m: m).padding(.top, 10)
            Button("Выбрать город", action: onCity).buttonStyle(TButton(kind: .soft))
        }
        .padding(.vertical, 26).padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
        .panel(padding: 0)
    }
}

/// Вход в «Город» — объёмную карту.
private struct CityEntry: View {
    var body: some View {
        NavigationLink(value: Route.city) {
            HStack(spacing: 14) {
                Image(systemName: "building.2.fill").font(.system(size: 18, weight: .semibold)).foregroundStyle(Color(uiColor: CityInk.lime))
                    .frame(width: 46, height: 46).background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Color(hex: CityPaint.night.ground)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Город в 3D").font(.on(16.5, .bold)).foregroundStyle(T.text)
                    Text("Настоящие дома, вы и товары вокруг").font(.on(13)).foregroundStyle(T.muted).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(T.faint)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .panel(padding: 12)
    }
}

/// «Определить, где я» — запрос места только по этому нажатию.
struct LocateButton: View {
    @ObservedObject var m: NearModel
    var done: () -> Void = {}
    @EnvironmentObject private var app: AppState

    var body: some View {
        Button {
            Task { do { try await m.locate(); done() } catch { app.fail(error) } }
        } label: {
            Label(m.locating ? "Определяем…" : "Определить, где я", systemImage: "location.fill")
        }
        .buttonStyle(TButton(kind: .accent))
        .disabled(m.locating)
    }
}

/// Кольца и соседние города. Координаты посчитал сервер, здесь только рисуем в масштабе ширины.
struct NearCircle: View {
    let r: NearRadar
    let onTown: (String) -> Void

    var body: some View {
        GeometryReader { geo in
            let k = geo.size.width / r.w
            let mid = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            ZStack {
                ForEach(r.rings.reversed(), id: \.self) { q in
                    Ellipse().fill(T.accentFill.opacity(0.085)).overlay(Ellipse().strokeBorder(T.card, lineWidth: 2))
                        .frame(width: r.rx * 2 * q * k, height: r.ry * 2 * q * k).position(mid)
                }
                ForEach(r.towns) { t in
                    Circle().fill(T.accentFill).overlay(Circle().strokeBorder(T.card, lineWidth: 2)).frame(width: 12, height: 12)
                        .position(x: t.dx * k, y: t.dy * k)
                    Button { onTown(t.name) } label: {
                        HStack(spacing: 5) {
                            Text(t.name).font(.on(12.5, .semibold)).foregroundStyle(T.text)
                            Spacer(minLength: 0)
                            Text("\(t.n)").font(.on(12.5, .bold)).foregroundStyle(T.accent)
                        }
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.horizontal, 11).frame(width: t.w * k, height: 26)
                        .background(Capsule().fill(T.card)).overlay(Capsule().strokeBorder(T.line, lineWidth: 1))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .position(x: t.x * k, y: t.y * k)
                    .accessibilityLabel("\(t.name), \(t.km) километров, объявлений: \(t.n)")
                }
                Circle().fill(T.accentFill).frame(width: 34, height: 34)
                    .overlay(Image(systemName: "mappin").font(.system(size: 16, weight: .bold)).foregroundStyle(.white))
                    .position(mid).accessibilityHidden(true)
            }
        }
        .aspectRatio(r.w / r.h, contentMode: .fit)
        .dynamicTypeSize(...DynamicTypeSize.large)
        .animation(.smooth(duration: 0.3), value: r)
    }
}

/// «Откуда считать?»: место, станция метро (где оно есть) или другой город.
struct NearPlaceSheet: View {
    @ObservedObject var m: NearModel
    let city: String
    let onCity: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var stations: [String] = []
    @State private var metroOpen = false

    private struct Stations: Decodable { struct Item: Decodable { let name: String }; let stations: [Item] }

    var body: some View {
        VStack(spacing: 0) {
            SoftSheetHeader(title: "Откуда считать?", left: ("Закрыть", { dismiss() }))
            VStack(spacing: 10) {
                Text("Точный адрес не нужен: расстояние в объявлениях примерное.")
                    .font(.on(14.5)).foregroundStyle(T.muted).frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 4)
                LocateButton(m: m) { dismiss() }
                if !stations.isEmpty {
                    Button(m.metro.isEmpty ? "Станция метро" : "Метро «\(m.metro)»") { metroOpen = true }.buttonStyle(TButton(kind: .soft))
                }
                Button(city.isEmpty ? "Выбрать город" : "Другой город") {
                    dismiss()
                    Task { try? await Task.sleep(for: .milliseconds(450)); onCity() }   // шторка закрылась — открываем следующую
                }
                .buttonStyle(TButton(kind: .soft))
            }
            .padding(.horizontal, 20)
            Spacer(minLength: 0)
        }
        .background(T.bg.ignoresSafeArea())
        .presentationBackground(T.bg)
        .presentationDetents([.height(stations.isEmpty ? 290 : 352)])
        .presentationDragIndicator(.visible)
        .task {
            guard !city.isEmpty, let r: Stations = try? await API.shared.get("/api/metro", query: ["city": city]) else { return }
            stations = r.stations.map(\.name)
        }
        .sheet(isPresented: $metroOpen) {
            OptionPicker(title: "Станция метро", options: stations, value: Binding(get: { m.metro }, set: { m.setMetro($0); dismiss() }), any: "От центра города")
        }
    }
}

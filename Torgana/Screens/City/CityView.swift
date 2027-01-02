import SwiftUI

/// «Город» — объёмная карта: настоящие дома, вы и товары вокруг. Открывается из «Рядом». Светлая и тёмная — вместе с телефоном.
struct CityView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var phase
    @State private var dark: Bool?

    var body: some View {
        let now = dark ?? (scheme == .dark)
        CityBoard(paint: now ? .night : .day).id(now)
            .toolbar(.hidden, for: .navigationBar)
            .hidesTabBar()
            // Сворачивая приложение, iPhone на миг меняет тему для снимка экрана — карту из-за этого заново не строим.
            .onAppear { if dark == nil { dark = scheme == .dark } }
            .onChange(of: scheme) { _, s in if phase == .active { dark = s == .dark } }
            .onChange(of: phase) { _, p in if p == .active { dark = scheme == .dark } }
    }
}

private struct CityBoard: View {
    @StateObject private var m: CityModel
    @State private var playing = true
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @Environment(\.openURL) private var openURL
    private let ground: Color

    init(paint: CityPaint) {
        _m = StateObject(wrappedValue: CityModel(paint))
        ground = Color(hex: paint.ground)
    }

    var body: some View {
        ZStack {
            ground.ignoresSafeArea()
            CityCanvas(city: m.city, playing: playing, lively: m.hasWay, onTouch: { m.touched() }, onPick: pick)
                .ignoresSafeArea()
                .opacity(m.veil ? 0 : 1)
            if m.veil && m.phase != .ask && !failed { ProgressView().tint(T.text).controlSize(.large) }
            VStack(spacing: 8) {
                HStack { BackButton(); Spacer() }
                Spacer(minLength: 0)
                if m.phase == .ready && !m.veil { HStack { Spacer(); tools } }
                Spacer(minLength: 0)
                credit
                bottom
            }
            .padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 6)
        }
        .task { await m.start(city: app.city) }
        .onAppear { playing = true; m.listen() }
        .onDisappear { playing = false; m.stop() }
    }

    private var failed: Bool { if case .failed = m.phase { true } else { false } }

    private func pick(_ t: CityPlace?) {
        guard m.phase == .ready else { return }
        Haptic.select()
        guard let t else { Task { await m.close() }; return }
        // Повторное нажатие на место, где несколько объявлений, — следующее из них.
        let i = t.items.firstIndex { $0.id == m.picked?.id }.map { ($0 + 1) % t.items.count } ?? 0
        Task { await m.select(t.items[i]) }
    }

    // MARK: Управление

    /// Ближе, дальше и «где я» — справа, под большой палец.
    private var tools: some View {
        VStack(spacing: 12) {
            VStack(spacing: 0) {
                tool("plus", "Приблизить", T.text) { m.zoom(1.9) }
                Rectangle().fill(T.line).frame(width: 24, height: 1)
                tool("minus", "Отдалить", T.text) { m.zoom(1 / 1.9) }
            }
            .background(Capsule().fill(T.card))
            tool(m.following && m.me != nil ? "location.fill" : "location", m.me == nil ? "Показать, где я" : "Вернуться ко мне", T.text) { if m.me == nil { locate() } else { m.home() } }
                .background(Circle().fill(T.card))
        }
    }

    private func tool(_ icon: String, _ name: String, _ ink: Color, _ go: @escaping () -> Void) -> some View {
        Button { Haptic.tap(); go() } label: { Image(systemName: icon).font(.system(size: 17, weight: .semibold)).foregroundStyle(ink).frame(width: 46, height: 46).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .accessibilityLabel(name)
    }

    private var credit: some View {
        HStack {
            if m.broken {
                Button { m.retry() } label: {
                    Text("Часть домов не загрузилась. Повторить").font(.on(13, .semibold)).foregroundStyle(T.text)
                        .padding(.horizontal, 14).frame(height: 36).background(Capsule().fill(T.card))
                }
                .buttonStyle(.plain)
            }
            Spacer()
            // Условие открытой карты: указать, чьи данные.
            Button("© OpenStreetMap") { if let u = URL(string: "https://www.openstreetmap.org/copyright") { openURL(u) } }
                .font(.on(11)).foregroundStyle(T.muted).buttonStyle(.plain)
                .padding(.horizontal, 8).padding(.vertical, 4).background(Capsule().fill(T.bg.opacity(0.75)))
        }
        .padding(.horizontal, 6)
    }

    // MARK: Низ

    @ViewBuilder private var bottom: some View {
        switch m.phase {
        case .loading: EmptyView()
        case .ask:
            sheet("Где вы?", "Покажем дома, вашу точку и товары вокруг.") {
                locateButton
                Button("Выбрать город в «Рядом»") { nav.paths[nav.tab]?.removeLast() }.buttonStyle(TButton(kind: .soft))
            }
        case .failed(let text):
            sheet("Город не открылся", text) { Button("Попробовать ещё раз") { Task { await m.start(city: app.city) } }.buttonStyle(CityButton()) }
        case .ready:
            if let i = m.picked { card(i) } else { browse }
        }
    }

    /// Одна строка: сколько объявлений, где ближайшее и кнопка — карта остаётся видна.
    private var browse: some View {
        let n = m.items.count
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(n == 0 ? "Рядом пока ничего нет" : "\(Fmt.number(n)) \(Fmt.plural(n, "объявление", "объявления", "объявлений"))").font(.on(17, .bold)).foregroundStyle(T.text).lineLimit(1).minimumScaleFactor(0.7)
                if m.rough {
                    Button { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } } label: {
                        Text("Место примерное. Уточнить").font(.on(13)).underline().foregroundStyle(T.muted).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Откроет настройки iPhone: «Геопозиция» → «Точная геопозиция»")
                } else if let far = m.nearest.flatMap({ m.far($0) }) { Text("Ближайшее: \(far)").font(.on(13)).foregroundStyle(T.muted).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let i = m.nearest { Button("Ближайшее") { Haptic.select(); Task { await m.select(i) } }.buttonStyle(CityButton(height: 44)).fixedSize() }
        }
        .padding(.leading, 18).padding(.trailing, 10).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: T.rCard, style: .continuous).fill(T.bg))
    }

    private func sheet(_ title: String, _ text: String?, @ViewBuilder buttons: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.on(20, .heavy)).foregroundStyle(T.text)
                if let text { Text(text).font(.on(14)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 2)
            buttons()
        }
        .padding(16).background(RoundedRectangle(cornerRadius: T.rCard, style: .continuous).fill(T.bg))
    }

    private func card(_ i: CityItem) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(i.card.title).font(.on(17, .bold)).foregroundStyle(T.text).lineLimit(2)
                    Text(under(i)).font(.on(13)).foregroundStyle(T.muted).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if m.items.count > 1 {
                    arrow("chevron.left", "Предыдущее") { m.step(-1) }
                    arrow("chevron.right", "Следующее") { m.step(1) }
                }
                arrow("xmark", "Закрыть") { Task { await m.close() } }
            }
            HStack(spacing: 14) {
                RemoteImage(url: API.shared.media(i.card.photo)).frame(width: 72, height: 72).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                Text(i.price).font(.on(24, .heavy)).foregroundStyle(T.text).lineLimit(1).minimumScaleFactor(0.6)
            }
            Button("Открыть объявление") { nav.push(.listing(i.id)) }.buttonStyle(CityButton())
        }
        .padding(16).background(RoundedRectangle(cornerRadius: T.rCard, style: .continuous).fill(T.bg))
    }

    /// «≈ 900 м · м. Горки»: место — то же примерное, что в объявлении.
    private func under(_ i: CityItem) -> String {
        ([i.card.demo == true ? "Пример" : nil, m.far(i), i.place.isEmpty ? nil : i.place] as [String?]).compactMap { $0 }.joined(separator: " · ")
    }

    private func arrow(_ icon: String, _ name: String, _ go: @escaping () -> Void) -> some View {
        Button { Haptic.select(); go() } label: {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(T.text2).frame(width: 42, height: 40).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
    }

    private var locateButton: some View {
        Button(action: locate) { Label("Показать, где я", systemImage: "location.fill") }.buttonStyle(CityButton())
    }

    private func locate() {
        Task { do { try await m.locate(city: app.city) } catch { app.fail(error) } }
    }
}

/// Главная кнопка «Города» — цветом товаров на карте.
private struct CityButton: ButtonStyle {
    var height: CGFloat = 52
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.on(16, .bold)).lineLimit(1).minimumScaleFactor(0.6)
            .foregroundStyle(Color(uiColor: CityInk.onLime))
            .padding(.horizontal, 18).frame(maxWidth: .infinity).frame(height: height)
            .background(Capsule().fill(Color(uiColor: CityInk.lime)).opacity(configuration.isPressed ? 0.85 : 1))
            .contentShape(Capsule())
    }
}

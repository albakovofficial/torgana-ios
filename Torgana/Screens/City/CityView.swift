import SwiftUI

/// «Город» — объёмная карта: настоящие дома, вы и товары вокруг. Открывается из «Рядом». Всегда тёмный.
struct CityView: View {
    /// Проба: сравнить нашу карту и Яндекс на одном и том же месте.
    @State private var maker: CityMaker = {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "cityYandex") { return .yandex }   // снимки CI
        #endif
        return .ours
    }()

    var body: some View {
        CityBoard(maker: $maker).id(maker)
            .environment(\.colorScheme, .dark)
            .statusBarHidden()
            .toolbar(.hidden, for: .navigationBar)
            .hidesTabBar()
            #if DEBUG
            .task {   // проверка CI: «-cityFlip YES» — карты переключаются туда и обратно, как это делает человек
                guard UserDefaults.standard.bool(forKey: "cityFlip") else { return }
                for _ in 0..<4 { try? await Task.sleep(for: .seconds(4)); maker = maker == .ours ? .yandex : .ours }
            }
            #endif
    }
}

private struct CityBoard: View {
    @Binding var maker: CityMaker
    @StateObject private var m: CityModel
    @State private var playing = true
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @Environment(\.openURL) private var openURL

    init(maker: Binding<CityMaker>) {
        _maker = maker
        let chosen = maker.wrappedValue
        _m = StateObject(wrappedValue: CityModel(chosen.stage))
    }

    /// Карта Яндекса без ключа не открывается.
    private var locked: Bool { maker == .yandex && !YandexStage.ready }

    var body: some View {
        ZStack {
            Color(uiColor: CityInk.sky).ignoresSafeArea()
            Group {
                if let c = m.city as? CityScene { CityCanvas(city: c, playing: playing, lively: m.hasWay, onTouch: { m.touched() }, onPick: pick) }
                if let y = m.city as? YandexStage { YandexCanvas(city: y, playing: playing, onTouch: { m.touched() }, onPick: pick) }
            }
            .ignoresSafeArea()
            .opacity(m.veil ? 0 : 1)
            if m.veil && m.phase != .ask && !failed && !locked { ProgressView().tint(.white).controlSize(.large) }
            VStack(spacing: 10) {
                top
                Spacer(minLength: 0)
                if m.phase == .ready && !m.veil { HStack { Spacer(); scale } }
                Spacer(minLength: 0)
                credit
                bottom
            }
            .padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 6)
        }
        .task { if !locked { await m.start(city: app.city) } }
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

    // MARK: Верх

    private var top: some View {
        HStack {
            BackButton()
            Spacer()
            Picker("Чья карта", selection: $maker) { ForEach(CityMaker.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented).frame(width: 168)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.card))   // на светлых улицах подписи должны читаться
            Spacer()
            if m.phase != .ready { Color.clear.frame(width: 44, height: 44) } else {
                Button { Haptic.tap(); if m.me == nil { locate() } else { m.home() } } label: {
                    Image(systemName: m.me == nil ? "location" : "location.fill").font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(m.following && m.me != nil ? Color(uiColor: CityInk.lime) : T.text)
                        .frame(width: 44, height: 44).background(Circle().fill(T.card))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(m.me == nil ? "Показать, где я" : "Вернуться ко мне")
            }
        }
    }

    /// Ближе и дальше — для одной руки.
    private var scale: some View {
        VStack(spacing: 0) {
            sizer("plus", "Приблизить", 1.9)
            Rectangle().fill(T.line).frame(width: 24, height: 1)
            sizer("minus", "Отдалить", 1 / 1.9)
        }
        .background(Capsule().fill(T.card))
    }

    private func sizer(_ icon: String, _ name: String, _ k: Float) -> some View {
        Button { Haptic.tap(); m.zoom(k) } label: { Image(systemName: icon).font(.system(size: 17, weight: .semibold)).foregroundStyle(T.text).frame(width: 44, height: 48).contentShape(Rectangle()) }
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
            } else if m.building && !m.veil {
                Text("Строим дома…").font(.on(13)).foregroundStyle(T.muted)
            }
            Spacer()
            // Условие открытой карты: указать, чьи данные. У Яндекса на карте свой логотип.
            if maker == .ours { Button("© OpenStreetMap") { if let u = URL(string: "https://www.openstreetmap.org/copyright") { openURL(u) } }
                .font(.on(11)).foregroundStyle(T.muted).buttonStyle(.plain)
                .padding(.horizontal, 8).padding(.vertical, 4).background(Capsule().fill(T.bg.opacity(0.75))) }
        }
        .padding(.horizontal, 6)
    }

    // MARK: Низ

    @ViewBuilder private var bottom: some View {
        if locked { sheet("Карта Яндекса ещё не подключена", "Ключ Яндекса добавляется при сборке приложения.") { EmptyView() } } else { open }
    }

    @ViewBuilder private var open: some View {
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

    private var browse: some View {
        let n = m.items.count
        let title = n == 0 ? "Рядом пока ничего нет" : "\(Fmt.number(n)) \(Fmt.plural(n, "объявление", "объявления", "объявлений"))"
        return sheet(title, note) {
            if let i = m.nearest { Button("Показать ближайшее") { Haptic.select(); Task { await m.select(i) } }.buttonStyle(CityButton()) }
            if m.me == nil { Button("Показать, где я", action: locate).buttonStyle(TButton(kind: .soft)) }
        }
    }

    private var note: String? {
        if m.rough { return "Место определено примерно. Точнее — «Настройки» iPhone → «Торгана» → «Геопозиция» → «Точная геопозиция»." }
        return m.nearest.flatMap { m.far($0) }.map { "Ближайшее: \($0)" }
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
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.on(16, .bold)).lineLimit(1).minimumScaleFactor(0.6)
            .foregroundStyle(Color(uiColor: CityInk.onLime))
            .padding(.horizontal, 14).frame(maxWidth: .infinity).frame(height: 52)
            .background(Capsule().fill(Color(uiColor: CityInk.lime)).opacity(configuration.isPressed ? 0.85 : 1))
            .contentShape(Capsule())
    }
}

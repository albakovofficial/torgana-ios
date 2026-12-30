import SwiftUI

// MARK: - Шаг 4 «Цена и описание» (21.12): крупная цена и шкала похожих, условия переключателями,
// описание с подсказками, о чём написать, и счётчиком «достаточно», город.
struct EditorPriceStep: View {
    @ObservedObject var m: EditorModel
    @Binding var cityPicker: Bool
    @EnvironmentObject private var app: AppState
    @State private var hint: PriceHint?   // 1.108.0: шкала похожих под ценой
    @FocusState private var textFocus: Bool
    @State private var placeOpen = ["place", "street"].contains(UserDefaults.standard.string(forKey: "sheet"))   // снимки CI: «/new#place», «/new#street» — без карты

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Group {
                EditorFieldHead(label: m.loose ? "Цена" : "Цена · 0 ₽ — отдаю даром", required: m.rules != nil && !m.loose, done: !m.price.filter(\.isNumber).isEmpty)
                HStack(spacing: 8) {
                    TextField("0", text: $m.price.grouped).keyboardType(.numberPad).font(.on(30, .heavy))
                    Text("₽").font(.on(30, .heavy)).foregroundStyle(T.faint)
                }
                .padding(.horizontal, 20).frame(height: 68)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.sunken))
                .id("price")
                let units = app.config?.priceUnits ?? []
                if units.count > 1 { Seg(items: units.map { ($0, $0.isEmpty ? "за всё" : "за \($0)") }, value: $m.priceUnit) }
                if let hint, hint.hint != nil, !m.variants.on {
                    EditorPriceHintView(h: hint, price: Int(m.price.filter(\.isNumber))) { m.price = String($0) }
                }
            }
            VStack(spacing: 0) {
                toggle("Торг уместен", "tag", $m.bargain)
                toggle("Возможен обмен", "arrow.left.arrow.right", $m.exchange)
                toggle("Доставка по России", "truck.box", $m.delivery, last: true)
            }
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.raised))
            .padding(.top, 4)
            description.padding(.top, 8)
            EditorDocCard(m: m)
            city.padding(.top, 8)
            if !m.city.isEmpty { placeRow.padding(.top, 8) }
        }
        .sheet(isPresented: $placeOpen) { EditorPlaceSheet(city: m.city, place: $m.place) }
        .task(id: "\(m.category)|\(m.autoName)|\(m.priceUnit)") { await loadHint() }
        // Нужен ли документ — здесь, а не в карточке: пока её нет, её задача не запускается.
        .task(id: m.docKey) { try? await Task.sleep(for: .milliseconds(500)); if !Task.isCancelled { await m.loadDoc() } }
    }

    private var description: some View {
        let need = m.rules?.minDesc ?? 0
        let ok = m.descLength >= max(need, 1)
        return VStack(alignment: .leading, spacing: 8) {
            EditorFieldHead(label: "Описание", required: need > 0, done: ok)
            VStack(alignment: .leading, spacing: 8) {
                TextField("Состояние, комплектация, почему продаёте", text: $m.text, axis: .vertical)
                    .lineLimit(4...14).font(.on(15.5)).focused($textFocus)
                HStack {
                    if ok { Label("Достаточно", systemImage: "checkmark").font(.on(12, .bold)).foregroundStyle(T.good).labelStyle(TightLabel()) }
                    else if need > 0 { Text("Ещё \(need - m.descLength) \(Fmt.plural(need - m.descLength, "символ", "символа", "символов"))").font(.on(12, .bold)).foregroundStyle(T.muted) }
                    Spacer()
                    Text("\(m.descLength)").font(.on(12, .semibold)).foregroundStyle(T.faint).monospacedDigit()
                }
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.sunken))
            .id("text")
            FlowLayout(spacing: 7) {
                ForEach(prompts, id: \.self) { p in
                    Button { add(p) } label: {
                        Text("+ \(p)").font(.on(13, .bold)).foregroundStyle(T.accent)
                            .padding(.horizontal, 11).frame(height: 30)
                            .background(Capsule().fill(T.accentSoft))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    /// О чём написать: товарам — комплектация и причина, услугам и работе — опыт и график.
    private var prompts: [String] {
        switch m.category {
        case "services": ["Опыт", "Что входит", "Район и выезд", "Когда удобно"]
        case "jobs": ["Обязанности", "График", "Условия", "Опыт"]
        case "realty": ["Ремонт", "Мебель и техника", "Рядом", "Когда въехать"]
        default: ["Комплектация", "Причина продажи", "Дефекты", "Где встретиться"]
        }
    }

    /// Подсказка в описание — с новой строки «Комплектация: », курсор в поле.
    private func add(_ p: String) {
        Haptic.select()
        let t = m.text.trimmingCharacters(in: .whitespacesAndNewlines)
        m.text = (t.isEmpty ? "" : t + "\n") + p + ": "
        textFocus = true
    }

    private var city: some View {
        VStack(alignment: .leading, spacing: 8) {
            EditorFieldHead(label: "Город", required: true, done: !m.city.isEmpty)
            pickRow("mappin", m.city, "Выбрать город") { cityPicker = true }.id("city")
        }
    }

    /// Место на карте — улица или район: по нему объявление стоит на карте и в «Рядом».
    private var placeRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                EditorFieldHead(label: app.maps ? "Место на карте" : "Улица или район", required: false, done: !m.place.isEmpty)
                if !m.place.isEmpty { Button("Убрать") { Haptic.select(); m.place = EditorPlace() }.font(.on(13, .bold)).foregroundStyle(T.accent).buttonStyle(QuietStyle()) }
            }
            pickRow("map", m.place.isEmpty ? "" : m.place.title, app.maps ? "Улица или район" : "Например: Невский проспект") { placeOpen = true }
        }
    }

    private func pickRow(_ icon: String, _ value: String, _ hint: String, _ open: @escaping () -> Void) -> some View {
        Button(action: open) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(T.accent)
                Text(value.isEmpty ? hint : value).font(.on(16, .semibold)).foregroundStyle(value.isEmpty ? T.faint : T.text).lineLimit(1)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(T.muted)
            }
            .padding(.horizontal, 16).frame(height: 52)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.raisedSm))
        }
        .buttonStyle(.plain)
    }

    private func toggle(_ t: String, _ icon: String, _ on: Binding<Bool>, last: Bool = false) -> some View {
        Toggle(isOn: on) {
            Label { Text(t) } icon: { Image(systemName: icon).accessibilityHidden(true) }.font(.on(15, .semibold)).foregroundStyle(T.text)
        }
        .tint(T.accentFill)
        .padding(.horizontal, 16).frame(height: 52)
        .overlay(alignment: .bottom) { if !last { T.line.frame(height: 1).padding(.leading, 16) } }
    }

    /// Цена похожих — по разделу и названию из характеристик, с задержкой (как fetchHintSoon сайта).
    private func loadHint() async {
        guard !m.category.isEmpty, m.autoName.count >= 3 else { hint = nil; return }
        try? await Task.sleep(nanoseconds: 600_000_000)
        guard !Task.isCancelled else { return }
        let r = try? await API.shared.get("/api/price-hint", query: ["category": m.category, "title": m.autoName, "unit": m.priceUnit], as: PriceHint.self)
        if !Task.isCancelled { hint = r?.hint == nil ? nil : r }
    }
}

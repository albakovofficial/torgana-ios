import SwiftUI

// MARK: - Шаг 4 «Цена и описание» (21.12): крупная цена и шкала похожих, условия переключателями,
// описание с подсказками, о чём написать, и счётчиком «достаточно», город.
struct EditorPriceStep: View {
    @ObservedObject var m: EditorModel
    @Binding var cityPicker: Bool
    @EnvironmentObject private var app: AppState
    @State private var hint: PriceHint?   // 1.108.0: шкала похожих под ценой
    @FocusState private var textFocus: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Group {
                EditorFieldHead(label: m.loose ? "Цена" : "Цена · 0 ₽ — отдаю даром", required: m.rules != nil && !m.loose, done: !m.price.filter(\.isNumber).isEmpty)
                HStack(spacing: 8) {
                    TextField("0", text: $m.price).keyboardType(.numberPad).font(.on(30, .heavy))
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
            city.padding(.top, 8)
        }
        .task(id: "\(m.category)|\(m.autoName)|\(m.priceUnit)") { await loadHint() }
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
            Button { cityPicker = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "mappin").font(.system(size: 15, weight: .semibold)).foregroundStyle(T.accent)
                    Text(m.city.isEmpty ? "Выбрать город" : m.city).font(.on(16, .semibold)).foregroundStyle(m.city.isEmpty ? T.faint : T.text)
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(T.muted)
                }
                .padding(.horizontal, 16).frame(height: 52)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.raisedSm))
            }
            .buttonStyle(.plain)
            .id("city")
        }
    }

    private func toggle(_ t: String, _ icon: String, _ on: Binding<Bool>, last: Bool = false) -> some View {
        Toggle(isOn: on) {
            Label(t, systemImage: icon).font(.on(15, .semibold)).foregroundStyle(T.text)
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

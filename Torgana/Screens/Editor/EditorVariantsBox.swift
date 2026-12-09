import SwiftUI

// Шаг 2 подачи: «Несколько цветов или размеров» (сайт 1.70.0). Включили — у каждого цвета карточка: кружок цвета,
// свои фото из загруженных, значения оси плашками и строка на каждое: своя цена (пусто — общая) и «Есть / Нет».
// Данные и правила — EditorVariants.swift; здесь только вид.
struct EditorVariantsBox: View {
    @ObservedObject var m: EditorModel
    /// Свой размер обуви («38,5») — окно ввода для этого цвета.
    @State private var ownFor: UUID?
    @State private var ownText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switchRow
            if m.variantsOn {
                ForEach(m.variants.items) { item in
                    ItemCard(m: m, item: item, many: m.variants.items.count > 1) { ownFor = item.id; ownText = "" }
                }
                if m.variants.items.count < VariantDraft.maxColors {
                    Button { withAnimation(.snappy) { m.addColor() } } label: { Label("Ещё цвет", systemImage: "plus") }
                        .buttonStyle(TButton(kind: .soft, height: 46, full: false))
                }
            }
        }
        .animation(.snappy(duration: 0.22), value: m.variantsOn)
        .alert("Другой размер", isPresented: Binding(get: { ownFor != nil }, set: { if !$0 { ownFor = nil } })) {
            TextField("Например, 38,5", text: $ownText).keyboardType(.decimalPad)
            Button("Добавить") { addOwn() }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text(m.axisRangeHint)
        }
    }

    private var what: String {
        switch m.variantAxis?.key ?? "" { case "memory": "объёмов памяти"; case "kidsAge": "возрастов"; default: "размеров" }
    }

    private var switchRow: some View {
        Toggle(isOn: Binding(get: { m.variantsOn }, set: { m.setVariants($0) })) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Несколько цветов или \(what)").font(.on(15.5, .bold)).foregroundStyle(T.text)
                Text("Одно объявление вместо нескольких: покупатель сам выберет цвет и \((m.variantAxis?.label ?? "размер").lowercased())")
                    .font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(T.accentFill)
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.card))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(m.variantsOn ? T.accent : T.line, lineWidth: m.variantsOn ? 1.5 : 1))
    }

    private func addOwn() {
        guard let id = ownFor else { return }
        if let v = m.typedAxisValue(ownText) { m.toggleSize(v, in: id) }
        else { AppState.shared.show(m.axisRangeHint) }
        ownFor = nil
    }
}

/// Карточка одного цвета. Правки — через модель по id цвета (без привязок к элементам массива: цвет могут убрать).
private struct ItemCard: View {
    @ObservedObject var m: EditorModel
    let item: VariantDraft.Item
    let many: Bool
    let addOwn: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            colors
            section("Фото этого цвета") { photos }
            if let a = m.variantAxis {
                section(a.label + " * · можно несколько") {
                    FlowLayout(spacing: 8) {
                        ForEach(m.axisChoices(item), id: \.self) { v in
                            Chip(title: m.axisCaption(v), on: item.sizes.contains { $0.v == v }) { Haptic.select(); m.toggleSize(v, in: item.id) }
                                .accessibilityAddTraits(item.sizes.contains { $0.v == v } ? .isSelected : [])
                        }
                        if a.type == "number" { Chip(title: "Другой", icon: "plus") { addOwn() } }
                    }
                    if !item.sizes.isEmpty { rows }
                    addMore(a)
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.card))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(T.line, lineWidth: 1))
    }

    private var header: some View {
        HStack(spacing: 10) {
            if item.color.isEmpty { Circle().fill(T.surface).frame(width: 24, height: 24) } else { Swatch(color: item.color, size: 24) }
            Text(item.color.isEmpty ? "Цвет" : item.color).font(.on(16, .bold)).foregroundStyle(T.text)
            if !many { Text("по желанию, если он один").font(.on(12.5)).foregroundStyle(T.muted) }
            Spacer(minLength: 0)
            if many {
                Button(role: .destructive) { withAnimation(.snappy) { m.removeColor(item.id) } } label: {
                    Image(systemName: "trash").font(.system(size: 15, weight: .medium)).foregroundStyle(T.muted).frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Убрать цвет \(item.color)")
            }
        }
    }

    // Кружки цветов; цвета других вариантов не показываем — два одинаковых сервер не примет.
    private var colors: some View {
        let taken = Set(m.variants.items.filter { $0.id != item.id }.map(\.color))
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(ProductColor.all.filter { !taken.contains($0) }, id: \.self) { c in
                    let on = item.color == c
                    Button { Haptic.select(); m.setColor(c, in: item.id) } label: {
                        Swatch(color: c, size: 30)
                            .overlay(Circle().strokeBorder(on ? T.accent : .clear, lineWidth: 2.5).padding(-4))
                            .padding(4)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(c)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .padding(.horizontal, -4)
    }

    // Фото из загруженных на шаге 1: отмеченное у другого цвета — бледнее (нажатие перенесёт его сюда).
    @ViewBuilder private var photos: some View {
        let ready = m.photos.filter { $0.file != nil }
        if ready.isEmpty {
            Label("Добавьте фото на шаге «Фото» — здесь отметите, какие из них этого цвета", systemImage: "camera")
                .font(.on(13)).foregroundStyle(T.muted)
                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.surface))
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(ready.enumerated()), id: \.element.id) { i, p in photoButton(p, i) }
                }
                .padding(3)
            }
            .padding(-3)
        }
    }

    private func photoButton(_ p: EditorModel.EditorPhoto, _ i: Int) -> some View {
        let file = p.file ?? ""
        let mine = item.photos.contains(file)
        let other = !mine && m.variants.items.contains { $0.photos.contains(file) }
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return Button { Haptic.select(); m.togglePhoto(file, in: item.id) } label: {
            Group { if let img = p.image { Image(uiImage: img).resizable().scaledToFill() } else { RemoteImage(url: p.url) } }
                .frame(width: 60, height: 60).clipShape(shape)
                .opacity(other ? 0.4 : 1)
                .overlay(shape.strokeBorder(mine ? T.accent : T.line, lineWidth: mine ? 2.5 : 1))
                .overlay(alignment: .topTrailing) {
                    if mine {
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(.white)
                            .frame(width: 20, height: 20).background(Circle().fill(T.accentFill)).padding(4)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Фото \(i + 1)" + (other ? ", отмечено у другого цвета" : ""))
        .accessibilityAddTraits(mine ? .isSelected : [])
    }

    // «+ Добавить размер» прямо в карточке цвета: красный — S, M, L, у каждого своя цена и наличие.
    @ViewBuilder private func addMore(_ a: FieldDef) -> some View {
        let left = m.axisChoices(item).filter { v in !item.sizes.contains { $0.v == v } }
        if !left.isEmpty || a.type == "number" {
            Menu {
                ForEach(left, id: \.self) { v in
                    Button(m.axisCaption(v)) { Haptic.select(); withAnimation(.snappy) { m.toggleSize(v, in: item.id) } }
                }
                if a.type == "number" { Button("Другой…", systemImage: "plus") { addOwn() } }
            } label: {
                Label(item.sizes.isEmpty ? "Добавить \(a.label.lowercased())" : "Ещё \(a.label.lowercased()) для этого цвета", systemImage: "plus.circle.fill")
                    .font(.on(14.5, .semibold)).foregroundStyle(T.accent)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(T.accent.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
            }
            .accessibilityHint("Каждый \(a.label.lowercased()) — со своей ценой и наличием")
        }
    }

    // Строка на каждое выбранное значение: подпись, своя цена, «Есть / Нет».
    private var rows: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(item.sizes) { s in
                HStack(spacing: 10) {
                    Text(m.axisCaption(s.v)).font(.on(15, .bold)).foregroundStyle(s.out ? T.muted : T.text).strikethrough(s.out)
                        .frame(minWidth: 30, alignment: .leading)
                    HStack(spacing: 4) {
                        TextField("Общая", text: Binding(get: { m.price(of: s.v, in: item.id) }, set: { m.setPrice($0, of: s.v, in: item.id) }))
                            .keyboardType(.numberPad).font(.on(15, .semibold))
                        Text("₽").font(.on(14)).foregroundStyle(T.muted)
                    }
                    .padding(.horizontal, 12).frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(T.card))
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Цена \(m.axisCaption(s.v))")
                    // Остаток на складе: по желанию; 0 — нет в наличии.
                    HStack(spacing: 4) {
                        TextField("—", text: Binding(get: { m.qty(of: s.v, in: item.id) }, set: { m.setQty($0, of: s.v, in: item.id) }))
                            .keyboardType(.numberPad).font(.on(15, .semibold))
                        Text("шт.").font(.on(14)).foregroundStyle(T.muted)
                    }
                    .padding(.horizontal, 10).frame(width: 76, height: 40)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(T.card))
                    .disabled(s.out).opacity(s.out ? 0.5 : 1)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Сколько на складе: \(m.axisCaption(s.v))")
                    Toggle(isOn: Binding(get: { !s.out }, set: { m.setOut(!$0, of: s.v, in: item.id) })) {
                        Text(s.out ? "Нет" : "Есть")
                    }
                    .labelsHidden()
                    .toggleStyle(.switch).tint(T.accentFill).fixedSize()
                    .accessibilityLabel("\(m.axisCaption(s.v)) в наличии")
                }
                .padding(.leading, 12).padding(.trailing, 8).padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.surface))
            }
            Text("Пустая цена — общая из поля «Цена». «шт.» — сколько на складе, по желанию: 0 — нет в наличии, когда останется мало, покупатели увидят «осталось 2 шт.». Выключено — размер зачёркнут.")
                .font(.on(12)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 4)
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.on(13, .semibold)).foregroundStyle(T.muted)
            content()
        }
    }
}

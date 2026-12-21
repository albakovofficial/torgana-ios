import SwiftUI

// MARK: - Шаг 3 «Характеристики» (21.12): сверху название, которое собирается само; обязательные поля — первыми и с пометкой,
// короткие списки — плашками в одно касание (вместо «Выберите ⌄»), остальное свёрнуто в «Ещё по желанию».
struct EditorSpecsStep: View {
    @ObservedObject var m: EditorModel
    @Binding var listField: FieldDef?
    @State private var more = false

    private var shown: [FieldDef] { m.fields.filter { !m.variantKeys.contains($0.key) } }
    private var main: [FieldDef] { shown.filter { $0.req == true || $0.title == true } }
    private var extra: [FieldDef] { shown.filter { !($0.req == true || $0.title == true) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !m.category.isEmpty { EditorTitleCard(m: m).id("title") }
            ForEach(main, id: \.key) { f in EditorField(m: m, f: f, listField: $listField) }
            if m.variantAxis != nil { EditorVariantsBox(m: m).id("variants") }
            if m.condNeed || !m.loose { condition.id("condition") }
            if !extra.isEmpty {
                if more || extra.contains(where: { !(m.attrs[$0.key] ?? "").isEmpty }) {
                    ForEach(extra, id: \.key) { f in EditorField(m: m, f: f, listField: $listField) }
                } else {
                    Button { Haptic.select(); withAnimation(.smooth(duration: 0.3)) { more = true } } label: {
                        HStack(spacing: 8) {
                            Text("Ещё по желанию").font(.on(15, .bold)).foregroundStyle(T.text)
                            Text(extra.prefix(3).map { $0.label.lowercased() }.joined(separator: ", ")).font(.on(13.5)).foregroundStyle(T.muted).lineLimit(1)
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold)).foregroundStyle(T.muted)
                        }
                        .padding(.horizontal, 16).frame(height: 52)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.sunken))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .onAppear { m.titleChanged() }
        .onChange(of: m.attrs) { m.titleChanged() }
        .onChange(of: m.sub) { m.titleChanged() }
    }

    private var condition: some View {
        VStack(alignment: .leading, spacing: 8) {
            EditorFieldHead(label: "Состояние", required: m.condNeed, done: !m.condition.isEmpty)
            HStack(spacing: 4) {
                ForEach([("new", "Новое"), ("used", "Б/у")], id: \.0) { v, t in
                    let on = m.condition == v
                    Button { Haptic.select(); m.condition = on && !m.condNeed ? "" : v } label: {
                        Text(t).font(.on(15, .bold)).foregroundStyle(on ? T.text : T.muted)
                            .frame(maxWidth: .infinity).frame(height: 42)
                            .background { if on { Capsule().fill(T.raisedSm) } }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(5)
            .background(Capsule().fill(T.sunken))
        }
    }
}

/// Подпись поля: название, «обязательно» (пока не заполнено) или зелёная галочка.
struct EditorFieldHead: View {
    let label: String
    var required = false
    var done = false

    var body: some View {
        HStack(spacing: 6) {
            Text(label).font(.on(14, .bold)).foregroundStyle(T.text)
            if required && !done {
                Text("обязательно").font(.on(11.5, .bold)).foregroundStyle(T.accent)
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Capsule().fill(T.accentSoft))
            }
            Spacer(minLength: 4)
            if done {
                Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(T.good)
                    .frame(width: 20, height: 20).background(Circle().fill(T.goodSoft))
            }
        }
        .padding(.horizontal, 4)
    }
}

/// Одна характеристика: список до 8 вариантов — плашками, длинный список — выбор с поиском, число и текст — полем.
struct EditorField: View {
    @ObservedObject var m: EditorModel
    let f: FieldDef
    @Binding var listField: FieldDef?

    var body: some View {
        let binding = m.attrBinding(f)
        let value = binding.wrappedValue
        VStack(alignment: .leading, spacing: 8) {
            EditorFieldHead(label: f.label, required: f.req == true, done: !value.isEmpty)
            if m.listOptions(f) != nil {
                Button { listField = f } label: {
                    HStack {
                        Text(value.isEmpty ? "Выбрать из списка" : value).font(.on(16, .semibold)).foregroundStyle(value.isEmpty ? T.faint : T.text)
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(T.muted)
                    }
                    .padding(.horizontal, 16).frame(height: 52)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.raisedSm))
                }
                .buttonStyle(.plain)
            } else if f.type == "select" {
                FlowLayout(spacing: 8) {
                    ForEach(f.options ?? [], id: \.self) { o in
                        Chip(title: o, on: value == o) { Haptic.select(); binding.wrappedValue = value == o && f.req != true ? "" : o }
                    }
                }
            } else if f.type == "number" {
                HStack {
                    TextField(f.placeholder ?? "", text: binding).keyboardType(f.step != nil ? .decimalPad : .numberPad).font(.on(16, .semibold))
                    if let u = f.unit { Text(u).font(.on(15)).foregroundStyle(T.muted) }
                }
                .padding(.horizontal, 16).frame(height: 52)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.sunken))
            } else {
                TextField(f.placeholder ?? "", text: binding).font(.on(16, .semibold))
                    .padding(.horizontal, 16).frame(height: 52)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.sunken))
                let hints = m.hints(f)
                if !hints.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(hints, id: \.self) { h in Chip(title: h, on: value == h) { Haptic.select(); binding.wrappedValue = h } }
                        }
                        .padding(.horizontal, 2).padding(.vertical, 6)
                    }
                }
            }
        }
        .id(f.key)
    }
}

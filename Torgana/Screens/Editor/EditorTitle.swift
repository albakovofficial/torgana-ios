import SwiftUI

// Название объявления (сайт 1.71.0, решение владельца 7 декабря): своего названия нет ни в одном разделе — сервер
// собирает его из характеристик («Пуховик Nuptse 700 · The North Face · M»), тем же кодом, что при сохранении.
// Форма показывает его вживую под характеристиками, а что вычистили из коротких полей («СРОЧНО», «!!!») — строкой ниже.

extension EditorModel {
    /// Поле, из которого собирается название («Что именно», «Модель», «Должность»…), — к нему ведёт подсказка.
    var titleField: FieldDef? { fields.first { $0.type == "text" && $0.title == true } }

    /// Название не собралось — что сказать продавцу; nil — всё в порядке (или раздел ещё не выбран).
    var titleProblem: String? {
        guard !sub.isEmpty, autoName.isEmpty else { return nil }
        if let e = autoError { return e }
        if let f = titleField { return "Заполните «\(f.label)» — из него собирается название" }
        return "Заполните главные характеристики — из них собирается название"
    }

    /// Характеристики поменялись — спросить сервер через четверть секунды: пока печатают, не на каждую букву.
    func titleChanged() {
        titleTask?.cancel()
        titleTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            await self?.loadAutoName()
        }
    }

    /// Название, которое ИИ придумал по фото, — в поле названия, если оно пустое (по границе слова, в его длину).
    func fillTitleField(_ text: String) {
        guard let f = titleField, (attrs[f.key] ?? "").isEmpty else { return }
        let max = Int(f.max ?? 30)
        let t = text.trimmingCharacters(in: .whitespaces)
        guard t.count > max else { attrs[f.key] = t; return }
        let cut = String(t.prefix(max))
        attrs[f.key] = cut.range(of: " ", options: .backwards).map { String(cut[..<$0.lowerBound]) } ?? cut
    }

    /// Подсказки под текстовым полем: модели выбранной марки или общие («*» — должности). Модель машины — списком (fixed).
    func hints(_ f: FieldDef) -> [String] {
        guard f.type == "text", f.fixed != true, let s = f.suggest else { return [] }
        return Array((s[attrs["brand"] ?? ""] ?? s["*"] ?? []).prefix(8))
    }

    /// Чего не хватает для названия — для карточки, пока оно не собралось.
    var titleWaiting: String {
        guard !sub.isEmpty else { return "Появится, когда выберете раздел" }
        let need = fields.filter { $0.req == true && !variantKeys.contains($0.key) && (attrs[$0.key] ?? "").isEmpty }.map { $0.label.lowercased() }
        return "Появится, когда укажете " + (need.isEmpty ? "главное" : need.joined(separator: ", "))
    }
}

/// Карточка «Название объявления» на шаге «Что продаёте» — как на сайте.
struct EditorTitleCard: View {
    @ObservedObject var m: EditorModel

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "sparkles")
                .font(.system(size: 16, weight: .semibold)).foregroundStyle(T.accent)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(T.card))
            VStack(alignment: .leading, spacing: 4) {
                Text("Название объявления".uppercased()).font(.on(12, .bold)).kerning(0.5).foregroundStyle(T.accent)
                if m.autoName.isEmpty {
                    Text(m.titleWaiting).font(.on(15, .semibold)).foregroundStyle(T.muted)
                } else {
                    Text(m.autoName).font(.on(18, .heavy)).foregroundStyle(T.text)
                        .contentTransition(.opacity).animation(.easeOut(duration: 0.15), value: m.autoName)
                }
                if let e = m.autoError {
                    Text(e).font(.on(13, .semibold)).foregroundStyle(T.danger)
                } else if !m.autoCut.isEmpty {
                    Text("Убрали из названия: \(m.autoCut.map { "«\($0)»" }.joined(separator: ", ")) — в названии только товар")
                        .font(.on(13, .semibold)).foregroundStyle(T.text)
                }
                Text("Собирается из характеристик — только главное. Поменяете их — название обновится.")
                    .font(.on(13)).foregroundStyle(T.text2)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.accentSoft))
        .accessibilityElement(children: .combine)
    }
}

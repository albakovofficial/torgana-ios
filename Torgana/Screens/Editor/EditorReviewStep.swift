import SwiftUI

// MARK: - Шаг 5 «Проверка» (21.12): список «что готово» с «Изменить» у каждого пункта, совет, если можно лучше,
// и страница объявления так, как её увидят покупатели (ListingView в режиме превью).
struct EditorReviewStep: View {
    @ObservedObject var m: EditorModel
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 0) {
                ForEach(rows.indices, id: \.self) { i in row(rows[i], last: i == rows.count - 1) }
            }
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raised))
            if m.photos.count < 3 && m.photos.count < m.photoLimit && m.check(1) == nil {
                Button { m.go(1) } label: {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "lightbulb").font(.system(size: 16, weight: .semibold)).foregroundStyle(T.warn)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Добавьте ещё фото — объявления с 3–5 фото смотрят заметно чаще.").font(.on(14, .semibold)).foregroundStyle(T.text)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("Добавить фото ›").font(.on(14, .bold)).foregroundStyle(T.accent)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.warnSoft))
                }
                .buttonStyle(.plain)
            }
            AutoSwitch(on: $m.autoRenew, title: "Публиковать снова автоматически", note: m.autoRenew ? "Через 30 дней выложим с новой датой" : "Через 30 дней уйдёт в Архив")
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raised))
            AgreePublicRow(state: $m.agree, what: "объявления").id("agree")
            Text("так увидят покупатели").font(.on(13)).foregroundStyle(T.muted).padding(.top, 6)
            ListingView(id: m.editId ?? 0, draft: .init(data: m.draftData, images: m.photos.map(\.image), edit: { m.edit($0) }))
            Button { nav.push(.page("rules")) } label: {
                (Text("Проверка модератором — обычно пара часов. Публикуя, вы принимаете ") + Text("правила").foregroundColor(T.accent))
                    .font(.on(12.5)).foregroundStyle(T.muted).multilineTextAlignment(.center)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 10)
        }
    }

    private struct Row { let step: Int; let title: String }

    private var rows: [Row] {
        let cat = [app.config?.category(m.category)?.name, m.subs.first { $0.id == m.sub }?.name].compactMap { $0 }.last ?? "не выбран"
        let price = m.price.filter(\.isNumber)
        return [
            Row(step: 0, title: "Раздел: \(cat)"),
            Row(step: 1, title: m.photos.isEmpty ? "Фото не добавлены" : "Фото: \(m.photos.count)"),
            Row(step: 2, title: m.check(2) == nil ? "Характеристики заполнены" : "Характеристики"),
            Row(step: 3, title: price.isEmpty ? "Цена и описание" : "Цена: \(Fmt.price(Int(price)))"),
            Row(step: 3, title: m.city.isEmpty ? "Город не указан" : "Город: \([m.city, m.place.text].filter { !$0.isEmpty }.joined(separator: ", "))")
        ] + (m.doc.need.map { [Row(step: 3, title: "Документ: \($0.rule.low)")] } ?? [])
    }

    private func row(_ r: Row, last: Bool) -> some View {
        let bad = r.step == 3 && r.title.hasPrefix("Город") ? m.city.isEmpty : r.title.hasPrefix("Документ") ? m.doc.problem != nil : m.check(r.step) != nil
        let soft = !bad && r.step == 1 && m.photos.isEmpty   // без фото можно, но лучше добавить
        let fg = bad ? T.danger : soft ? T.warn : T.good
        return Button { Haptic.select(); m.go(r.step) } label: {
            HStack(spacing: 12) {
                Image(systemName: bad || soft ? "exclamationmark" : "checkmark").font(.system(size: 10, weight: .heavy))
                    .foregroundStyle(fg)
                    .frame(width: 22, height: 22).background(Circle().fill(bad ? T.dangerSoft : soft ? T.warnSoft : T.goodSoft))
                Text(r.title).font(.on(15, .semibold)).foregroundStyle(T.text).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(bad ? "Заполнить" : soft ? "Добавить" : "Изменить").font(.on(14, .bold)).foregroundStyle(bad ? T.danger : T.accent)
            }
            .padding(.horizontal, 16).frame(height: 50)
            .overlay(alignment: .bottom) { if !last { T.line.frame(height: 1).padding(.leading, 50) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

import SwiftUI

// 21.12 (владелец: «не точь-в-точь как у Авито — красиво и удобно»), «Полка раскрывается»:
// на главной нажали плитку раздела — прямо под её рядом выдвигается вдавленная полка с язычком к плитке:
// картинка и название раздела, «N подразделов», кобальтовое «Все …» и подразделы выпуклыми плашками в две колонки.
// На странице раздела (поиск с разделом) — тот же блок «Подразделы» вместо строки, которую надо листать вбок.
struct SubShelf: View {
    let category: Category
    let subs: [Subcategory]
    @Binding var selected: String          // "" — весь раздел
    var home = false                       // главная: шапка с картинкой и крестиком, язычок к плитке
    var column: Int? = nil                 // столбец выбранной плитки (из 4) — над ним язычок
    var first = 9                          // сколько подразделов видно до «Ещё N»
    var cols = 4                           // столбцов плиток над полкой (для язычка)
    var allItem = true                     // плашка «Все …»; при подаче её нет — нужен конкретный подраздел
    var note: String? = nil                // подпись под названием вместо «N подразделов»
    var onClose: (() -> Void)? = nil
    @State private var open = false

    var body: some View {
        let shown = open || subs.count <= first + 1 ? subs : Array(subs.prefix(first))
        VStack(alignment: .leading, spacing: 12) {
            if home { head } else { Text("Подразделы").font(.on(16, .heavy)).foregroundStyle(T.text).padding(.leading, 2) }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible(), spacing: 9)], spacing: 9) {
                if allItem { item(id: "", name: Self.allName(category)) }
                ForEach(shown) { s in item(id: s.id, name: s.name) }
            }
            if subs.count > first + 1 { moreButton.frame(maxWidth: .infinity) }
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 16)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(T.sunken))
        .overlay(alignment: .top) { if let column { notch(column) } }
        // выбранный подраздел за «Ещё» — полка открыта сразу, чтобы его было видно
        .onAppear { if let i = subs.firstIndex(where: { $0.id == selected }), i >= first { open = true } }
    }

    private var head: some View {
        HStack(spacing: 12) {
            if UIImage(named: "Cat-\(category.id)") != nil {
                Image("Cat-\(category.id)").resizable().scaledToFit().frame(width: 52, height: 40)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(category.name).font(.on(19, .heavy)).foregroundStyle(T.text)
                Text(note ?? "\(subs.count) \(Fmt.plural(subs.count, "подраздел", "подраздела", "подразделов"))").font(.on(13, .semibold)).foregroundStyle(T.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let onClose {
                Button { Haptic.select(); onClose() } label: {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(T.muted)
                        .frame(width: 36, height: 36).background(Circle().fill(T.raisedSm))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Свернуть подразделы")
            }
        }
        .padding(.horizontal, 2)
    }

    private func item(id: String, name: String) -> some View {
        let on = selected == id
        let all = id.isEmpty
        return Button {
            Haptic.select()
            if selected != id { selected = id }
        } label: {
            HStack(spacing: 6) {
                Text(name).font(.on(14, .semibold)).lineLimit(2).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if all { Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)) }
            }
            .foregroundStyle(all && on ? .white : on ? T.accent : T.text)
            .padding(.leading, 14).padding(.trailing, 12)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background {
                let r = RoundedRectangle(cornerRadius: 16, style: .continuous)
                if all && on { r.fill(T.accentRaised) } else if on { r.fill(T.sunken) } else { r.fill(T.raisedSm) }
            }
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var moreButton: some View {
        Button {
            Haptic.select()
            withAnimation(.smooth(duration: 0.3)) { open.toggle() }
        } label: {
            HStack(spacing: 6) {
                Text(open ? "Свернуть" : "Ещё \(subs.count - first)").font(.on(14, .bold))
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .heavy)).rotationEffect(.degrees(open ? 180 : 0))
            }
            .foregroundStyle(T.text).padding(.horizontal, 18).frame(height: 38)
            .background(Capsule().fill(T.raisedSm))
        }
        .buttonStyle(.plain)
    }

    /// Язычок над столбцом выбранной плитки: ромбик цвета полки, наполовину выглядывает над её верхом.
    private func notch(_ column: Int) -> some View {
        HStack(spacing: 8) {
            ForEach(0..<cols, id: \.self) { i in
                Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
                    .overlay {
                        if i == column {
                            RoundedRectangle(cornerRadius: 3, style: .continuous).fill(T.surface)
                                .frame(width: 18, height: 18).rotationEffect(.degrees(45))
                                .shadow(color: T.shDark.opacity(0.5), radius: 1.5, x: 0, y: -1)
                                .mask(Rectangle().frame(width: 30, height: 15).offset(y: -7.5))
                        }
                    }
            }
        }
        .allowsHitTesting(false)
    }

    static func allName(_ c: Category) -> String {
        switch c.id {
        case "services": "Все услуги"
        case "realty": "Вся недвижимость"
        case "jobs": "Вся работа"
        case "transport": "Весь транспорт"
        case "electronics": "Вся электроника"
        case "personal": "Все личные вещи"
        case "home": "Всё для дома"
        case "hobby": "Всё для хобби"
        case "collectibles": "Всё коллекционное"
        case "animals": "Все животные"
        case "business": "Всё для бизнеса"
        default: "Весь раздел"
        }
    }
}

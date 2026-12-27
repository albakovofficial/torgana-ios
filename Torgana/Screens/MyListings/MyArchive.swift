import SwiftUI

// «Мои объявления»: разделы «Черновики» и «Архив» (2.3, владелец выбрал по макету 27.12) — как myarchive.js сайта:
// небольшие карточки, окно «Опубликовать снова» (новая дата, срок, автопубликация), вопрос «Продолжить черновик?».

/// Архив: снятые, те, у кого прошло 30 дней, и проданные. Названия и ключи ссылок — как ARCHIVE сайта.
enum ArchiveKind: String, CaseIterable, Identifiable {
    case archived, off, expired, sold
    var id: String { rawValue }
    var title: String {
        switch self { case .archived: "Все"; case .off: "Сняты"; case .expired: "Истекли"; case .sold: "Проданы" }
    }
    var empty: String {
        switch self {
        case .archived: "Снятые и проданные объявления появятся здесь. Любое можно опубликовать снова."
        case .off: "Снятые с публикации объявления появятся здесь."
        case .expired: "Здесь — те, у которых прошло 30 дней."
        case .sold: "Отметьте объявление «Продано», и оно появится здесь."
        }
    }
}

/// Переключатель «Автопубликация»: включён — через 30 дней выйдет снова с новой датой, выключен — уйдёт в Архив.
struct AutoSwitch: View {
    @Binding var on: Bool
    let title: String
    let note: String

    static func note(_ on: Bool, until: Double?) -> String { on ? "\(Fmt.date(until)) выложим снова" : "\(Fmt.date(until)) уйдёт в Архив" }

    var body: some View {
        Toggle(isOn: $on) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.on(15, .bold)).foregroundStyle(T.text)
                Text(note).font(.on(13.5)).foregroundStyle(T.muted).contentTransition(.opacity)
            }
        }
        .toggleStyle(SoftToggle(solid: true))
        .padding(.leading, 14).padding(.trailing, 12).padding(.vertical, 10)
    }
}

/// Небольшая карточка раздела: фото 96, текст справа, под ним — действия.
private struct RowCard<Info: View, Bottom: View>: View {
    let photo: String?
    var old = false
    let open: () -> Void
    @ViewBuilder let info: Info
    @ViewBuilder let bottom: Bottom

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: open) {
                HStack(alignment: .top, spacing: 14) {
                    RowPhoto(photo: photo, size: 96, radius: 18, label: true).saturation(old ? 0.45 : 1).opacity(old ? 0.85 : 1)
                    VStack(alignment: .leading, spacing: 4) { info }.frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            bottom
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.raisedSm))
    }
}

/// Фото карточки; нет — пунктирная рамка со значком.
struct RowPhoto: View {
    let photo: String?
    let size: CGFloat
    let radius: CGFloat
    var label = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Group {
            if let photo { RemoteImage(url: API.shared.media(photo), contentMode: .fill, maxPixel: Int(size * 3)) } else {
                VStack(spacing: 4) {
                    Image(systemName: "photo").font(.system(size: size > 60 ? 22 : 16, weight: .medium))
                    if label { Text("Нет фото").font(.on(12.5, .semibold)) }
                }
                .foregroundStyle(T.muted)
                .frame(width: size, height: size)
                .overlay(shape.strokeBorder(T.faint.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [5, 4])))
            }
        }
        .frame(width: size, height: size).clipShape(shape)
    }
}

private struct RowButton: View {
    let title: String
    var icon: String? = nil
    var main = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let icon { Image(systemName: icon).font(.system(size: 14, weight: .bold)) }
                Text(title).font(.on(15, .bold)).lineLimit(1).minimumScaleFactor(0.85)
            }
            .foregroundStyle(main ? .white : T.accent)
            .frame(maxWidth: .infinity).frame(height: 44)
            .background(Capsule().fill(main ? T.accentFill : T.accentSoft))
        }
        .buttonStyle(.plain)
    }
}

/// Снятое, истёкшее или проданное объявление.
struct ArchiveCard: View {
    let l: MyListing
    @ObservedObject var store: MyListingsStore
    @EnvironmentObject private var nav: Nav
    @State private var ask = MyAsk()

    var body: some View {
        RowCard(photo: l.photo, old: true) { nav.push(.listing(l.id)) } info: {
            Text(l.title).font(.on(16.5, .bold)).foregroundStyle(T.text).lineLimit(2).multilineTextAlignment(.leading)
            Text(l.priceText).font(.on(18, .heavy)).foregroundStyle(T.text)
            HStack(spacing: 6) {
                Circle().fill(tone.0).frame(width: 7, height: 7)
                Text(when).font(.on(13, .semibold)).foregroundStyle(tone.0).lineLimit(1)
            }
            .padding(.horizontal, 11).frame(height: 28).background(Capsule().fill(tone.1)).padding(.top, 2)
            Text("\(l.expiresAt == nil ? "Создано" : "Опубликовано") \(Fmt.day(l.createdAt))").font(.on(13.5)).foregroundStyle(T.muted)
        } bottom: {
            HStack(spacing: 8) {
                RowButton(title: "Опубликовать снова", icon: "arrow.clockwise") { ask.repost = true }
                Menu { MyActions(l: l, store: store, ask: $ask) } label: {
                    Image(systemName: "ellipsis").font(.system(size: 15, weight: .bold)).foregroundStyle(T.text)
                        .frame(width: 44, height: 44).background(Circle().fill(T.surface))
                }
                .accessibilityLabel("Действия с объявлением")
            }
        }
        .modifier(MyAskSheets(l: l, store: store, ask: $ask))
        #if DEBUG
        .task { if UserDefaults.standard.string(forKey: "sheet") == "repost", store.archive.first?.id == l.id { try? await Task.sleep(for: .seconds(1)); ask.repost = true } }   // снимки CI
        #endif
    }

    private var tone: (Color, Color) {
        switch l.archiveKind { case .sold: (T.good, T.goodSoft); case .expired: (T.warnInk, T.warnSoft); default: (T.muted, T.surface) }
    }
    private var when: String {
        switch l.archiveKind {
        case .sold: "Продано \(Fmt.day(l.updatedAt))"
        case .expired: "Истекло \(Fmt.day(l.expiresAt))"
        default: "Снято \(Fmt.day(l.updatedAt))"
        }
    }
}

/// Незаконченное объявление: сколько заполнено, что осталось, «Продолжить».
struct DraftCard: View {
    let d: DraftItem
    @ObservedObject var store: MyListingsStore
    @EnvironmentObject private var nav: Nav

    var body: some View {
        RowCard(photo: d.photo, open: resume) {
            Text(d.name).font(.on(16.5, .bold)).foregroundStyle(T.text).lineLimit(2).multilineTextAlignment(.leading)
            if let p = d.priceText { Text(p).font(.on(18, .heavy)).foregroundStyle(T.text) }
            else { Text("Цена не указана").font(.on(14)).foregroundStyle(T.muted) }
            HStack(spacing: 4) {
                ForEach(0..<max(1, d.steps), id: \.self) { i in Capsule().fill(i < d.filled ? T.accentFill : T.line).frame(height: 5) }
            }
            .padding(.top, 5)
            Text("Заполнено \(d.filled) из \(d.steps)").font(.on(13.5)).foregroundStyle(T.muted)
        } bottom: {
            Group {
                if d.left.isEmpty { Text("Всё заполнено").fontWeight(.bold) + Text(" — проверьте и опубликуйте") }
                else { Text("Осталось: ") + Text(d.left.joined(separator: ", ")).fontWeight(.bold) }
            }
            .font(.on(14)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 13).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(T.surface))
            HStack(spacing: 8) {
                RowButton(title: "Продолжить", main: true, action: resume)
                Button { Task { await store.deleteDraft(d) } } label: {
                    Image(systemName: "trash").font(.system(size: 15, weight: .semibold)).foregroundStyle(T.danger)
                        .frame(width: 44, height: 44).background(Circle().fill(T.surface))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Удалить черновик")
            }
            Text("Изменён \(Fmt.day(d.updatedAt)) · хранится ещё \(d.days) \(Fmt.plural(d.days, "день", "дня", "дней"))").font(.on(13.5)).foregroundStyle(T.muted)
        }
    }

    private func resume() { nav.open(path: "/new?draft=\(d.id)") }
}

/// Окно снизу по высоте содержимого.
private struct FitSheet: ViewModifier {
    @State private var height: CGFloat = 420
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 16).padding(.top, 26).padding(.bottom, 12)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .frame(maxHeight: .infinity, alignment: .top)
            .background(T.bg)
            .presentationDetents([.height(height)])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(30)
    }
}

/// «Опубликовать снова»: было — станет. Дата новая и снова 30 дней — не чаще раза в 7 дней (renewAt); раньше — прежние.
struct RepostSheet: View {
    struct Item { let id: Int; let title: String; let price: String; let status: MyStatus; let expired: Bool; let createdAt: Double?; let expiresAt: Double?; let renewAt: Double?; let autoRenew: Bool }
    let item: Item
    let done: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var auto: Bool
    @State private var busy = false
    private let now = Date().timeIntervalSince1970 * 1000

    init(item: Item, done: @escaping () async -> Void) {
        self.item = item; self.done = done
        _auto = State(initialValue: item.autoRenew)
    }

    private var fresh: Bool { item.expired || now >= (item.renewAt ?? 0) }
    private var until: Double { fresh ? now + 30 * 86_400_000 : item.expiresAt ?? now + 30 * 86_400_000 }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Опубликовать снова").font(.on(22, .heavy)).foregroundStyle(T.text)
                Text("\(item.title) · \(item.price)").font(.on(15)).foregroundStyle(T.muted).lineLimit(2)
            }
            .padding(.horizontal, 4)
            VStack(spacing: 0) {
                row("Дата публикации") {
                    if fresh { Text(Fmt.date(item.createdAt)).strikethrough().foregroundStyle(T.muted) + Text("  ") + Text(Fmt.date(now)).fontWeight(.bold).foregroundStyle(T.good) }
                    else { Text(Fmt.date(item.createdAt)).fontWeight(.bold).foregroundStyle(T.text) }
                }
                SoftDivider()
                row("Покажем до") { Text(Fmt.date(until)).fontWeight(.bold).foregroundStyle(T.text) }
            }
            .padding(.horizontal, 16)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.raisedSm))
            if !fresh {
                Text("Дата обновляется не чаще раза в 7 дней — следующий раз с \(Fmt.date(item.renewAt)).").font(.on(14)).foregroundStyle(T.muted)
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4)
            }
            AutoSwitch(on: $auto, title: "Публиковать снова автоматически", note: AutoSwitch.note(auto, until: until))
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.raisedSm))
            Button { Task { await publish() } } label: { if busy { ProgressView().tint(.white) } else { Text("Опубликовать") } }
                .buttonStyle(TButton(kind: .accent, height: 54)).disabled(busy).padding(.top, 2)
        }
        .modifier(FitSheet())
    }

    private func row<V: View>(_ title: String, @ViewBuilder _ value: () -> V) -> some View {
        HStack(spacing: 10) {
            Text(title).foregroundStyle(T.muted)
            Spacer(minLength: 8)
            value()
        }
        .font(.on(15)).frame(minHeight: 46)
    }

    private func publish() async {
        busy = true
        if await MyListingsStore.setStatus(item.id, .active, "Опубликовано до \(Fmt.date(until))", auto: auto) { dismiss(); await done() }
        busy = false
    }
}

/// Нажали «Разместить», а начатое не закончено: продолжить или начать новое. Закрыли окно — остаёмся на новом объявлении.
struct DraftPicker: View {
    let items: [DraftItem]
    let pick: (Int) -> Void
    let all: () -> Void
    let fresh: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Продолжить черновик?").font(.on(22, .heavy)).foregroundStyle(T.text)
                Text("Вы начали и не закончили").font(.on(15)).foregroundStyle(T.muted)
            }
            .padding(.horizontal, 4).padding(.bottom, 6)
            ForEach(items.prefix(4)) { d in
                row(d.name, "Заполнено \(d.filled) из \(d.steps)", photo: AnyView(RowPhoto(photo: d.photo, size: 48, radius: 13))) { pick(d.id) }
            }
            if items.count > 4 { row("Все черновики", "\(items.count)", photo: nil, all) }
            Button(action: fresh) { Label("Новое объявление", systemImage: "plus") }
                .buttonStyle(TButton(kind: .accent, height: 54)).padding(.top, 4)
        }
        .modifier(FitSheet())
    }

    private func row(_ title: String, _ sub: String, photo: AnyView?, _ action: @escaping () -> Void) -> some View {
        Button { Haptic.select(); action() } label: {
            HStack(spacing: 13) {
                if let photo { photo }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.on(15.5, .bold)).foregroundStyle(T.text).lineLimit(1)
                    Text(sub).font(.on(14)).foregroundStyle(T.muted)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(T.faint)
            }
            .padding(.leading, photo == nil ? 16 : 8).padding(.trailing, 14).padding(.vertical, 8).frame(minHeight: 64)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.raisedSm))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

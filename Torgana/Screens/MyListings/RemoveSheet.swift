import SwiftUI

// «Почему снимаете?» (сайт 1.159.0, remove-sheet.js; решение владельца 31.12) — одна шторка вместо «Продано» и «Снять».
// В счётчик продаж идёт только «Продано на Торгане»; кто купил — из переписок по объявлению, покупателя просим подтвердить.
struct RemoveSheet: View {
    let item: RemoveItem
    /// Закончился один размер или цвет: показать выбор вариантов на странице объявления.
    let oneVariant: () -> Void
    let done: () async -> Void

    private enum Step { case why, other, who, finish }
    @State private var step = Step.why
    @State private var buyers: [RemoveBuyer] = []
    @State private var buyer: RemoveBuyer?
    @State private var result: RemoveResult?
    @State private var text = ""
    @State private var busy = false
    @FocusState private var typing: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch step {
            case .why: why
            case .other: other
            case .who: who
            case .finish: finish
            }
        }
        .disabled(busy)
        .modifier(FitSheet())
        .onDisappear { if result != nil { Task { await done() } } }   // закрыли как угодно — список обновится
        #if DEBUG
        .task {   // снимки CI: «-sheet sold-who», «-sheet sold-done»
            let s = UserDefaults.standard.string(forKey: "sheet") ?? ""
            guard ["sold-who", "sold-done"].contains(s) else { return }
            await askBuyer()
            if s == "sold-done", let b = buyers.first { await sold(b) }
        }
        #endif
    }

    // MARK: шаги

    @ViewBuilder private var why: some View {
        HStack(spacing: 13) {
            photo(58, 17)
            VStack(alignment: .leading, spacing: 2) {
                Text("Почему снимаете?").font(.on(22, .heavy)).foregroundStyle(T.text).minimumScaleFactor(0.8)
                HStack(spacing: 0) {   // длинное название обрезается, цена видна всегда
                    Text(item.title).lineLimit(1)
                    if let p = item.price { Text(", \(p)").lineLimit(1).layoutPriority(1) }
                }
                .font(.on(14)).foregroundStyle(T.muted)
            }
            Spacer(minLength: 0)
        }
        Button { Task { await askBuyer() } } label: {
            HStack(spacing: 13) {
                Image(systemName: "checkmark").font(.system(size: 22, weight: .heavy)).foregroundStyle(.white)
                    .frame(width: 54, height: 54).background(Circle().fill(Soft.done))
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.variants ? "Всё продано на Торгане" : RemoveReason.here.title(deal: item.deal)).font(.on(18, .heavy)).foregroundStyle(T.text)
                    Text(RemoveReason.here.note(deal: item.deal)).font(.on(14, .semibold)).foregroundStyle(Soft.mint.ink)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if busy { ProgressView() } else { chevron.foregroundStyle(Soft.mint.ink) }
            }
            .padding(.horizontal, 16).padding(.vertical, 14).frame(minHeight: 92)
            .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Soft.mint.fill))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        if let until = item.paidUntil {
            Label { Text("Продвижение идёт до \(Fmt.dayMonth(until)). После снятия срок не остановится").fixedSize(horizontal: false, vertical: true) }
                icon: { Image(systemName: "bolt").foregroundStyle(Soft.sand.ink) }
                .font(.on(14.5, .semibold)).foregroundStyle(T.text)
                .padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Soft.sand.fill))
        }
        group {
            if item.variants {
                row("Закончился один вариант", "Выберите его и нажмите «Нет в наличии»") { dismiss(); oneVariant() }
                SoftDivider()
            }
            ForEach(RemoveReason.allCases.filter { $0 != .here }, id: \.self) { r in
                if r != .elsewhere { SoftDivider() }
                row(r.title(deal: item.deal), r.note(deal: item.deal)) {
                    if r == .other { step = .other; typing = true } else { Task { await leave(r) } }
                }
            }
        }
    }

    @ViewBuilder private var other: some View {
        heading("Что случилось?", "Видит только команда Торганы")
        TextField("Например: сначала отремонтирую", text: $text, axis: .vertical)
            .lineLimit(3...6).focused($typing).modifier(InputBox(multiline: true))
            .onChange(of: text) { _, v in if v.count > 300 { text = String(v.prefix(300)) } }
        Button { Task { await leave(.other) } } label: { if busy { ProgressView().tint(.white) } else { Text("Снять объявление") } }
            .buttonStyle(TButton(kind: .accent, height: 54))
        quiet("Назад") { typing = false; step = .why }
    }

    @ViewBuilder private var who: some View {
        heading(item.deal ? "С кем договорились?" : "Кому продали?", item.deal ? "Человек подтвердит и сможет оставить отзыв" : "Подтвердит покупку и сможет оставить отзыв")
        group {
            ForEach(buyers) { b in
                if b.id != buyers.first?.id { SoftDivider() }
                Button { Task { await sold(b) } } label: { person(b, sub: b.text.flatMap { $0.isEmpty ? nil : "«\($0)»" }, right: Fmt.day(b.at)) }.buttonStyle(.plain)
            }
        }
        group { row("Его нет в списке", "Снимем без подтверждения") { Task { await sold(nil) } } }
        quiet("Назад") { step = .why }
    }

    @ViewBuilder private var finish: some View {
        VStack(spacing: 6) {
            photo(112, 34)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "checkmark").font(.system(size: 19, weight: .heavy)).foregroundStyle(.white)
                        .frame(width: 40, height: 40).background(Circle().fill(Soft.done)).overlay(Circle().strokeBorder(T.bg, lineWidth: 5).padding(-5)).offset(x: 7, y: 7)
                }
                .padding(.bottom, 14)
            Text(item.deal ? "Поздравляем!" : "С продажей!").font(.on(28, .heavy)).foregroundStyle(T.text)
            Text("Объявление теперь в Архиве").font(.on(15.5)).foregroundStyle(T.muted)
        }
        .frame(maxWidth: .infinity).padding(.top, 4).padding(.bottom, 8)
        if let r = result {
            if r.counted {
                HStack(spacing: 15) {
                    Text(Fmt.number(r.sales.total)).font(.on(46, .heavy)).foregroundStyle(T.text).lineLimit(1).minimumScaleFactor(0.6)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(Sales.noun(r.sales.total, deals: r.sales.deals)) на Торгане").font(.on(16.5, .bold)).foregroundStyle(T.text)
                        Text("видно в вашем профиле").font(.on(14, .semibold)).foregroundStyle(Soft.mint.ink)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 18).padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Soft.mint.fill))
                .accessibilityElement(children: .combine)
            } else {
                group { person(nil, title: "Пока не в счёте", sub: r.why ?? "") }
            }
            if r.asked == true, let b = buyer { group { person(b, title: "Ждём ответа: \(b.name)", sub: "Подтвердит и сможет оставить отзыв") } }
        }
        Button("Готово") { dismiss() }.buttonStyle(TButton(kind: .accent, height: 54)).padding(.top, 4)
        quiet("Вернуть объявление") { Task { await putBack() } }
    }

    // MARK: части

    private var chevron: some View { Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)) }

    private func heading(_ title: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.on(24, .heavy)).foregroundStyle(T.text)
            Text(sub).font(.on(15)).foregroundStyle(T.muted)
        }
        .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4).padding(.bottom, 2)
    }

    private func group<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(spacing: 0) { content() }
            .padding(.horizontal, 20).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(T.raisedSm))
    }

    private func row(_ title: String, _ sub: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.on(16.5, .bold)).foregroundStyle(T.text)
                    Text(sub).font(.on(14)).foregroundStyle(T.muted)
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                chevron.foregroundStyle(T.muted)
            }
            .padding(.vertical, 8).frame(minHeight: 66).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func person(_ b: RemoveBuyer?, title: String? = nil, sub: String?, right: String? = nil) -> some View {
        HStack(spacing: 13) {
            if let b { Avatar(name: b.name, url: b.avatar, size: 44).accessibilityHidden(true) } else { SoftIcon(icon: "info", tone: .sand, size: 44) }
            VStack(alignment: .leading, spacing: 1) {
                Text(title ?? b?.name ?? "").font(.on(16.5, .bold)).foregroundStyle(T.text)
                if let sub { Text(sub).font(.on(14)).foregroundStyle(T.muted).lineLimit(right == nil ? 3 : 1) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if let right { Text(right).font(.on(13.5)).foregroundStyle(T.muted) }
        }
        .padding(.vertical, 8).frame(minHeight: 66).contentShape(Rectangle())
    }

    private func quiet(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(title, action: action).font(.on(15, .semibold)).foregroundStyle(T.muted).frame(maxWidth: .infinity, minHeight: 44).buttonStyle(.plain)
    }

    @ViewBuilder private func photo(_ size: CGFloat, _ radius: CGFloat) -> some View {
        Group {
            if let u = API.shared.media(item.photo) { RemoteImage(url: u) } else { SoftIcon(icon: "tag", tone: .mint, size: size) }
        }
        .frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous)).accessibilityHidden(true)
    }

    // MARK: запросы

    private func send(_ reason: RemoveReason, conversation: Int? = nil) async -> RemoveResult? {
        busy = true
        defer { busy = false }
        var body: [String: JSONValue] = ["reason": .string(reason.rawValue)]
        if reason == .other { body["text"] = .string(text.trimmingCharacters(in: .whitespacesAndNewlines)) }
        if let conversation { body["conversationId"] = .number(Double(conversation)) }
        do { return try await API.shared.post("/api/listings/\(item.id)/remove", body) }
        catch { AppState.shared.fail(error); return nil }
    }

    private func leave(_ r: RemoveReason) async {
        guard await send(r) != nil else { return }
        Haptic.success()
        let id = item.id, after = done
        dismiss()
        AppState.shared.show("Снято. Теперь в Архиве") { if await MyListingsStore.setStatus(id, .active, "Вернули в «Объявления»", keep: true) { await after() } }
        await after()
    }

    private func askBuyer() async {
        busy = true
        buyers = ((try? await API.shared.get("/api/listings/\(item.id)/buyers")) as RemoveBuyers?)?.items ?? []
        busy = false
        if buyers.isEmpty { await sold(nil) } else { step = .who }   // никто не писал — спрашивать некого
    }

    private func sold(_ b: RemoveBuyer?) async {
        guard let r = await send(.here, conversation: b?.conversationId) else { return }
        Haptic.success()
        buyer = b; result = r; step = .finish
    }

    private func putBack() async {
        busy = true
        let ok = await MyListingsStore.setStatus(item.id, .active, "Вернули в «Объявления»", keep: true)
        busy = false
        if ok { dismiss() }
    }
}

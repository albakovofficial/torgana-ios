import SwiftUI

// Чат одного вопроса в поддержку: шапка с номером и состоянием, приветствие на чистом листе, строка над полем
// («вопрос у нас», «Помогло?», готовый ответ) и итог закрытого вопроса. Как на сайте — public/assets/js/support.js.
extension ChatView {
    /// «Вопрос № 1002» и состояние; на чистом листе — «Поддержка Торганы». Справа — «Архив», если есть прошлые вопросы.
    @ViewBuilder var supportHeader: some View {
        if let q = chat.question {
            VStack(alignment: .leading, spacing: 5) {
                Button {
                    UIPasteboard.general.string = "№ \(q.no)"; Haptic.success(); AppState.shared.show("Номер скопирован")
                } label: { Text(q.title).font(.on(19, .heavy)).foregroundStyle(T.text).lineLimit(1).minimumScaleFactor(0.7) }
                    .buttonStyle(.plain).accessibilityHint("Скопировать номер")
                SupportChip(state: q.state)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text("Поддержка Торганы").font(.on(18, .heavy)).foregroundStyle(T.text).lineLimit(1).minimumScaleFactor(0.7)
                    Verified(size: 17)
                }
                Text("Отвечают люди, а не боты").font(.on(13.5)).foregroundStyle(T.text2).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        if chat.question?.closed == true || past.items.contains(where: { $0.id != chat.askID }) {
            Button { nav.push(.supportArchive) } label: {
                Label(past.open.count > 1 ? "Вопросы" : "Архив", systemImage: "archivebox").font(.on(14.5, .semibold)).labelStyle(TightLabel())
                    .foregroundStyle(T.text).fixedSize().padding(.horizontal, 14).frame(height: 42).background(Capsule().fill(T.raised))
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder var supportBar: some View {
        VStack(spacing: 10) {
            if let q = chat.question {
                if q.closed { SupportClosedCard(q: q) { nav.replaceTop(.supportNew(about: nil)) } }
                else if q.state == "answered", q.name == "Вопрос" { SupportAskCard(closesAt: q.closesAt) { await chat.rate($0); if !$0 { focused = true } } }
                else if q.state == "waiting" {
                    Label("Вопрос у нас. Ответим здесь и пришлём уведомление", systemImage: "clock").font(.on(14.5)).foregroundStyle(T.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.accentSoft))
                }
            } else {
                if let h = hintNow { SupportTip(hint: h) }
                if let a = chat.about { SupportAboutCard(about: a, remove: { withAnimation(.easeOut(duration: 0.2)) { chat.about = nil } }) }
            }
        }
        .padding(.horizontal, 12).padding(.bottom, 8)
        .animation(.easeOut(duration: 0.2), value: hintNow)
        .task { _ = try? await past.load() }
        .onChange(of: chat.question?.state) { Task { _ = try? await past.load() } }
        .task {
            // Пришли с объявления или страницы продавца — карточка над полем (сервер проверяет, что приложить можно).
            guard case .ask(.none, let ref?) = kind, chat.askID == nil else { return }
            let h: SupportHint? = try? await API.shared.get("/api/support/hint", query: ["about": ref])
            if chat.askID == nil { withAnimation(.easeOut(duration: 0.2)) { chat.about = h?.about } }
        }
        .task(id: text) {
            // Новый вопрос: пока человек пишет, показываем готовый ответ. Похоже на обман — предупреждаем.
            let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard chat.askID == nil, t.count > 3 else { hintNow = nil; return }
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            let h: SupportHint? = try? await API.shared.get("/api/support/hint", query: ["q": String(t.prefix(300))])
            guard !Task.isCancelled else { return }
            hintNow = h.flatMap { $0.topic == "fraud" || $0.faq.contains(where: AppConfig.shown) ? $0 : nil }
        }
    }
}

/// Чистый лист: облачко, «Анна, что случилось?» и три частых вопроса.
struct SupportStart: View {
    let writing: Bool
    @State private var open: Int?

    private var title: String {
        let name = (AppState.shared.me?.name ?? "").split(separator: " ").first.map(String.init) ?? ""
        return name.isEmpty || name.count > 13 ? "Что случилось?" : "\(name), что случилось?"
    }

    var body: some View {
        let faq = Array((AppState.shared.config?.faq ?? []).prefix(3))
        VStack(spacing: 0) {
            SupportBuddy(writing: writing).padding(.leading, 12)
            Text(title).font(.on(25, .heavy)).foregroundStyle(T.text).multilineTextAlignment(.center).padding(.top, 12)
            Text("Напишите внизу, мы ответим здесь же").font(.on(15.5)).foregroundStyle(T.text2).multilineTextAlignment(.center).padding(.top, 6)
            if !faq.isEmpty {
                SupportFaq(items: faq, open: $open).padding(.top, 20)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 4).padding(.vertical, 10)
        .frame(maxWidth: .infinity)
    }
}

/// Вопросы, которые раскрываются в ответ, — одной карточкой.
struct SupportFaq: View {
    let items: [[String]]
    @Binding var open: Int?

    var body: some View {
        VStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { i in
                if i > 0 { T.line.frame(height: 1) }
                VStack(alignment: .leading, spacing: 0) {
                    Button { Haptic.select(); withAnimation(.easeOut(duration: 0.2)) { open = open == i ? nil : i } } label: {
                        HStack(spacing: 12) {
                            Text(items[i][0]).font(.on(15.5, .semibold)).foregroundStyle(T.text).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.down").font(.system(size: 13, weight: .bold)).foregroundStyle(T.muted).rotationEffect(.degrees(open == i ? 180 : 0))
                        }
                        .padding(.vertical, 10).frame(minHeight: 52).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if open == i {
                        Text(items[i][1]).font(.on(15)).foregroundStyle(T.text2).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                            .padding(.bottom, 14).transition(.opacity)
                    }
                }
                .padding(.horizontal, 18)
            }
        }
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.raised))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

/// Пока человек пишет новый вопрос: готовый ответ или предупреждение об обмане.
struct SupportTip: View {
    let hint: SupportHint
    @State private var open: Int?

    var body: some View {
        if hint.topic == "fraud" {
            Label("Не переводите деньги и не называйте коды из СМС", systemImage: "exclamationmark.shield").font(.on(15)).foregroundStyle(T.text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.warnSoft))
        } else {
            SupportFaq(items: Array(hint.faq.filter { $0.count == 2 && AppConfig.shown($0) }.prefix(1)), open: $open)
        }
    }
}

/// Приложенное объявление или продавец; remove — ещё не отправили, можно убрать.
struct SupportAboutCard: View {
    let about: SupportAbout
    var remove: (() -> Void)? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 11) {
            Button { action?() } label: {
                HStack(spacing: 11) {
                    Group {
                        if let p = about.photo { RemoteImage(url: API.shared.media(p)) }
                        else { Image(systemName: about.kind == "user" ? "person.fill" : "tag.fill").font(.system(size: 17, weight: .semibold)).foregroundStyle(T.accent).frame(maxWidth: .infinity, maxHeight: .infinity).background(T.accentSoft) }
                    }
                    .frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: about.kind == "user" ? 22 : 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(about.title).font(.on(15, .semibold)).foregroundStyle(T.text).lineLimit(1)
                        Text(about.sub ?? "").font(.on(13.5)).foregroundStyle(T.text2).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if remove == nil { Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(T.faint).padding(.trailing, 6) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(action == nil)
            if let remove {
                Button(action: remove) { Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(T.muted).frame(width: 40, height: 40).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel("Убрать")
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.raised))
    }
}

/// «Помогло?» под нашим ответом.
struct SupportAskCard: View {
    let closesAt: Double?
    let rate: (Bool) async -> Void
    @State private var busy = false

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Помогло?").font(.on(18, .heavy)).foregroundStyle(T.text)
                if let closesAt { Text("Вопрос закроется \(Fmt.dayMonth(closesAt))").font(.on(13.5)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 0)
            button("Да", Color(hex: 0x1C8A49), .white, true)
            button("Нет", T.card, T.text, false)
        }
        .padding(.leading, 18).padding(.trailing, 10).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(T.goodSoft))
        .disabled(busy)
    }

    private func button(_ t: String, _ fill: Color, _ ink: Color, _ yes: Bool) -> some View {
        Button { busy = true; Task { await rate(yes); busy = false } } label: {
            Text(t).font(.on(16, .bold)).foregroundStyle(ink).frame(width: 74, height: 48).background(Capsule().fill(fill)).contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Закрытый вопрос: вместо поля — почему закрыт и «Задать новый вопрос».
struct SupportClosedCard: View {
    let q: SupportQuestion
    let again: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 13) {
                Image(systemName: "lock.fill").font(.system(size: 16, weight: .semibold)).foregroundStyle(T.text2)
                    .frame(width: 44, height: 44).background(Circle().fill(T.surface2))
                VStack(alignment: .leading, spacing: 2) {
                    Text(q.name == "Вопрос" ? "Вопрос закрыт" : "Разговор закрыт").font(.on(17.5, .heavy)).foregroundStyle(T.text)
                    Text("\(q.reason) Переписка в архиве.").font(.on(14.5)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            Button("Задать новый вопрос", action: again).buttonStyle(TButton(kind: .accent))
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(T.raised))
        .accessibilityElement(children: .contain)
    }
}

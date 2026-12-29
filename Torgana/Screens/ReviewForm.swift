import SwiftUI

// 21.12: «Оцените продавца» — форма отзыва (в чате после сделки, из баннера в ленте) и баннер на главной.
// Как на сайте (reviewModal, reviewAsk в reviews.js): звёзды, метки по оценке, текст по желанию.

/// Форма отзыва: 1–5 звёзд, метки (при 4–5 — «Что понравилось», при 1–3 — «Что было не так», до четырёх), текст.
/// Текст проверит модератор; только звёзды и метки публикуются сразу. Изменить можно 30 дней после сделки.
struct ReviewFormSheet: View {
    let conversationId: Int
    let state: ReviewState
    let seller: Person?
    var done: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @State private var stars = 0
    @State private var picked: [String] = []
    @State private var text = ""
    @State private var phase = SendButton.Phase.idle
    @State private var sent = false
    @State private var pops = [CGFloat](repeating: 0, count: 6)   // каждый +1 — звезда выпрыгивает
    @State private var error: String?
    @State private var agree = AgreePublic()

    private var tags: [String] { stars >= 4 ? state.tagsGood : stars > 0 ? state.tagsBad : [] }

    var body: some View {
        ZStack {
            if sent {
                FigureDoneView(fig: .star, title: "Спасибо!", sub: text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Отзыв уже виден в профиле продавца." : "Отзыв появится после проверки.",
                               buttons: [("Готово", { dismiss() })])
                    .transition(.opacity)
            } else { form.transition(.opacity) }
        }
        .background(T.bg)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear {
            if let m = state.mine { stars = m.stars; picked = m.tags; text = m.text }
            #if DEBUG
            if UserDefaults.standard.string(forKey: "sheet") == "thanks" { stars = 5; sent = true }   // снимки CI
            #endif
        }
    }

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Avatar(name: seller?.name ?? "", url: seller?.avatar, size: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Оцените продавца").font(.on(20, .heavy)).foregroundStyle(T.text)
                        if let n = seller?.name { Text(n).font(.on(14)).foregroundStyle(T.muted).lineLimit(1) }
                    }
                }
                if let m = state.mine, m.status == "rejected" {
                    Label("Отзыв не прошёл проверку: \(m.reason ?? ""). Исправьте и отправьте снова.", systemImage: "exclamationmark.triangle")
                        .font(.on(14)).foregroundStyle(T.text).padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.dangerSoft))
                }
                HStack(spacing: 10) {
                    ForEach(1...5, id: \.self) { i in
                        Button { choose(i) } label: {
                            Image(systemName: "star.fill").font(.system(size: 38, weight: .semibold))
                                .foregroundStyle(i <= stars ? Stars.gold : Stars.off)
                                .modifier(FigKick(t: pops[i], keys: [(0, 1), (0.02, 0.3), (0.55, 1.18), (0.8, 0.96), (1, 1)], how: .zoom))
                                .animation(.linear(duration: 0.42), value: pops[i])
                                .frame(width: 50, height: 50).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(i) из 5").accessibilityAddTraits(i == stars ? .isSelected : [])
                    }
                }
                .frame(maxWidth: .infinity)
                Text(stars > 0 && state.words.indices.contains(stars) ? state.words[stars] : "Нажмите на звезду")
                    .font(.on(16, .bold)).foregroundStyle(stars > 0 ? T.text : T.muted).frame(maxWidth: .infinity)
                if !tags.isEmpty {
                    Text(stars >= 4 ? "Что понравилось" : "Что было не так").font(.on(14, .bold)).foregroundStyle(T.muted).padding(.top, 2)
                    FlowLayout(spacing: 8) {
                        ForEach(tags, id: \.self) { t in
                            let on = picked.contains(t)
                            Button {
                                if on { picked.removeAll { $0 == t } } else if picked.count < 4 { picked.append(t) } else { AppState.shared.show("Не больше четырёх", bad: true) }
                            } label: {
                                HStack(spacing: 5) {
                                    if on { Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)) }
                                    Text(t).font(.on(14, .semibold))
                                }
                                .foregroundStyle(on ? .white : T.text)
                                .padding(.horizontal, 14).frame(height: 38)
                                .background(Capsule().fill(on ? AnyShapeStyle(T.accentRaised) : AnyShapeStyle(T.raisedSm)))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                }
                TextField("Как прошла сделка с продавцом? Это поможет другим покупателям", text: $text, axis: .vertical)
                    .lineLimit(4...8)
                    .modifier(InputBox(multiline: true))
                    .onChange(of: text) { _, v in if v.count > 1000 { text = String(v.prefix(1000)) }; error = nil }
                Text("Пишите о продавце, а не о товаре. Текст проверит модератор. Отзыв можно изменить в течение 30 дней после сделки.")
                    .font(.on(13)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                AgreePublicRow(state: $agree, what: "отзывы")
                if let error { Text(error).font(.on(13, .medium)).foregroundStyle(T.danger) }
                SendButton(title: state.mine == nil ? "Отправить отзыв" : "Сохранить", phase: phase) { Task { await send() } }
                    .disabled(stars == 0)
            }
            .padding(20)
        }
    }

    /// Звёзды загораются по очереди, до выбранной.
    private func choose(_ i: Int) {
        let was = stars
        stars = i
        picked = picked.filter { tags.contains($0) }
        Haptic.select()
        guard i > was else { return }
        for k in (was + 1)...i { Task { try? await Task.sleep(for: .milliseconds((k - was - 1) * 50)); pops[k] += 1 } }
    }

    private func send() async {
        guard agree.ok else { agree.ask(); return }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = ["stars": JSONValue.number(Double(stars)), "tags": .array(picked.map { .string($0) }), "text": .string(t)].merging(agree.body) { $1 }
        do {
            try await SendButton.run($phase) { _ = try await API.shared.post("/api/conversations/\(conversationId)/review", body, as: JSONValue.self) }
            if AgreePublic.needed { Task { await AppState.shared.refreshMe() } }
            done()
            withAnimation(.easeInOut(duration: 0.25)) { sent = true }
        } catch {
            if !error.isCancellation { self.error = error.userMessage() }
        }
    }
}

/// Баннер в ленте: «Оцените продавца» — последняя сделка без отзыва (30 дней после сделки).
struct ReviewAskBanner: View {
    struct Ask: Decodable { let conversationId: Int; let title: String; let seller: ReviewItem.Author }
    private struct Resp: Decodable { let ask: Ask? }
    /// Переписка, в которой сразу открыть форму отзыва (нажали «Оценить» в баннере) — смотрит ChatView.
    @MainActor static var openFor: Int?
    @EnvironmentObject private var nav: Nav
    @State private var ask: Ask?
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        VStack(spacing: 0) {   // пустой VStack живёт и без баннера — запрос в .task уходит
            if let a = ask {
                let row = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
                row {
                    HStack(spacing: 12) {
                        Avatar(name: a.seller.name, url: a.seller.avatar, size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Оцените продавца").font(.on(15.5, .bold)).foregroundStyle(T.text).lineLimit(1).minimumScaleFactor(0.7)
                            Text("\(a.seller.name) · \(a.title)").font(.on(13.5)).foregroundStyle(T.muted).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    Button("Оценить") { ReviewAskBanner.openFor = a.conversationId; nav.push(.chat(a.conversationId)) }
                        .buttonStyle(TButton(kind: .accent, height: 36, full: false))
                        .fixedSize()
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raised))
                .padding(.top, 12)
            }
        }
        .task {
            ask = (try? await API.shared.get("/api/my/review-ask", as: Resp.self))?.ask
        }
    }
}

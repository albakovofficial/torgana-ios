import SwiftUI

/// Вход в поддержку: есть открытый вопрос — его чат, несколько — список, нет — чистый лист. Решаем один раз, при открытии.
struct SupportHome: View {
    /// Новый вопрос, даже если есть открытый; about — к чему он (l12 — объявление, u5 — продавец).
    var fresh = false
    var about: String?
    @ObservedObject private var store = SupportStore.shared
    @State private var way: Way?
    @State private var error: String?

    private enum Way { case chat(Int?), list, old }

    var body: some View {
        Group {
            switch way {
            case .chat(let id): ChatView(kind: .ask(id, about: about))
            case .list: SupportArchive()
            case .old: ChatView(kind: .support)
            case nil:
                VStack(alignment: .leading) {
                    BackButton().padding(20)
                    if let error { LoadFailed(error: error) { await decide() }.padding(20) } else { LoadingView() }
                    Spacer()
                }
                .frame(maxWidth: .infinity)
                .background(T.bg.ignoresSafeArea())
                .toolbar(.hidden, for: .navigationBar).hidesTabBar()
            }
        }
        .task { if way == nil { await decide() } }
    }

    private func decide() async {
        do {
            let open = try await store.load().filter { !$0.closed }
            way = fresh || open.isEmpty ? .chat(nil) : open.count == 1 ? .chat(open[0].id) : .list
        } catch {
            if error.isCancellation { return }
            // Сайт ещё без вопросов с номерами (до 1.152.0) — прежний общий чат.
            if (error as? APIError)?.status == 404 { way = .old } else { self.error = error.userMessage() }
        }
    }
}

/// Архив: закрытые вопросы; открытые — сверху. Отсюда же — новый вопрос.
struct SupportArchive: View {
    @EnvironmentObject private var nav: Nav
    @ObservedObject private var store = SupportStore.shared
    @State private var error: String?
    @State private var loaded = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    BackButton()
                    Text(store.open.isEmpty ? "Архив вопросов" : "Мои вопросы").font(.on(22, .heavy)).foregroundStyle(T.text)
                }
                .padding(.top, 8).padding(.bottom, 4)
                if store.items.isEmpty {
                    if let error { LoadFailed(error: error) { await load() } }
                    else if loaded { Text("Вопросов ещё не было").font(.on(15.5)).foregroundStyle(T.muted).frame(maxWidth: .infinity).padding(.vertical, 40) }
                    else { LoadingView() }
                }
                if !store.open.isEmpty { heading("Открытые"); rows(store.open) }
                if !store.closed.isEmpty {
                    if !store.open.isEmpty { heading("Архив") }
                    rows(store.closed)
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 20)
        }
        .safeAreaInset(edge: .bottom) {
            Button { nav.push(.supportNew(about: nil)) } label: { Label("Новый вопрос", systemImage: "plus") }
                .buttonStyle(TButton(kind: .accent)).padding(.horizontal, 16).padding(.vertical, 10).background(T.bg)
        }
        .background(T.bg.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar).hidesTabBar()
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        do { try await store.load(); error = nil } catch { if !error.isCancellation { self.error = error.userMessage() } }
        loaded = true
    }

    private func heading(_ t: String) -> some View {
        Text(t).font(.on(18, .heavy)).foregroundStyle(T.text).padding(.leading, 6).padding(.top, 8)
    }

    private func rows(_ list: [SupportQuestion]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, q in
                if i > 0 { T.line.frame(height: 1) }
                Button { nav.push(.supportQuestion(q.id)) } label: { row(q) }.buttonStyle(.plain)
            }
        }
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.raised))
    }

    private func row(_ q: SupportQuestion) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(q.text.flatMap { $0.isEmpty ? nil : $0 } ?? q.name).font(.on(16, .semibold)).foregroundStyle(T.text).lineLimit(1)
                Text(q.closed ? "№ \(String(q.no)), закрыт \(Fmt.dayMonth(q.closedAt ?? 0))" : "№ \(String(q.no))").font(.on(14)).foregroundStyle(T.text2).lineLimit(1)
            }
            Spacer(minLength: 0)
            if (q.unread ?? 0) > 0 { Circle().fill(T.hot).frame(width: 10, height: 10).accessibilityLabel("Новый ответ") }
            if q.closed { Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(T.faint) } else { SupportChip(state: q.state) }
        }
        .padding(.leading, 18).padding(.trailing, 16).padding(.vertical, 12).frame(minHeight: 70).contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

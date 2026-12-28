import SwiftUI

// Портфолио «Работы» (сайт 1.147.0, works.js): карточка-снимок, полка в профиле, примеры в объявлении, все работы мастера.

/// Тёмная метка на снимке.
struct WorkTag: View {
    var icon: String? = nil
    var text: String? = nil
    var body: some View {
        HStack(spacing: 5) {
            if let icon { Image(systemName: icon).font(.system(size: 11.5, weight: .bold)) }
            if let text { Text(text).font(.on(13, .semibold)).lineLimit(1).fixedSize() }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, text == nil ? 8 : 10).frame(height: 28)
        .background(Capsule().fill(Color(hex: 0x0C0E14).opacity(0.66)))
    }
}

/// Снимок с названием поверх.
struct WorkTile: View {
    let w: WorkCard
    var radius: CGFloat = 22
    @EnvironmentObject private var nav: Nav

    var body: some View {
        Button { nav.push(.work(w.id)) } label: {
            Color.clear
                .overlay { RemoteImage(url: API.shared.media(w.photo)) }
                .background(T.surface)
                .overlay(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(w.title).font(.on(16, .bold)).lineLimit(2).multilineTextAlignment(.leading)
                        Text(w.photosText).font(.on(13.5, .medium)).opacity(0.92).lineLimit(1)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14).padding(.top, 60).padding(.bottom, 13)
                    .background(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: Color(hex: 0x0C0E14).opacity(0.6), location: 0.45), .init(color: Color(hex: 0x0C0E14).opacity(0.86), location: 1)],
                                               startPoint: .top, endPoint: .bottom))
                }
                .overlay(alignment: .topLeading) {
                    if w.pinned == true { WorkTag(icon: "pin.fill").padding(10) } else if w.video { WorkTag(icon: "play.fill", text: "Видео").padding(10) }
                }
                .overlay(alignment: .topTrailing) { if w.deal { WorkTag(icon: "checkmark", text: "Заказ на Торгане").padding(10) } }
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityLabel("\(w.title), \(w.photosText)\(w.deal ? ", заказ на Торгане" : "")")
    }
}

/// Лента снимков; bleed — отступ, на который она заходит за край.
private struct WorkRail: View {
    let items: [WorkCard]
    let size: CGSize
    let bleed: CGFloat
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(items) { w in WorkTile(w: w, radius: size.height > 250 ? 22 : 18).frame(width: size.width, height: size.height) }
            }
            .scrollTargetLayout()
            .padding(.horizontal, bleed)
        }
        .scrollTargetBehavior(.viewAligned)
        .padding(.horizontal, -bleed)
    }
}

/// «Работы 5 · Все».
private struct WorksHead: View {
    let title: String
    let n: Int
    let size: CGFloat
    var all: String?
    let open: () -> Void
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.on(size, .heavy)).foregroundStyle(T.text)
            Text("\(n)").font(.on(size, .semibold)).foregroundStyle(T.muted)
            Spacer(minLength: 8)
            if let all { Button(all, action: open).font(.on(15, .semibold)).foregroundStyle(T.accent).buttonStyle(.plain).frame(minHeight: 36) }
        }
    }
}

/// Полка в профиле мастера.
struct WorksShelfView: View {
    let shelf: WorksShelf
    let userId: Int
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @State private var all: [WorkCard]?
    @State private var kind = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            WorksHead(title: "Работы", n: shelf.total, size: 22, all: shelf.total > 1 ? "Все" : nil) { nav.push(.works(userId)) }
            if let s = shelf.sections, !s.isEmpty { WorkKinds(kinds: s.map(\.label), kind: $kind) }
            WorkRail(items: shown, size: CGSize(width: 248, height: 300), bleed: 20)
        }
        .task(id: kind) {   // остальное догружаем по первому выбранному виду
            guard !kind.isEmpty, all == nil, shelf.total > shelf.items.count else { return }
            do { let r: WorksList = try await API.shared.get("/api/users/\(userId)/works"); all = r.items } catch { app.fail(error) }
        }
    }
    private var shown: [WorkCard] { kind.isEmpty ? shelf.items : (all ?? shelf.items).filter { $0.kind == kind } }
}

/// «Все», «Плитка», «Отделка»…
struct WorkKinds: View {
    let kinds: [String]
    @Binding var kind: String
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip(title: "Все", on: kind.isEmpty) { kind = ""; Haptic.select() }
                ForEach(kinds, id: \.self) { k in Chip(title: k, on: kind == k) { kind = k; Haptic.select() } }
            }
            .padding(.horizontal, 20).padding(.vertical, 2)
        }
        .padding(.horizontal, -20)
    }
}

/// «Примеры работ» в объявлении об услуге.
struct WorksInListing: View {
    let shelf: WorksShelf
    let userId: Int
    @EnvironmentObject private var nav: Nav
    var body: some View {
        let n = shelf.count ?? shelf.items.count
        VStack(alignment: .leading, spacing: 12) {
            WorksHead(title: "Примеры работ", n: n, size: 20, all: shelf.total > n || n > 2 ? "Все \(shelf.total)" : nil) { nav.push(.works(userId)) }
            WorkRail(items: shelf.items, size: CGSize(width: 184, height: 212), bleed: 18)
        }
        .clipped()
        .panel(radius: 26, padding: 18)
    }
}

/// Все работы мастера.
struct WorksView: View {
    let userId: Int
    @State private var d: WorksList?
    @State private var error: String?
    @State private var kind = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    BackButton()
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Работы").font(.on(24, .heavy)).foregroundStyle(T.text)
                        if let d { Text("\(d.name), \(d.items.count) \(Fmt.plural(d.items.count, "работа", "работы", "работ"))").font(.on(14.5)).foregroundStyle(T.muted) }
                    }
                }
                .padding(.top, 6)
                if let d {
                    let kinds = d.items.reduce(into: [String]()) { if !$0.contains($1.kind) { $0.append($1.kind) } }
                    if kinds.count > 1 { WorkKinds(kinds: kinds, kind: $kind) }
                    if d.items.isEmpty { EmptyState(icon: "photo.on.rectangle", title: "Работ пока нет", text: "Мастер ещё не добавил примеры.") }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(d.items.filter { kind.isEmpty || $0.kind == kind }) { w in WorkTile(w: w).aspectRatio(5 / 6, contentMode: .fit) }
                    }
                } else if let error { LoadFailed(error: error) { await load() } } else { LoadingView() }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .sitePage()
        .task { await load() }
        .refreshable { await load() }
    }
    private func load() async {
        do { d = try await API.shared.get("/api/users/\(userId)/works"); error = nil } catch { if d == nil { self.error = error.userMessage() } }
    }
}

/// Свой профиль: вход в портфолио — тем, у кого есть услуги.
struct WorksEntry: View {
    let brief: WorksBrief
    @EnvironmentObject private var nav: Nav
    var body: some View {
        Button { nav.push(.myWorks); if brief.n == 0 { nav.push(.workForm(nil)) } } label: {
            HStack(spacing: 14) {
                Image(systemName: "photo.on.rectangle").font(.system(size: 20, weight: .medium)).foregroundStyle(T.accent)
                    .frame(width: 50, height: 50).background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(T.accentSoft))
                VStack(alignment: .leading, spacing: 2) {
                    Text(brief.n > 0 ? "Мои работы" : "Покажите свои работы").font(.on(16.5, .bold)).foregroundStyle(T.text)
                    Text(brief.n > 0 ? "\(brief.n) в портфолио" : "Клиенты выбирают по примерам").font(.on(14)).foregroundStyle(T.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 6)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(T.muted)
            }
            .padding(.leading, 12).padding(.trailing, 16).padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.raised))
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

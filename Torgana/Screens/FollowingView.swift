import SwiftUI

// Подписки (/profile/following — renderFollowing сайта): продавцы, на которых вы подписаны (сколько нового у каждого),
// и лента их свежих объявлений. Открыли — новое просмотрено (сервер сам снимает отметки, счётчик в меню обновляем).
struct FollowingView: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @State private var d: FollowingData?
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageCover(title: "Подписки", sub: d.map { sub($0) }, icon: "person.2.fill", tone: .purple)
                if let d {
                    if d.sellers.isEmpty {
                        EmptyState(icon: "person.2", title: "Вы ни на кого не подписаны",
                                   text: "Откройте профиль продавца или магазина и нажмите «Подписаться» — новые объявления придут уведомлением и в подборке на почту.",
                                   button: "Смотреть объявления") { nav.open(path: "/") }
                    } else {
                        sellers(d.sellers)
                        Text("Свежее у продавцов").font(.on(20, .heavy)).foregroundStyle(T.text).padding(.top, 10)
                        if d.items.isEmpty {
                            EmptyState(icon: "square.grid.2x2", title: "Пока нет объявлений", text: "Как только продавцы что-то опубликуют, объявления появятся здесь.")
                        } else {
                            ListingGrid(items: d.items)
                        }
                    }
                } else if let error {
                    LoadFailed(error: error) { await load() }
                } else {
                    SkeletonRows(count: 2, image: 44)
                    SkeletonGrid(count: 4).padding(.top, 10)
                }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .sitePage()
        .refreshable { await load() }
        .task { await load() }
    }

    private func sub(_ d: FollowingData) -> String {
        let n = d.sellers.count
        return n == 0 ? "Продавцы и их новинки" : "\(n) \(Fmt.plural(n, "продавец", "продавца", "продавцов"))"
    }

    private func sellers(_ list: [FollowingData.Seller]) -> some View {
        SettingsGroup {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, x in
                HStack(spacing: 12) {
                    Button { nav.push(.user(x.id)) } label: {
                        HStack(spacing: 12) {
                            Avatar(name: x.name, url: x.avatar, size: 44, style: x.style)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(x.name).font(.on(15.5, .semibold)).foregroundStyle(T.text).lineLimit(1)
                                    if x.shop == true {
                                        Label("Магазин", systemImage: "storefront.fill").labelStyle(TightLabel())
                                            .font(.on(11, .bold)).foregroundStyle(T.onInk)
                                            .padding(.horizontal, 7).frame(height: 20).background(Capsule().fill(T.ink))
                                            .fixedSize()
                                    }
                                }
                                HStack(spacing: 6) {
                                    Text("\(x.active) \(Fmt.plural(x.active, "объявление", "объявления", "объявлений"))")
                                        .font(.on(13)).foregroundStyle(T.muted).lineLimit(1).fixedSize()
                                    if x.fresh > 0 {
                                        Text("\(x.fresh) \(Fmt.plural(x.fresh, "новое", "новых", "новых"))").font(.on(11.5, .bold)).foregroundStyle(.white)
                                            .padding(.horizontal, 7).frame(height: 20).background(Capsule().fill(T.accentFill)).fixedSize()
                                    }
                                }
                            }
                            Spacer(minLength: 4)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Button("Отписаться") { Task { await unfollow(x) } }
                        .font(.on(13.5, .semibold)).foregroundStyle(T.text)
                        .padding(.horizontal, 12).frame(height: 34)
                        .overlay(Capsule().strokeBorder(T.line, lineWidth: 1))
                        .buttonStyle(.plain)
                        .fixedSize()
                }
                .padding(.horizontal, 14).frame(minHeight: 68)
                .overlay(alignment: .bottom) { if i < list.count - 1 { T.line.opacity(0.6).frame(height: 1).padding(.leading, 70) } }
            }
        }
    }

    private func unfollow(_ x: FollowingData.Seller) async {
        guard await app.follow(x.id, false) != nil else { return }
        app.show("Вы отписались")
        await load()
    }

    private func load() async {
        do {
            d = try await API.shared.get("/api/my/following")
            error = nil
            await app.refreshMe()   // «N новых» в меню — просмотрено
        } catch is CancellationError {} catch { if d == nil { self.error = error.userMessage() } }
    }
}

struct FollowingData: Decodable {
    struct Seller: Decodable, Identifiable {
        let id: Int
        let name: String
        let avatar: String?
        var style: PersonStyle? = nil
        let active: Int
        let fresh: Int
        let shop: Bool?
    }
    let sellers: [Seller]
    let items: [ListingCard]
}

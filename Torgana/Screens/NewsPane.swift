import SwiftUI

// 1.3, «Что нового» (сайт 1.112.0, lib/news.js): новости Торганы в колокольчике, капсула «Торгана».
// Владелец 18.12: картинка — на всю ширину карточки, новость без картинки — просто красивый текст, без значков.

struct NewsItem: Codable, Identifiable, Hashable {
    let id: Int
    let title: String
    let body: String?
    let image: String?
    let at: Double
}

struct NewsList: Codable {
    let items: [NewsItem]
    let fresh: Int?
}

/// Лента новостей. Открыли — всё прочитано (точка на капсуле гаснет).
struct NewsPane: View {
    let items: [NewsItem]

    var body: some View {
        if items.isEmpty {
            EmptyState(icon: "sparkles", title: "Новостей пока нет", text: "Здесь появится, что нового на Торгане.")
        } else {
            LazyVStack(spacing: 12) { ForEach(items) { NewsCard(n: $0) } }
        }
    }
}

/// Картинка новости — на всю ширину, 9 : 5.
struct NewsPicture: View {
    let url: URL
    var body: some View {
        Color.clear.aspectRatio(9 / 5, contentMode: .fit)
            .overlay(RemoteImage(url: url, maxPixel: 1200))
            .background(T.surface)
            .clipped()
            .accessibilityHidden(true)
    }
}

private struct NewsCard: View {
    let n: NewsItem
    @State private var open = false

    private var day: String {
        let f = DateFormatter(); f.locale = Locale(identifier: "ru_RU"); f.dateFormat = "d MMMM"
        return f.string(from: Date(timeIntervalSince1970: n.at / 1000))
    }
    private var hasPic: Bool { !(n.image ?? "").isEmpty }
    private var long: Bool { (n.body ?? "").count > 140 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let url = API.shared.media(n.image) {
                NewsPicture(url: url)
            }
            VStack(alignment: .leading, spacing: hasPic ? 6 : 8) {
                Text(day).font(.on(12.5, .semibold)).foregroundStyle(T.muted)
                Text(n.title).font(.on(hasPic ? 19 : 21, hasPic ? .bold : .heavy)).foregroundStyle(T.text)
                    .fixedSize(horizontal: false, vertical: true)
                if let b = n.body, !b.isEmpty {
                    Text(b).font(.on(15)).foregroundStyle(T.text2).lineSpacing(3).lineLimit(open ? nil : 3)
                        .fixedSize(horizontal: false, vertical: true)
                    if long {
                        Button(open ? "Свернуть" : "Подробнее") { withAnimation(.smooth(duration: 0.25)) { open.toggle() } }
                            .font(.on(14.5, .bold)).foregroundStyle(T.accent).buttonStyle(.plain).padding(.top, 2)
                    }
                }
            }
            .padding(.horizontal, hasPic ? 18 : 20).padding(.top, hasPic ? 14 : 20).padding(.bottom, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(T.card)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Color(hex: 0x8A8378).opacity(0.08), radius: 15, y: 10)
        .accessibilityElement(children: .combine)
    }
}

/// Капсулы «Мои | Торгана»: у «Моих» — число непрочитанных, у «Торганы» — точка, пока есть непрочитанные новости.
struct NoticeCaps: View {
    @Binding var news: Bool
    let unread: Int
    let freshNews: Bool

    var body: some View {
        // Мягкий стиль (21.12): вдавленная дорожка, выбранная вкладка — приподнятая светлая капсула, как на главной.
        HStack(spacing: 0) {
            cap("Мои", on: !news) { news = false } badge: {
                if unread > 0 {
                    Text("\(unread)").font(.on(12, .heavy)).foregroundStyle(.white)
                        .padding(.horizontal, 6).frame(minWidth: 20, minHeight: 20)
                        .background(Capsule().fill(T.hot))
                }
            }
            cap("Торгана", on: news) { news = true } badge: {
                if freshNews { Circle().fill(T.brandSmile).frame(width: 8, height: 8) }
            }
        }
        .padding(4)
        .background(Capsule().fill(T.sunken))
    }

    private func cap(_ t: String, on: Bool, _ tap: @escaping () -> Void, @ViewBuilder badge: () -> some View) -> some View {
        Button { Haptic.select(); withAnimation(.smooth(duration: 0.2)) { tap() } } label: {
            HStack(spacing: 7) {
                Text(t).font(.on(14.5, on ? .bold : .semibold)).foregroundStyle(on ? T.text : T.muted)
                badge()
            }
            .frame(maxWidth: .infinity).frame(height: 40)
            .background(Capsule().fill(T.raisedSm).opacity(on ? 1 : 0))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

import SwiftUI

// Фото на весь экран: листание и увеличение двумя пальцами.
struct Gallery: View {
    let photos: [String]
    @Binding var page: Int
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            TabView(selection: $page) {
                ForEach(Array(photos.enumerated()), id: \.offset) { i, p in
                    ZoomImage(url: API.shared.media(p)).tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .always : .never))
            .ignoresSafeArea()
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 44, height: 44).background(Circle().fill(.white.opacity(0.18)))
            }
            .padding(16)
            .accessibilityLabel("Закрыть")
        }
        .statusBarHidden()
    }
}

/// Фото с приближением: щипок (1–4×), двойное касание — 2,5× и обратно; приближенное — двигается пальцем
/// (листание страниц в это время выключено, отпустили — фото не уезжает за край).
struct ZoomImage: View {
    let url: URL?
    @State private var scale: CGFloat = 1
    @State private var last: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var start: CGSize = .zero

    var body: some View {
        GeometryReader { g in
            RemoteImage(url: url, contentMode: .fit, maxPixel: 2400)
                .frame(width: g.size.width, height: g.size.height)
                .scaleEffect(scale)
                .offset(offset)
                .gesture(MagnificationGesture()
                    .onChanged { scale = max(1, min(4, last * $0)) }
                    .onEnded { _ in last = scale; settle(g.size) })
                .simultaneousGesture(DragGesture()
                    .onChanged { v in offset = CGSize(width: start.width + v.translation.width, height: start.height + v.translation.height) }
                    .onEnded { _ in settle(g.size) }, including: scale > 1 ? .all : .none)
                .onTapGesture(count: 2) {
                    Haptic.tap()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        scale = scale > 1 ? 1 : 2.5; last = scale
                        if scale == 1 { offset = .zero; start = .zero }
                    }
                }
        }
    }

    /// Не дать уехать за край: сдвиг — не больше, чем выступает приближенное фото.
    private func settle(_ size: CGSize) {
        let mx = size.width * (scale - 1) / 2, my = size.height * (scale - 1) / 2
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            offset = CGSize(width: min(mx, max(-mx, offset.width)), height: min(my, max(-my, offset.height)))
            if scale <= 1 { offset = .zero }
        }
        start = offset
    }
}

/// Фото на весь экран со своим листанием (из переписки): с какого начать — Start.
struct PhotoViewer: View {
    struct Start: Identifiable { let photos: [String]; let page: Int; var id: Int { page } }
    @State private var page: Int
    private let photos: [String]

    init(start: Start) {
        photos = start.photos
        _page = State(initialValue: start.page)
    }

    var body: some View { Gallery(photos: photos, page: $page) }
}

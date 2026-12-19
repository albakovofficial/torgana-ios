import SwiftUI

// 1.3 (сайт 1.113.0): видео в объявлении — первым слайдом галереи. Владелец 18.12: «авто воспроизведение только когда откроют
// публикацию»: в ленте видео не играет, на странице объявления запускается само — без звука, по кругу, пока видно это видео.
// Кнопки — свои (VideoPlayerView.swift): пауза, перемотка, звук, качество, «на весь экран». Полный экран — тот же плеер,
// а не второй: видео продолжается с того же места.

struct InlineVideo: View {
    let poster: URL?
    /// Видео сейчас на экране (первая страница галереи) — играет; ушли на фото — пауза.
    let active: Bool
    /// Метка «Видео» в углу (у примера объявления на этом месте «Пример»).
    let labeled: Bool
    /// Кнопки плеера видны — страница прячет счётчик «1 из 5», он стоит на месте ползунка.
    @Binding var bar: Bool
    @StateObject private var model: ListingPlayer
    @State private var full = false
    /// Слой слайда показывает видео; пока открыт полный экран — нет (видео показывает его слой).
    @State private var attached = true
    @State private var visible = false
    @Environment(\.scenePhase) private var phase

    init(url: URL, info: VideoInfo?, poster: URL?, active: Bool, labeled: Bool = true, bar: Binding<Bool>) {
        self.poster = poster
        self.active = active
        self.labeled = labeled
        _bar = bar
        _model = StateObject(wrappedValue: ListingPlayer(url: url, info: info))
    }

    var body: some View {
        VideoStage(model: model, poster: poster, attached: attached, labeled: labeled, bar: $bar) {
            attached = false
            full = true
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Видео объявления")
        .onAppear { visible = true; sync() }
        .onDisappear { visible = false; sync() }
        .onChange(of: active) { _, _ in sync() }
        .onChange(of: phase) { _, _ in sync() }
        .onChange(of: full) { _, _ in sync() }
        // Слой слайда возвращаем, когда полный экран уже закрылся: видео не пропадает посреди сворачивания.
        .fullScreenCover(isPresented: $full, onDismiss: { attached = true }) { VideoFullScreen(model: model, poster: poster) }
    }

    /// Играет, только когда объявление открыто, видео на экране (или развёрнуто на весь экран) и приложение активно.
    private func sync() {
        model.setAllowed(phase == .active && (full || (visible && active)))
    }
}

/// Слайд вместо видео — только автору, пока сервер готовит видео (или не смог): видно, что оно не потерялось.
struct VideoNote: View {
    let failed: Bool

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: failed ? "exclamationmark.triangle" : "clock.arrow.circlepath")
                .font(.system(size: 28, weight: .medium)).foregroundStyle(failed ? T.danger : T.accent)
            Text(failed ? "Видео не удалось обработать" : "Видео обрабатывается").font(.on(16, .bold)).foregroundStyle(T.text)
            Text(failed ? "Загрузите его заново в редактировании объявления" : "Появится в объявлении, когда будет готово")
                .font(.on(13.5)).foregroundStyle(T.muted).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 24).padding(.bottom, 44)   // снизу — место под счётчик «1 из 5»
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(T.surface)
        .accessibilityElement(children: .combine)
    }
}

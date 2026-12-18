import SwiftUI
import AVKit

// 1.3 (сайт 1.113.0): видео в объявлении — первым слайдом галереи. Владелец 18.12: «авто воспроизведение только когда откроют
// публикацию»: в ленте видео не играет, на странице объявления запускается само — без звука, по кругу, пока видно это видео.
// Нажатие — на весь экран со звуком и управлением (VideoScreen из переписки).

struct InlineVideo: View {
    let url: URL
    /// Видео сейчас на экране (первая страница галереи) — играет; ушли на фото — пауза.
    let active: Bool
    @State private var player: AVQueuePlayer?
    @State private var looper: AVPlayerLooper?
    @State private var muted = true
    @State private var full = false
    @State private var visible = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ZStack {
            T.surface
            if let player { PlayerLayer(player: player).allowsHitTesting(false) }
        }
        .overlay(alignment: .bottomTrailing) {
            Button { toggleSound() } label: {
                Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 40, height: 40).background(Circle().fill(.black.opacity(0.45)))
            }
            .buttonStyle(.plain)
            .padding(12)
            .accessibilityLabel(muted ? "Включить звук" : "Выключить звук")
        }
        .overlay(alignment: .topLeading) {
            Label("Видео", systemImage: "play.fill").font(.on(12.5, .bold)).foregroundStyle(.white)
                .padding(.horizontal, 10).frame(height: 28).background(Capsule().fill(.black.opacity(0.45))).padding(12)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .onTapGesture { full = true }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Видео объявления")
        .accessibilityHint("Открыть на весь экран")
        .onAppear { visible = true; prepare(); sync() }
        .onDisappear { visible = false; sync() }
        .onChange(of: active) { _, _ in sync() }
        .onChange(of: phase) { _, _ in sync() }
        .onChange(of: full) { _, _ in sync() }
        .fullScreenCover(isPresented: $full) { VideoScreen(url: url) }
    }

    private func prepare() {
        guard player == nil else { return }
        let p = AVQueuePlayer()
        p.isMuted = true
        p.preventsDisplaySleepDuringVideoPlayback = false
        looper = AVPlayerLooper(player: p, templateItem: AVPlayerItem(url: url))
        player = p
    }

    /// Играет, только когда объявление открыто, видео на экране, приложение активно и не открыт полноэкранный просмотр.
    private func sync() {
        guard let player else { return }
        if visible && active && phase == .active && !full {
            if muted { try? AVAudioSession.sharedInstance().setCategory(.ambient) }   // без звука — не прерывать музыку
            player.play()
        } else {
            player.pause()
        }
    }

    private func toggleSound() {
        Haptic.select()
        muted.toggle()
        if !muted { try? AVAudioSession.sharedInstance().setCategory(.playback) }
        player?.isMuted = muted
        if !muted { player?.play() }
    }
}

/// Слой AVPlayer: видео целиком (вертикальное — с полями), без системных кнопок.
private struct PlayerLayer: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerView {
        let v = PlayerView()
        v.playerLayer.player = player
        v.playerLayer.videoGravity = .resizeAspect
        return v
    }

    func updateUIView(_ v: PlayerView, context: Context) {
        if v.playerLayer.player !== player { v.playerLayer.player = player }
    }

    final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}

import SwiftUI
import AVFoundation
import Combine

// Плеер видео объявления (задача владельца: «видео должно включаться, выбор качества и „авто“, ползунок перемотки,
// сначала внутри публикации, по кнопке со стрелками — на весь экран»). Один AVPlayer на слое AVPlayerLayer со своими
// кнопками: на слайде объявления и на весь экран — один и тот же вид (VideoStage) и один и тот же плеер, поэтому при
// разворачивании видео не начинается заново и не теряет место. Системного плеера с «Поделиться» и «картинкой в
// картинке» здесь нет — сохранить файл из приложения нечем.

/// Видео с кнопками: один и тот же вид на слайде объявления и на весь экран.
/// Нажатие на видео — показать или спрятать кнопки; пока играет, они сами прячутся через три секунды.
/// Расклад (ничего не соприкасается и на экране 320 pt, слайд 284×213): сверху справа — звук, качество, «на весь
/// экран» (по 44 pt, между ними 8); в центре — пауза; снизу — время и ползунок. Счётчик «1 из 5» страница
/// объявления на это время прячет (bar): он стоит там же, где ползунок.
struct VideoStage: View {
    @ObservedObject var model: ListingPlayer
    let poster: URL?
    /// На весь экран: чёрный фон и «свернуть» вместо «развернуть».
    var expanded = false
    /// Слой показывает видео. На слайде — нет, пока открыт полный экран: там видео показывает его слой.
    var attached = true
    /// Метка «Видео» в углу слайда.
    var labeled = false
    /// Кнопки видны — сообщаем странице объявления.
    var bar: Binding<Bool>? = nil
    /// Развернуть (на слайде) или свернуть (на весь экран).
    let toggleFull: () -> Void

    @State private var shown = true
    @State private var dragging = false
    /// Любое нажатие на кнопку отодвигает автоскрытие.
    @State private var wake = 0
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    /// С VoiceOver кнопки не прячем: спрятанное ему не найти.
    private var visible: Bool { shown || voiceOver }

    var body: some View {
        ZStack {
            expanded ? Color.black : T.surface
            PlayerLayer(player: attached ? model.player : nil).allowsHitTesting(false)
            if !model.started || !attached {
                RemoteImage(url: poster, contentMode: .fit, maxPixel: 1200).allowsHitTesting(false).accessibilityHidden(true)
            }
            if !model.failed {
                controls
                    .opacity(visible ? 1 : 0)
                    .allowsHitTesting(visible)
                    .accessibilityHidden(!visible)
            }
            if model.failed { failure } else if model.waiting && model.playing && attached { spinner }
        }
        .overlay(alignment: .topLeading) {
            if labeled {
                Label("Видео", systemImage: "play.fill").font(.on(12.5, .bold)).foregroundStyle(.white)
                    .padding(.horizontal, 10).frame(height: 28).background(Capsule().fill(.black.opacity(0.45))).padding(12)
                    .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .topTrailing) {
            // Видео не открылось: из кнопок остаётся только выход из полного экрана.
            if model.failed && expanded { fullButton.padding(.horizontal, 10).padding(.top, 8) }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)   // крупнее подписи времени и метка налезли бы на кнопки
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.easeOut(duration: 0.2)) { shown.toggle() }
            wake += 1
        }
        .onChange(of: visible && !model.failed, initial: true) { _, on in bar?.wrappedValue = on }
        .task(id: HideKey(wake: wake, shown: shown, dragging: dragging, playing: model.playing, waiting: model.waiting)) {
            guard shown, !dragging, model.playing, !model.waiting else { return }
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) { shown = false }
        }
    }

    /// От чего зависит автоскрытие: изменилось что-то из этого — три секунды считаются заново.
    private struct HideKey: Hashable { let wake: Int; let shown, dragging, playing, waiting: Bool }

    private var controls: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Button { model.toggleSound(); wake += 1 } label: { icon(model.muted ? "speaker.slash.fill" : "speaker.wave.2.fill") }
                    .buttonStyle(.plain)
                    .accessibilityLabel(model.muted ? "Включить звук" : "Выключить звук")
                if model.qualities.count > 1 { qualityMenu }
                fullButton
            }
            Spacer(minLength: 8)
            VideoScrubber(clock: model.clock, dragging: $dragging) { t, done in model.scrub(to: t, done: done) }
        }
        .padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 6)
        .background(   // затемнение сверху и снизу — белые кнопки читаются на светлом видео
            LinearGradient(stops: [.init(color: .black.opacity(0.45), location: 0), .init(color: .black.opacity(0.08), location: 0.34),
                                   .init(color: .black.opacity(0.08), location: 0.62), .init(color: .black.opacity(0.55), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
        )
        .overlay {
            // Пока видео грузится, на этом месте крутилка.
            if !(model.waiting && model.playing) {
                Button { model.togglePlay(); wake += 1 } label: {
                    Image(systemName: model.paused ? "play.fill" : "pause.fill")
                        .font(.system(size: 24, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 60, height: 60).background(Circle().fill(.black.opacity(0.45)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(model.paused ? "Воспроизвести" : "Пауза")
            }
        }
    }

    private var fullButton: some View {
        Button { toggleFull() } label: { icon(expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") }
            .buttonStyle(.plain)
            .accessibilityLabel(expanded ? "Свернуть" : "На весь экран")
    }

    /// «Авто» и качества от лучшего к худшему; галочка — у выбранного.
    private var qualityMenu: some View {
        Menu {
            Button { model.setQuality(nil); wake += 1 } label: { choice(autoText, on: model.quality == nil) }
            ForEach(Array(model.qualities.reversed()), id: \.height) { q in
                Button { model.setQuality(q.height); wake += 1 } label: { choice("\(q.height)p", on: model.quality == q.height) }
            }
        } label: {
            icon("gearshape.fill")
        }
        .menuOrder(.fixed)
        .accessibilityLabel("Качество видео")
        .accessibilityValue(model.quality.map { "\($0)p" } ?? autoText)
    }

    /// В «Авто» показываем, что идёт на деле: «Авто · 720p».
    private var autoText: String {
        if model.quality == nil, let now = model.actual { return "Авто · \(now)p" }
        return "Авто"
    }

    @ViewBuilder private func choice(_ text: String, on: Bool) -> some View {
        if on { Label(text, systemImage: "checkmark") } else { Text(text) }
    }

    /// Круглая кнопка: видимый круг 38, место под палец — 44.
    private func icon(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
            .frame(width: 38, height: 38).background(Circle().fill(.black.opacity(0.45)))
            .frame(width: 44, height: 44).contentShape(Rectangle())
    }

    private var spinner: some View {
        ProgressView().tint(.white)
            .frame(width: 60, height: 60).background(Circle().fill(.black.opacity(0.45)))
            .allowsHitTesting(false)
            .accessibilityLabel("Видео загружается")
    }

    private var failure: some View {
        VStack(spacing: 10) {
            Text("Видео не открывается").font(.on(15, .bold)).foregroundStyle(.white)
            Button { model.retry() } label: {
                Text("Повторить").font(.on(14.5, .semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 18).frame(minHeight: 44).background(Capsule().fill(.white.opacity(0.22)))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20).padding(.vertical, 16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.black.opacity(0.55)))
        .padding(.horizontal, 16)
    }
}

/// Ползунок перемотки со временем по краям. Пока тянут — показывает место под пальцем, а не ход видео.
private struct VideoScrubber: View {
    @ObservedObject var clock: VideoClock
    @Binding var dragging: Bool
    /// Куда перемотать (секунды) и отпустили ли палец.
    let seek: (Double, Bool) -> Void

    /// Доля 0…1 под пальцем, пока тянут.
    @State private var drag: Double?
    /// Палец на ползунке; сбрасывается само, даже если жест прервала система.
    @GestureState private var touching = false
    private let knob: CGFloat = 16

    private var part: Double {
        if let drag { return drag }
        return clock.duration > 0 ? min(1, max(0, clock.time / clock.duration)) : 0
    }

    var body: some View {
        HStack(spacing: 8) {
            stamp(part * clock.duration)
            GeometryReader { g in
                let run = max(1, g.size.width - knob)
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.35)).frame(height: 4)
                    Capsule().fill(.white).frame(width: knob / 2 + run * part, height: 4)
                    Circle().fill(.white).frame(width: knob, height: knob).offset(x: run * part)
                        .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .updating($touching) { _, on, _ in on = true }
                    .onChanged { v in
                        let p = min(1, max(0, (v.location.x - knob / 2) / run))
                        drag = p
                        dragging = true
                        seek(p * clock.duration, false)
                    })
            }
            .frame(height: 44)
            stamp(clock.duration)
        }
        .padding(.horizontal, 6)
        .onChange(of: touching) { _, on in
            guard !on else { return }
            if let p = drag { seek(p * clock.duration, true) }
            drag = nil
            dragging = false
        }
        // VoiceOver: один элемент «Перемотка», смахивание вверх и вниз — на десятую часть видео.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Перемотка")
        .accessibilityValue("\(Fmt.duration(part * clock.duration)) из \(Fmt.duration(clock.duration))")
        .accessibilityAdjustableAction { direction in
            let step = max(1, clock.duration / 10)
            switch direction {
            case .increment: seek(clock.time + step, true)
            case .decrement: seek(clock.time - step, true)
            @unknown default: break
            }
        }
    }

    private func stamp(_ seconds: Double) -> some View {
        Text(Fmt.duration(seconds)).font(.on(12.5, .semibold)).monospacedDigit().foregroundStyle(.white).lineLimit(1).fixedSize()
    }
}

/// Видео на весь экран: тот же плеер и те же кнопки, что на слайде, — воспроизведение не прерывается.
struct VideoFullScreen: View {
    @ObservedObject var model: ListingPlayer
    let poster: URL?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VideoStage(model: model, poster: poster, expanded: true) { dismiss() }
        }
        .statusBarHidden()
        .onAppear { model.setExpanded(true) }
        .onDisappear { model.setExpanded(false) }
    }
}

/// Слой AVPlayer: видео целиком (вертикальное — с полями), без системных кнопок. player == nil — слой отцеплен.
struct PlayerLayer: UIViewRepresentable {
    let player: AVPlayer?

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

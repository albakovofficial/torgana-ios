import AVFoundation
import Combine
import SwiftUI

// Плеер видео объявления: воспроизведение, перемотка, качество. Вид — VideoPlayerView.swift.

/// Время и длительность — отдельно от остального состояния: меняются несколько раз в секунду, а перерисовывать
/// из-за них нужно только ползунок.
@MainActor
final class VideoClock: ObservableObject {
    @Published var time: Double = 0
    @Published var duration: Double = 0
}

@MainActor
final class ListingPlayer: ObservableObject {
    let url: URL
    /// Качества по возрастанию. Пусто — обычный файл (сервер без перекодирования): выбора качества нет.
    let qualities: [VideoQuality]
    let player: AVPlayer
    let clock: VideoClock

    /// Видео не открылось — показываем «Повторить».
    @Published private(set) var failed = false
    /// Ещё грузится или ждёт данных — крутилка.
    @Published private(set) var waiting = true
    /// Кадры пошли — обложку можно убрать.
    @Published private(set) var started = false
    /// Человек сам поставил на паузу (иначе видео играет, когда его видно).
    @Published private(set) var paused = false
    @Published private(set) var muted = true
    /// Видео на экране, и приложение активно — играть можно (решает слайд объявления).
    @Published private(set) var allowed = false
    /// Выбранное качество (меньшая сторона кадра); nil — «Авто»: плеер сам выбирает по скорости связи.
    @Published private(set) var quality: Int?
    /// Какое качество идёт сейчас — подпись «Авто · 720p».
    @Published private(set) var actual: Int?

    /// Размер кадра старшего качества — по нему считаем потолок для выбранного.
    private let frame: CGSize
    /// Перемотки, которые плеер ещё не закончил: пока они есть, время берём своё, а не плеера (иначе ползунок дёргается назад).
    private var seeks = 0
    /// Куда перемотать следом: пока тянут ползунок, новую перемотку начинаем после прежней, а не на каждое движение пальца.
    private var chase: Double?
    private var bag: Set<AnyCancellable> = []

    init(url: URL, info: VideoInfo?) {
        self.url = url
        qualities = url.pathExtension.lowercased() == "m3u8" ? (info?.qualities ?? []).sorted { $0.height < $1.height } : []
        frame = CGSize(width: info?.width ?? 0, height: info?.height ?? 0)
        player = AVPlayer()
        clock = VideoClock()
        clock.duration = info?.duration ?? 0
        player.isMuted = true
        player.actionAtItemEnd = .none   // в конце не останавливаться: вернём в начало сами (ended)
        player.preventsDisplaySleepDuringVideoPlayback = false   // немое видео по кругу экран не держит
        load()
        // По кругу: дошло до конца — с начала.
        NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] note in self?.ended(note.object as? AVPlayerItem) }
            .store(in: &bag)
        // Состояние плеера читаем по таймеру на главном потоке: время, «грузится», ошибка, размер кадра.
        Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &bag)
    }

    /// Сейчас звучит видео со звуком (держим .playback) — при паузе или уходе отдаём звук обратно.
    private var soundOn = false

    /// Играет ли сейчас (по замыслу): видно, не на паузе и открылось.
    var playing: Bool { allowed && !paused && !failed }

    private func load() {
        player.replaceCurrentItem(with: AVPlayerItem(url: url))
        applyQuality()
    }

    /// Играет, только когда объявление открыто, видео на экране и приложение активно.
    func setAllowed(_ on: Bool) {
        if allowed != on { allowed = on }
        apply()
    }

    private func apply() {
        let session = AVAudioSession.sharedInstance()
        if playing {
            // Без звука — .ambient (музыка не прерывается), со звуком — .playback (звучит и при беззвучном режиме).
            try? session.setCategory(muted ? .ambient : .playback)
            player.play()
            if !muted { soundOn = true }
        } else {
            player.pause()
            // Звук был включён, а видео ушло с экрана или встало на паузу — отдать звук обратно: музыка, которую
            // слушал человек, продолжится сама (иначе приложение так и держало .playback).
            if soundOn {
                soundOn = false
                try? session.setCategory(.ambient)
                try? session.setActive(false, options: .notifyOthersOnDeactivation)
            }
        }
    }

    func togglePlay() {
        Haptic.tap()
        paused.toggle()
        apply()
    }

    func toggleSound() {
        Haptic.select()
        muted.toggle()
        player.isMuted = muted
        apply()
    }

    /// На весь экран смотрят намеренно — экран не гаснет, как в обычном плеере.
    func setExpanded(_ on: Bool) { player.preventsDisplaySleepDuringVideoPlayback = on }

    func retry() {
        Haptic.tap()
        failed = false
        waiting = true
        seeks = 0
        chase = nil
        let at = clock.time
        load()
        if at > 1 { seek(to: at, exact: true) }
        apply()
    }

    // MARK: перемотка

    /// Пока тянут ползунок — перематываем с допуском (быстро) и не чаще, чем плеер успевает; отпустили — точно.
    func scrub(to seconds: Double, done: Bool) {
        if done {
            chase = nil
            seek(to: seconds, exact: true)
        } else if seeks == 0 {
            seek(to: seconds, exact: false)
        } else {
            chase = seconds
            clock.time = clamp(seconds)
        }
    }

    private func clamp(_ seconds: Double) -> Double {
        // Чуть не до самого конца: иначе видео тут же перескочит в начало.
        min(max(0, seconds), max(0, clock.duration - 0.2))
    }

    private func seek(to seconds: Double, exact: Bool) {
        let t = clamp(seconds)
        clock.time = t
        seeks += 1
        let gap = CMTime(seconds: exact ? 0 : 0.5, preferredTimescale: 600)
        player.seek(to: CMTime(seconds: t, preferredTimescale: 600), toleranceBefore: gap, toleranceAfter: gap) { [weak self] _ in
            Task { @MainActor [weak self] in self?.seekDone() }
        }
    }

    private func seekDone() {
        seeks = max(0, seeks - 1)
        if seeks == 0, let next = chase {
            chase = nil
            seek(to: next, exact: false)
        }
    }

    private func ended(_ item: AVPlayerItem?) {
        guard let item, item === player.currentItem else { return }
        player.seek(to: .zero)
        clock.time = 0
    }

    // MARK: качество

    func setQuality(_ side: Int?) {
        Haptic.select()
        quality = side
        applyQuality()
    }

    /// «Авто» — без ограничений: плеер сам берёт качество по скорости связи. Выбранное — потолком по размеру кадра
    /// и по потоку: плеер не поднимется выше, и видео при этом не загружается заново.
    private func applyQuality() {
        guard let item = player.currentItem else { return }
        guard let side = quality, let q = qualities.first(where: { $0.height == side }) else {
            item.preferredPeakBitRate = 0
            item.preferredMaximumResolution = .zero
            return
        }
        item.preferredMaximumResolution = Self.cap(q.height, frame: frame)
        item.preferredPeakBitRate = q.bitrate.map { Double($0) * 1.1 } ?? 0
    }

    /// Потолок размера кадра для качества. side — меньшая сторона (у вертикального видео это ширина), вторая — по
    /// пропорциям кадра; небольшой запас — на округление размеров при кодировании. Пропорции неизвестны — потолок
    /// с запасом, выбор тогда держится на потоке.
    nonisolated static func cap(_ side: Int, frame: CGSize) -> CGSize {
        let s = CGFloat(side)
        let small = min(frame.width, frame.height)
        guard small > 0 else { return CGSize(width: s * 3, height: s * 3) }
        let k = s / small
        return CGSize(width: (frame.width * k).rounded(.up) + 8, height: (frame.height * k).rounded(.up) + 8)
    }

    /// Какое качество из списка идёт на деле — по размеру кадра, который показывает плеер.
    nonisolated static func nearest(_ size: CGSize, in list: [VideoQuality]) -> Int? {
        let side = Int(min(size.width, size.height).rounded())
        guard side > 0 else { return nil }
        return list.min { abs($0.height - side) < abs($1.height - side) }?.height
    }

    // MARK: состояние

    private func refresh() {
        guard let item = player.currentItem else { return }
        if item.status == .failed {
            if !failed {
                failed = true
                waiting = false
                player.pause()
            }
            return
        }
        let d = item.duration.seconds
        if d.isFinite, d > 0, abs(d - clock.duration) > 0.05 { clock.duration = d }
        let t = player.currentTime().seconds
        if seeks == 0, t.isFinite, abs(t - clock.time) > 0.05 { clock.time = max(0, t) }
        if !started, item.status == .readyToPlay, t.isFinite, t > 0.05 { started = true }
        let wait = item.status != .readyToPlay || player.timeControlStatus == .waitingToPlayAtSpecifiedRate
        if wait != waiting { waiting = wait }
        let now = qualities.isEmpty ? nil : Self.nearest(item.presentationSize, in: qualities)
        if now != actual { actual = now }
    }
}

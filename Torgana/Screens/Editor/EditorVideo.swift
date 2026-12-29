import SwiftUI
import PhotosUI
import AVFoundation

// 1.3 (сайт 1.113.0): видео в объявлении из приложения — одно, до минуты и 100 МБ (как на сайте).
// Загрузка — та же, что в переписке (Uploader.video: POST /api/videos и части по 8 МБ). На странице объявления видео
// идёт первым слайдом и играет само без звука (ListingVideo.swift). Длиннее минуты — окно обрезки (VideoTrim.swift);
// тяжелее 100 МБ — сжимаем до Full HD сами.

struct EditorVideo: Equatable {
    var poster: UIImage?
    var url: URL?
    var file: String?
    var progress: Double = 0
    var failed = false
    var seconds: Double?
    /// Правка объявления: видео уже на сервере, но он его ещё готовит ("processing") или не смог ("failed") —
    /// адреса и файла нет, показываем это словами. Само поле video при этом не шлём, пока видео не заменят или не уберут.
    var server: String?
    /// Только что выбранное: копия ролика на iPhone, пока видео в форме (можно обрезать ещё раз), его длина и выбранный кусок.
    var source: URL?
    var total = 0.0
    var range: VideoRange?
    /// Ролик длиннее минуты: ждём, какой кусок выберут.
    var choosing = false
    /// Вырезаем кусок — загрузка ещё не началась.
    var cutting = false
}

extension EditorModel {
    static let videoMaxSeconds = 60.0

    func addVideo(_ item: PhotosPickerItem) {
        videoTask?.cancel()
        videoTouched = true
        video = EditorVideo()
        videoTask = Task { [weak self] in
            guard let movie = try? await item.loadTransferable(type: Movie.self) else {
                guard let self, !Task.isCancelled else { return }
                self.video = nil
                AppState.shared.show("Не удалось открыть видео", bad: true)
                return
            }
            let total = (try? await AVURLAsset(url: movie.url).load(.duration).seconds) ?? 0
            guard let self, !Task.isCancelled else { try? FileManager.default.removeItem(at: movie.url); return }
            self.picked(movie.url, total: total)
        }
    }

    /// Ролик выбран: длинный — сначала обрезка, короткий — сразу загружаем.
    func picked(_ url: URL, total: Double) {
        if total > Self.videoMaxSeconds + 1 {
            video = EditorVideo(source: url, total: total, choosing: true)
            trim = TrimAsk(url: url, total: total)
        } else { sendVideo(url, total: total, range: nil) }
    }

    /// «Обрезать» у готового видео.
    func trimAgain() {
        guard let v = video, let url = v.source else { return }
        trim = TrimAsk(url: url, total: v.total, range: v.range)
    }

    /// Окно обрезки закрыли, ничего не выбрав: нового видео нет.
    func trimClosed() { if video?.choosing == true { video = nil } }

    func sendVideo(_ url: URL, total: Double, range: VideoRange?) {
        videoTask?.cancel()
        videoTouched = true
        let heavy = VideoCut.size(url) > VideoCut.maxBytes
        video = EditorVideo(seconds: range?.length ?? total, source: url, total: total, range: range, cutting: range != nil || heavy)
        videoTask = Task { [weak self] in
            let poster = await VideoFrame.poster(url, at: (range?.from ?? 0) + 0.1)
            guard let self, !Task.isCancelled else { return }
            self.video?.poster = poster
            var file = url
            defer { if file != url { try? FileManager.default.removeItem(at: file) } }
            do {
                if range != nil || heavy {
                    file = try await VideoCut.export(url, range ?? VideoRange(from: 0, to: total), total: total)
                    try Task.checkCancellation()
                    self.video?.cutting = false
                }
                let name = try await Uploader.video(file) { p in
                    Task { @MainActor [weak self] in if self?.video?.source == url, self?.video?.range == range, self?.video?.file == nil { self?.video?.progress = p } }
                }
                try Task.checkCancellation()
                self.video?.file = name
                self.video?.progress = 1
                Haptic.tap()
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                self.video?.failed = true
                AppState.shared.fail(error, "Видео не загрузилось")
            }
        }
    }

    /// Правка объявления: видео уже на сервере — показать его обложку. У обработанного видео адрес — плейлист HLS
    /// (кадр из него AVAssetImageGenerator не достаёт), обложку отдаёт сервер (videoInfo.poster); у необработанного
    /// файла — кадр из него, как раньше.
    func loadVideo(_ path: String?, info: VideoInfo?) {
        guard let path, let url = API.shared.media(path) else {
            // Адреса нет: сервер ещё готовит видео или не смог — показываем это, а не «Добавить видео».
            if let state = info?.state, state == "processing" || state == "failed" {
                video = EditorVideo(progress: 1, seconds: info?.duration, server: state)
            }
            return
        }
        video = EditorVideo(url: url, file: (path as NSString).lastPathComponent, progress: 1, seconds: info?.duration)
        let cover = API.shared.media(info?.poster)
        Task { [weak self] in
            let poster: UIImage?
            if let cover { poster = await ImageCache.shared.load(cover, px: 600) } else { poster = await VideoFrame.poster(url) }
            if self?.video?.url == url { self?.video?.poster = poster }
        }
    }

    func removeVideo() {
        videoTask?.cancel()
        videoTouched = true
        video = nil
    }
}

/// Блок «Видео» на шаге фото: добавить, ход загрузки, убрать.
struct EditorVideoBox: View {
    @ObservedObject var m: EditorModel
    @State private var item: PhotosPickerItem?

    var body: some View {
        HStack(spacing: 12) {
            if let v = m.video {
                ZStack {
                    if let img = v.poster { Image(uiImage: img).resizable().scaledToFill() } else { T.surface }
                    if let state = v.server {
                        Image(systemName: state == "failed" ? "exclamationmark.triangle.fill" : "clock.fill").foregroundStyle(.white)
                            .frame(maxWidth: .infinity, maxHeight: .infinity).background(state == "failed" ? T.danger.opacity(0.6) : Color.black.opacity(0.35))
                    } else if v.file == nil && !v.failed {
                        ProgressView(value: max(0.02, v.progress)).progressViewStyle(.circular).tint(.white)
                            .frame(maxWidth: .infinity, maxHeight: .infinity).background(.black.opacity(0.35))
                    } else if v.failed {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.white)
                            .frame(maxWidth: .infinity, maxHeight: .infinity).background(T.danger.opacity(0.6))
                    } else {
                        Image(systemName: "play.fill").font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 32, height: 32).background(Circle().fill(.black.opacity(0.45)))
                    }
                }
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Видео").font(.on(15.5, .bold)).foregroundStyle(T.text)
                    Text(status(v)).font(.on(13)).foregroundStyle(v.failed || v.server == "failed" ? T.danger : T.muted)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 20) {
                    if v.source != nil, v.file != nil || v.failed, v.total > 2 {
                        Button("Обрезать") { m.trimAgain() }.font(.on(14.5, .semibold)).buttonStyle(QuietStyle()).foregroundStyle(T.accent)
                    }
                    Button("Убрать", role: .destructive) { m.removeVideo() }
                        .font(.on(14.5, .semibold)).buttonStyle(QuietStyle()).foregroundStyle(T.danger)
                }
            } else {
                PhotosPicker(selection: $item, matching: .videos) {
                    HStack(spacing: 12) {
                        Image(systemName: "video.fill").font(.system(size: 18, weight: .semibold)).foregroundStyle(T.accent)
                            .frame(width: 44, height: 44).background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(T.accentSoft))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Добавить видео").font(.on(15.5, .bold)).foregroundStyle(T.text)
                            Text("До минуты. Длинное можно обрезать здесь").font(.on(13)).foregroundStyle(T.muted)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "plus").font(.system(size: 16, weight: .semibold)).foregroundStyle(T.faint)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.raised))
        .onChange(of: item) { _, it in
            guard let it else { return }
            m.addVideo(it)
            item = nil
        }
        .sheet(item: $m.trim, onDismiss: { m.trimClosed() }) { ask in
            VideoTrim(ask: ask, longest: EditorModel.videoMaxSeconds) { m.sendVideo(ask.url, total: ask.total, range: $0) }
        }
    }

    private func status(_ v: EditorVideo) -> String {
        if v.server == "processing" { return "Обрабатывается — скоро появится" }
        if v.server == "failed" { return "Не обработалось — загрузите заново" }
        if v.failed { return "Не загрузилось — выберите заново" }
        if v.cutting { return "Готовим видео…" }
        if v.file == nil { return "Загружается · \(Int(v.progress * 100))%" }
        if let s = v.seconds { return "Готово · \(Fmt.duration(s))" }
        return "Готово"
    }
}

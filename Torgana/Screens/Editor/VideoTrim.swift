import AVFoundation
import SwiftUI

// Обрезка видео в подаче (на сайте — video-trim.js, окно такое же): просмотр, полоса с кадрами, две ручки, не больше минуты.
// Режет сам iPhone (VideoCut) — на сервер уходит только выбранный кусок.

/// Какой кусок оставить, секунды.
struct VideoRange: Equatable {
    enum Edge { case from, to }
    static let shortest = 1.0

    var from: Double
    var to: Double
    var length: Double { to - from }

    /// Край двигаем, а второй — вслед, если кусок вышел короче секунды или длиннее минуты.
    func moved(_ edge: Edge, to t: Double, total: Double, longest: Double) -> VideoRange {
        let least = min(Self.shortest, total)
        switch edge {
        case .from:
            let a = min(max(0, t), total - least)
            return VideoRange(from: a, to: min(max(to, a + least), min(total, a + longest)))
        case .to:
            let b = min(max(least, t), total)
            return VideoRange(from: min(max(from, max(0, b - longest)), b - least), to: b)
        }
    }
    /// Весь кусок — по полосе, длина та же.
    func shifted(to t: Double, total: Double) -> VideoRange {
        let a = min(max(0, t), max(0, total - length))
        return VideoRange(from: a, to: a + length)
    }
}

enum VideoCut {
    static let maxBytes = 100 * 1024 * 1024

    /// Кусок — в новый файл. Влезает в 100 МБ — без пережатия, качество прежнее; тяжелее (4K) — Full HD.
    static func export(_ url: URL, _ range: VideoRange, total: Double) async throws -> URL {
        let fits = Double(size(url)) * range.length / max(total, 1) < Double(maxBytes) * 0.95
        for preset in (fits ? [AVAssetExportPresetPassthrough] : []) + [AVAssetExportPresetHEVC1920x1080, AVAssetExportPreset1280x720] {
            guard let job = AVAssetExportSession(asset: AVURLAsset(url: url), presetName: preset) else { continue }
            let out = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mov")
            job.outputURL = out
            job.outputFileType = .mov
            job.timeRange = CMTimeRange(start: CMTime(seconds: range.from, preferredTimescale: 600), duration: CMTime(seconds: range.length, preferredTimescale: 600))
            await job.export()
            if job.status == .completed, size(out) <= maxBytes, !Task.isCancelled { return out }
            try? FileManager.default.removeItem(at: out)
            try Task.checkCancellation()
        }
        throw APIError(status: 0, message: "Не удалось обрезать видео — выберите другое")
    }

    static func size(_ url: URL) -> Int { (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0 }

    /// Кадры на полосу, слева направо.
    static func frames(_ url: URL, total: Double, count: Int) async -> [UIImage] {
        let gen = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 220, height: 220)
        var out: [UIImage] = []
        for i in 0..<count {
            let at = CMTime(seconds: total * (Double(i) + 0.5) / Double(count), preferredTimescale: 600)
            if let cg = try? await gen.image(at: at).image { out.append(UIImage(cgImage: cg)) }
        }
        return out
    }
}

/// Что обрезаем: range — уже выбранный кусок («Обрезать» ещё раз).
struct TrimAsk: Identifiable {
    let id = UUID()
    let url: URL
    let total: Double
    var range: VideoRange?
}

struct VideoTrim: View {
    let ask: TrimAsk
    let longest: Double
    let done: (VideoRange) -> Void

    private enum Grab { case edge(VideoRange.Edge, Double), whole(Double) }
    private static let count = 9
    private static let grip: CGFloat = 14

    @Environment(\.dismiss) private var dismiss
    @State private var range: VideoRange
    @State private var frames: [UIImage] = []
    @State private var player: AVPlayer
    @State private var playing = false
    @State private var now = 0.0
    @State private var grab: Grab?

    init(ask: TrimAsk, longest: Double, done: @escaping (VideoRange) -> Void) {
        self.ask = ask
        self.longest = longest
        self.done = done
        _range = State(initialValue: ask.range ?? VideoRange(from: 0, to: min(ask.total, longest)))
        _player = State(initialValue: AVPlayer(url: ask.url))
    }

    var body: some View {
        VStack(spacing: 0) {
            SoftSheetHeader(title: "Обрезать видео", left: ("Отмена", { dismiss() }), right: ("Готово", { done(range); dismiss() }))
            VStack(spacing: 18) {
                Text("Оставьте лучшее, до минуты. Двигайте края полосы.")
                    .font(.on(14.5)).foregroundStyle(T.muted).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                stage
                strip
                HStack(spacing: 8) {
                    stepper(.from, range.from, "Начало")
                    Text("\(Int(range.length.rounded())) сек").font(.on(16, .bold)).monospacedDigit().foregroundStyle(T.accent).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                    stepper(.to, range.to, "Конец")
                }
            }
            .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 16)
        }
        .background(T.bg)
        .presentationDragIndicator(.visible).presentationCornerRadius(30)
        .task { frames = await VideoCut.frames(ask.url, total: ask.total, count: Self.count) }
        .task {
            await seek(range.from)
            // Метка просмотра; дошли до конца куска — снова с начала.
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(40))
                now = player.currentTime().seconds
                if playing, now >= range.to - 0.03 { await seek(range.from); player.play() }
            }
        }
        .onDisappear { player.pause() }
    }

    private var stage: some View {
        PlayerLayer(player: player)
            .frame(maxWidth: .infinity, minHeight: 200, maxHeight: .infinity)
            .background(Color(hex: 0x0E0E0E))
            .overlay {
                if !playing {
                    Image(systemName: "play.fill").font(.system(size: 22, weight: .bold)).foregroundStyle(Color(hex: 0x15171C))
                        .frame(width: 60, height: 60).background(Circle().fill(.white.opacity(0.92)))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .contentShape(Rectangle())
            .onTapGesture { toggle() }
            .accessibilityElement().accessibilityLabel(playing ? "Пауза" : "Смотреть выбранное").accessibilityAddTraits(.isButton).accessibilityAction { toggle() }
    }

    // MARK: полоса

    private var strip: some View {
        GeometryReader { g in
            let w = g.size.width, a = w * range.from / ask.total, b = w * range.to / ask.total
            ZStack(alignment: .leading) {
                HStack(spacing: 0) {
                    ForEach(0..<Self.count, id: \.self) { i in
                        Color.clear.overlay { if i < frames.count { Image(uiImage: frames[i]).resizable().scaledToFill() } else { T.surface } }.clipped()
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                T.bg.opacity(0.72).frame(width: max(0, a))
                T.bg.opacity(0.72).frame(width: max(0, w - b)).offset(x: b)
                Rectangle().strokeBorder(T.accentFill, lineWidth: 3).frame(width: max(0, b - a) + 6, height: g.size.height + 6).offset(x: a - 3)
                Capsule().fill(.white).shadow(color: .black.opacity(0.4), radius: 1)
                    .frame(width: 3, height: g.size.height).offset(x: min(max(a, w * now / ask.total), b) - 1.5)
                gripView(.from).frame(height: g.size.height + 6).offset(x: a - Self.grip)
                gripView(.to).frame(height: g.size.height + 6).offset(x: b)
            }
            .frame(width: w, height: g.size.height)
            .contentShape(Rectangle().inset(by: -Self.grip))
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag($0, w) }.onEnded { _ in grab = nil })
        }
        .frame(height: 60).padding(.horizontal, Self.grip).padding(.vertical, 3)
    }

    private func gripView(_ edge: VideoRange.Edge) -> some View {
        let left = edge == .from
        return UnevenRoundedRectangle(topLeadingRadius: left ? 12 : 0, bottomLeadingRadius: left ? 12 : 0, bottomTrailingRadius: left ? 0 : 12, topTrailingRadius: left ? 0 : 12, style: .continuous)
            .fill(T.accentFill).frame(width: Self.grip)
            .overlay { Capsule().fill(.white).frame(width: 3, height: 20) }
            .accessibilityElement().accessibilityLabel(left ? "Начало" : "Конец").accessibilityValue(Fmt.duration(left ? range.from : range.to))
            .accessibilityAdjustableAction { nudge(edge, $0 == .increment ? 1 : -1) }
    }

    /// Взяли край — двигаем его; взяли середину — весь кусок; мимо — ближний край прыгает под палец.
    private func drag(_ v: DragGesture.Value, _ w: CGFloat) {
        func at(_ x: CGFloat) -> Double { Double(x / w) * ask.total }
        let held = grab ?? take(at(v.startLocation.x), near: at(26))
        if grab == nil { grab = held; Haptic.select() }
        let t = at(v.location.x)
        switch held {
        case .edge(let e, let off): set(range.moved(e, to: t - off, total: ask.total, longest: longest), show: e)
        case .whole(let off): set(range.shifted(to: t - off, total: ask.total), show: .from)
        }
    }
    private func take(_ t: Double, near: Double) -> Grab {
        let a = abs(t - range.from), b = abs(t - range.to)
        if min(a, b) <= near { return a < b ? .edge(.from, t - range.from) : .edge(.to, t - range.to) }
        if t > range.from, t < range.to { return .whole(t - range.from) }
        return .edge(t < range.from ? .from : .to, 0)
    }

    private func stepper(_ edge: VideoRange.Edge, _ value: Double, _ name: String) -> some View {
        HStack(spacing: 0) {
            step("chevron.left", "\(name) раньше на секунду") { nudge(edge, -1) }
            Text(Fmt.duration(value.rounded(.down))).font(.on(15.5, .bold)).monospacedDigit().foregroundStyle(T.text).lineLimit(1).fixedSize().frame(minWidth: 40)
            step("chevron.right", "\(name) позже на секунду") { nudge(edge, 1) }
        }
        .padding(3).background(Capsule().fill(T.sunken))
    }
    private func step(_ icon: String, _ label: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Image(systemName: icon).font(.system(size: 13, weight: .bold)).foregroundStyle(T.text2).frame(width: 36, height: 38).contentShape(Rectangle()) }
            .buttonStyle(.plain).accessibilityLabel(label)
    }
    private func nudge(_ edge: VideoRange.Edge, _ d: Double) {
        Haptic.select()
        set(range.moved(edge, to: (edge == .from ? range.from : range.to) + d, total: ask.total, longest: longest), show: edge)
    }

    // MARK: просмотр

    /// Новый кусок: на экране — кадр того края, который двигают.
    private func set(_ r: VideoRange, show edge: VideoRange.Edge) {
        range = r
        if playing { player.pause(); playing = false }
        let t = edge == .from ? r.from : max(r.from, r.to - 0.05)
        player.seek(to: CMTime(seconds: t, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: CMTime(seconds: 0.1, preferredTimescale: 600))
    }
    private func seek(_ t: Double) async {
        _ = await player.seek(to: CMTime(seconds: t, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: CMTime(seconds: 0.1, preferredTimescale: 600))
    }
    private func toggle() {
        if playing { player.pause(); playing = false; return }
        playing = true
        Task { if now < range.from - 0.1 || now >= range.to - 0.1 { await seek(range.from) }; if playing { player.play() } }
    }
}

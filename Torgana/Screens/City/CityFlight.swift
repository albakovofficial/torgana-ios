import QuartzCore

/// Полёт камеры кадр за кадром. Палец останавливает его на том месте, где он сейчас, — без рывка.
@MainActor
final class CityFlight: NSObject {
    private var link: CADisplayLink?
    private var from = CityLook(), to = CityLook(), start = 0.0, seconds = 1.0
    private var show: (CityLook) -> Void = { _ in }

    func go(from a: CityLook, to b: CityLook, seconds s: Double, show f: @escaping (CityLook) -> Void) {
        stop()
        (from, to, seconds, start, show) = (a, b, s, CACurrentMediaTime(), f)
        let l = CADisplayLink(target: self, selector: #selector(tick))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)   // сцена рисуется 60 раз в секунду — чаще считать незачем
        l.add(to: .main, forMode: .common)
        link = l
    }

    func stop() { link?.invalidate(); link = nil }

    @objc private func tick() {
        let t = min(1, (CACurrentMediaTime() - start) / seconds), e = Float(1 - pow(1 - t, 3))
        show(t >= 1 ? to : CityLook.mix(from, to, e))
        if t >= 1 { stop() }
    }
}

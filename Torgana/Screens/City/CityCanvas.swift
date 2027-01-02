import SceneKit
import SwiftUI

/// Окно в «Город»: один палец двигает, два — приближают и поворачивают, нажатие выбирает товар.
struct CityCanvas: UIViewRepresentable {
    let city: CityScene
    let playing: Bool
    /// Бежит отблеск по пути — рисуем непрерывно; иначе кадр рисуется, только когда что-то меняется.
    let lively: Bool
    let onTouch: () -> Void
    let onPick: (CityPlace?) -> Void

    func makeCoordinator() -> Hands { Hands(self) }

    func makeUIView(context: Context) -> Pane {
        let v = Pane(frame: .zero)
        v.city = city
        city.view = v
        v.scene = city.scene
        v.pointOfView = city.camera
        v.backgroundColor = UIColor(hex: city.ink.paint.ground)
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = 60
        v.isPlaying = true
        let h = context.coordinator
        h.view = v
        let pan = UIPanGestureRecognizer(target: h, action: #selector(Hands.pan)), pinch = UIPinchGestureRecognizer(target: h, action: #selector(Hands.pinch))
        let turn = UIRotationGestureRecognizer(target: h, action: #selector(Hands.turn)), tap = UITapGestureRecognizer(target: h, action: #selector(Hands.tap))
        let closer = UITapGestureRecognizer(target: h, action: #selector(Hands.closer)), wider = UITapGestureRecognizer(target: h, action: #selector(Hands.wider))
        pan.maximumNumberOfTouches = 1
        closer.numberOfTapsRequired = 2
        wider.numberOfTouchesRequired = 2
        tap.require(toFail: closer)
        for g in [pan, pinch, turn, tap, closer, wider] as [UIGestureRecognizer] { g.delegate = h; v.addGestureRecognizer(g) }
        v.isAccessibilityElement = true
        v.accessibilityLabel = "Объёмная карта города"
        return v
    }

    func updateUIView(_ v: Pane, context: Context) {
        context.coordinator.parent = self
        v.isPlaying = playing
        v.rendersContinuously = playing && lively
    }

    /// Карта должна знать размер окна: по нему решает, какие квадраты видны.
    final class Pane: SCNView {
        weak var city: CityScene?
        override func layoutSubviews() {
            super.layoutSubviews()
            if bounds.width > 10 { city?.size = bounds.size }
        }
    }

    @MainActor
    final class Hands: NSObject, UIGestureRecognizerDelegate {
        var parent: CityCanvas
        weak var view: SCNView?
        init(_ p: CityCanvas) { parent = p }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { g.view === o.view && !(g is UITapGestureRecognizer) && !(o is UITapGestureRecognizer) }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            guard let v = view else { return }
            if g.state == .began { parent.onTouch() }
            let p = g.location(in: v), d = g.translation(in: v)
            g.setTranslation(.zero, in: v)
            if g.state != .ended { parent.city.drag(from: CGPoint(x: p.x - d.x, y: p.y - d.y), to: p) }
            if g.state == .ended {   // доезжает по инерции
                let s = g.velocity(in: v)
                if hypot(s.x, s.y) > 120 { parent.city.drag(from: p, to: CGPoint(x: p.x + s.x * 0.2, y: p.y + s.y * 0.2), seconds: 0.8) }
            }
        }

        private var fingers = CGPoint.zero

        /// Два пальца: место между ними остаётся между ними — и при приближении, и при сдвиге.
        @objc func pinch(_ g: UIPinchGestureRecognizer) {
            guard let v = view else { return }
            let p = g.location(in: v)
            switch g.state {
            case .began: parent.onTouch(); fingers = p
            case .changed:
                guard g.numberOfTouches > 1 else { return }
                parent.city.drag(from: fingers, to: p)
                parent.city.zoom(g.scale, at: p)
                fingers = p
            case .ended:   // быстрый щипок доезжает сам
                let s = min(4, max(-4, g.velocity))
                if abs(s) > 0.7 { parent.city.zoom(exp(s * 0.16), at: fingers, seconds: 0.6) }
            default: break
            }
            g.scale = 1
        }

        @objc func turn(_ g: UIRotationGestureRecognizer) {
            guard let v = view else { return }
            if g.state == .changed { parent.city.zoom(1, turn: g.rotation, at: g.location(in: v)) }
            g.rotation = 0
        }

        /// Двойное нажатие приближает к этому месту, нажатие двумя пальцами — отдаляет.
        @objc func closer(_ g: UITapGestureRecognizer) { jump(2.2, g) }
        @objc func wider(_ g: UITapGestureRecognizer) { jump(1 / 2.2, g) }

        private func jump(_ k: CGFloat, _ g: UITapGestureRecognizer) {
            guard let v = view else { return }
            parent.onTouch()
            parent.city.zoom(k, at: g.location(in: v), seconds: 0.45)
        }

        /// Ближайший товар под пальцем: попадать точно в модель не нужно.
        @objc func tap(_ g: UITapGestureRecognizer) {
            guard let v = view else { return }
            let p = g.location(in: v)
            if parent.city.bunch(at: p) { parent.onTouch(); return }
            let hits = parent.city.things.compactMap { t -> (CityThing, CGFloat)? in
                let q = v.projectPoint(SCNVector3(t.at.x, 20, t.at.y))
                guard q.z > 0, q.z < 1 else { return nil }
                let d = hypot(CGFloat(q.x) - p.x, CGFloat(q.y) - p.y)
                return d < 54 ? (t, d) : nil
            }
            parent.onPick(hits.min { $0.1 < $1.1 }?.0.place)
        }
    }
}

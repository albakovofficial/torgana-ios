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

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView(frame: .zero)
        v.scene = city.scene
        v.pointOfView = city.camera
        v.backgroundColor = CityInk.sky
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = 60
        v.isPlaying = true
        let h = context.coordinator
        h.view = v
        let pan = UIPanGestureRecognizer(target: h, action: #selector(Hands.pan)), pinch = UIPinchGestureRecognizer(target: h, action: #selector(Hands.pinch))
        let turn = UIRotationGestureRecognizer(target: h, action: #selector(Hands.turn)), tap = UITapGestureRecognizer(target: h, action: #selector(Hands.tap))
        pan.maximumNumberOfTouches = 2
        for g in [pan, pinch, turn, tap] as [UIGestureRecognizer] { g.delegate = h; v.addGestureRecognizer(g) }
        v.isAccessibilityElement = true
        v.accessibilityLabel = "Объёмная карта города"
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) {
        context.coordinator.parent = self
        v.isPlaying = playing
        v.rendersContinuously = playing && lively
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
            let d = g.translation(in: v)
            g.setTranslation(.zero, in: v)
            parent.city.drag(d.x, d.y, height: v.bounds.height)
            if g.state == .ended {   // доезжает по инерции
                let s = g.velocity(in: v)
                if hypot(s.x, s.y) > 120 { parent.city.drag(s.x * 0.16, s.y * 0.16, height: v.bounds.height, seconds: 0.55) }
            }
        }

        @objc func pinch(_ g: UIPinchGestureRecognizer) {
            if g.state == .began { parent.onTouch() }
            parent.city.zoom(g.scale)
            g.scale = 1
        }

        @objc func turn(_ g: UIRotationGestureRecognizer) {
            parent.city.turn(g.rotation)
            g.rotation = 0
        }

        /// Ближайший товар под пальцем: попадать точно в модель не нужно.
        @objc func tap(_ g: UITapGestureRecognizer) {
            guard let v = view else { return }
            let p = g.location(in: v)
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

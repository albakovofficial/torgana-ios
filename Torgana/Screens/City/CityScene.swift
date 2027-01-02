import SceneKit

/// Сцена «Города»: дома, свет, камера и то, что на ней стоит. Что показывать, решает CityModel.
@MainActor
final class CityScene: CityStage {
    let scene = SCNScene()
    let camera = SCNNode()
    private let rig = SCNNode()      // куда смотрим
    private let arm = SCNNode()      // наклон
    private let follow = SCNNode()   // земля и свет едут за взглядом
    private let land = SCNNode()
    private let me = SCNNode()
    private var meLabel: SCNNode?
    private var meRing: SCNNode?
    private var meRough = false
    private var wayNode: SCNNode?
    private(set) var things: [CityThing] = []
    private let words = CityWords()
    private let over = CityOver()
    private struct Built { let flat: SCNNode, tall: SCNNode, fine: SCNNode, block: CityBlock }
    private var blocks: [CityCell: Built] = [:]
    private let sun = SCNLight()
    private let ground = SCNNode(geometry: SCNPlane(width: 9000, height: 9000))

    /// look — что на экране сейчас, goal — куда камера летит.
    private(set) var look = CityLook()
    private var goal = CityLook()
    private let flight = CityFlight()
    private var top: Float = 2000
    var target: Meters { goal.target }
    var distance: Float { goal.distance }

    /// Камера остановилась на новом месте — пора проверить, все ли дома вокруг построены.
    var onMove: (Meters) -> Void = { _ in }

    init() {
        scene.background.contents = CityInk.sky
        scene.fogColor = CityInk.sky
        scene.fogDensityExponent = 1
        let cam = SCNCamera()
        cam.fieldOfView = 30
        cam.projectionDirection = .vertical
        camera.camera = cam
        arm.addChildNode(camera)
        rig.addChildNode(arm)

        sun.type = .directional
        sun.color = UIColor(hex: 0xECEFFC)
        sun.intensity = 760
        sun.castsShadow = true
        sun.shadowMode = .forward
        sun.shadowMapSize = CGSize(width: 2048, height: 2048)
        sun.shadowSampleCount = 8
        sun.shadowRadius = 3
        sun.shadowColor = UIColor(white: 0, alpha: 0.75)
        sun.shadowBias = 6
        sun.automaticallyAdjustsShadowProjection = false
        sun.orthographicScale = 620
        sun.zNear = 100
        sun.zFar = 2600
        // Свет не поворачивается вместе с камерой: тени лежат по сторонам света.
        let lamp = SCNNode()
        lamp.light = sun
        lamp.simdPosition = SIMD3(560, 1120, 240)
        lamp.look(at: SCNVector3(0, 0, 0))
        let sky = SCNNode()
        sky.light = SCNLight()
        sky.light?.type = .ambient
        sky.light?.color = UIColor(hex: 0xC9CFE6)
        sky.light?.intensity = 340
        // Тёплый отсвет с другой стороны: крыши и стены не сливаются в один серый цвет.
        let warm = SCNNode()
        warm.light = SCNLight()
        warm.light?.type = .directional
        warm.light?.color = UIColor(hex: 0xFFC58A)
        warm.light?.intensity = 150
        warm.simdPosition = SIMD3(-700, 420, 300)
        warm.look(at: SCNVector3(0, 0, 0))
        ground.geometry?.materials = [CityInk.ground]
        ground.eulerAngles.x = -.pi / 2
        ground.castsShadow = false
        follow.addChildNode(lamp)
        follow.addChildNode(ground)
        for n in [rig, over.node, land, words.node, me, sky, warm, follow] { scene.rootNode.addChildNode(n) }
        me.isHidden = true
        draw(look)
    }

    // MARK: Камера

    func aim(_ p: Meters, _ d: Float?, seconds: Double) {
        goal.target = p
        goal.distance = min(top, max(CityLook.near, d ?? goal.distance))
        if seconds > 0 { flight.go(from: look, to: goal, seconds: seconds) { [weak self] in self?.draw($0) } } else { flight.stop(); draw(goal) }
        onMove(p)
    }

    /// Поставить камеру и всё, что зависит от высоты.
    private func draw(_ l: CityLook) {
        let d = l.distance
        look = l
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        SCNTransaction.animationDuration = 0
        rig.simdPosition = SIMD3(l.rig.x, 0, l.rig.y)
        rig.eulerAngles.y = l.yaw
        arm.eulerAngles.x = -l.pitch
        follow.simdPosition = SIMD3(l.target.x, 0, l.target.y)
        camera.simdPosition.z = d
        do {
            camera.camera?.zNear = Double(d < 2600 ? max(12, d * 0.1) : d * 0.5)
            camera.camera?.zFar = Double(d * 2.6 + 1200)
            scene.fogStartDistance = CGFloat(d * 1.1 + 180)
            scene.fogEndDistance = CGFloat(d * 1.9 + 560)
            ground.simdScale = SIMD3(repeating: max(1, d / 1500))
            // Тень считаем на том куске, что виден: вблизи она резче.
            sun.orthographicScale = Double(min(1100, max(240, d * 0.68)))
            sun.castsShadow = d < CityLook.fade.upperBound
            for b in blocks.values { level(b) }
            let size = labelSize, small = min(1, max(0.3, d / 520))
            for t in things { t.labels(size, scale: small); t.node.isHidden = d > CityOver.bunch }
            meLabel?.simdScale = SIMD3(repeating: size * 0.9)
            meLabel?.isHidden = d > 9000   // издалека — только точка: подпись закрывала бы район
            for n in me.childNodes where n !== meLabel && !(meRough && n === meRing) { n.simdScale = SIMD3(repeating: max(min(1, d / 900), d / 1100)) }
        }
        words.look(l)
        over.look(l, me: me.isHidden ? nil : Meters(me.simdPosition.x, me.simdPosition.z))
        SCNTransaction.commit()
    }

    /// Чем выше камера, тем ниже дома; мелкие дорожки и «зебры» видны только вблизи.
    private func level(_ b: Built) {
        let d = look.distance, flat = look.flat
        for n in [b.flat, b.tall] { n.opacity = CGFloat(1 - flat); n.isHidden = flat == 1 }
        let low = 1 - 0.96 * CityLook.step(d, CityLook.sink)
        if low < 1 || b.tall.name == "low" { b.tall.simdScale.y = low; b.tall.name = low < 1 ? "low" : nil }
        b.fine.isHidden = d > 1000
    }

    private var labelSize: Float { look.distance * 0.0235 }

    // MARK: Пальцы

    /// Палец ведёт место, за которое взялся.
    func drag(from a: CGPoint, to b: CGPoint, _ size: CGSize, seconds: Double = 0) {
        hold()
        let g = { (p: CGPoint) in self.look.ground(Float(p.x), Float(p.y), Float(size.width), Float(size.height)) }
        aim(look.target + g(a) - g(b), seconds: seconds)
    }

    /// Приблизить или отдалить к месту под пальцами; turn — заодно повернуть.
    func zoom(_ k: CGFloat, turn: CGFloat = 0, at p: CGPoint, _ size: CGSize, seconds: Double = 0) {
        hold()
        goal = look.zoomed(Float(k), turn: Float(turn), at: Float(p.x), Float(p.y), Float(size.width), Float(size.height), far: top)
        aim(goal.target, seconds: seconds)
    }

    /// Палец остановил полёт: продолжаем с того, что на экране.
    private func hold() { flight.stop(); goal = look }

    /// Нажали на кружок — подлетаем к его товарам.
    func bunch(at p: CGPoint, _ size: CGSize) -> Bool {
        guard let at = over.bunch(near: look.ground(Float(p.x), Float(p.y), Float(size.width), Float(size.height)), look.distance) else { return false }
        aim(at, look.distance > 5200 ? look.distance / 2.8 : 1300, seconds: 0.8)
        return true
    }

    /// Повернуться так, чтобы дома не закрывали товар: из сторон с лучшим обзором — ближайшая к нынешней.
    func face(_ p: Meters) {
        let near = blocks.values.flatMap(\.block.bulks).filter { CityShape.length(Meters($0.x, $0.y) - p) < 260 }
        let yaw = goal.yaw, rise = tan(CityLook(distance: 620).pitch)
        var best = (yaw, Float.infinity)
        for k in 0..<16 {
            let a = yaw + Float(k) * .pi / 8, d = Meters(sin(a), cos(a))
            var cost = min(Float(k), Float(16 - k)) * 0.6
            for b in near {
                let v = Meters(b.x, b.y) - p, along = v.x * d.x + v.y * d.y
                guard along > 0 else { continue }
                // Луч от середины фото к камере поднимается на tan(наклона) с каждым метром.
                let side = max(0, abs(v.x * d.y - v.y * d.x) - b.z - 14), hides = b.w - (4 + max(0, along - b.z) * rise)
                if side == 0, hides > 0 { cost += 2 + hides * 0.25 }
            }
            if cost < best.1 { best = (a, cost) }
        }
        turn(to: best.0)
    }

    /// Поворот — короткой дорогой.
    private func turn(to a: Float) { goal.yaw = a + ((look.yaw - a) / (2 * .pi)).rounded() * 2 * .pi }

    /// Человек и ближайший товар в одном кадре: товар — впереди.
    func overview(_ me: Meters, _ thing: Meters?, seconds: Double) {
        guard let t = thing, CityShape.length(t - me) < 1100, CityShape.length(t - me) > 30 else { aim(me, 900, seconds: seconds); return }
        let d = t - me
        turn(to: atan2(-d.x, -d.y))
        aim(me + d * 0.55, min(1500, CityShape.length(d) * 2 + 480), seconds: seconds)
    }

    // MARK: Дома

    func has(_ c: CityCell) -> Bool { blocks[c] != nil }

    func add(_ b: CityBlock, animated: Bool) {
        let flat = SCNNode(), tall = SCNNode(), fine = SCNNode(), r = b.roads
        let fill = { (n: SCNNode, list: [SCNNode?]) in for c in list { if let c { n.addChildNode(c) } } }
        fill(tall, [CityInk.node(b.houses, CityInk.house, shadow: true), CityInk.node(b.trees, CityInk.tree, shadow: true)])
        fill(fine, [CityInk.node(r.yard, CityInk.yard), CityInk.node(r.zebra, CityInk.zebra)])
        fill(flat, [CityInk.node(b.parks, CityInk.park), CityInk.node(b.water, CityInk.water), CityInk.node(r.edge, CityInk.roadEdge), CityInk.node(r.small, CityInk.road),
                    CityInk.node(r.main, CityInk.main), fine])
        drop(b.cell)
        var light = b
        for k in [\CityBlock.houses, \.parks, \.trees, \.water] { light[keyPath: k] = CityMesh() }   // точки уже у видеочипа — второй раз не храним
        light.roads = CityRoads()
        let built = Built(flat: flat, tall: tall, fine: fine, block: light)
        blocks[b.cell] = built
        land.addChildNode(flat)
        land.addChildNode(tall)
        level(built)
        words.add(b)
        words.look(look)
        if animated, tall.name == nil {   // дома вырастают из земли
            tall.simdScale.y = 0.02
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.9
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeOut)
            tall.simdScale.y = 1
            SCNTransaction.commit()
        }
    }

    /// Дальние квадраты убираем: в памяти держим только то, что может попасть в кадр.
    func keep(_ cells: Set<CityCell>) {
        guard blocks.count > 12 else { return }
        for c in Array(blocks.keys) where !cells.contains(c) { drop(c); words.remove(c) }
    }

    private func drop(_ c: CityCell) {
        guard let b = blocks.removeValue(forKey: c) else { return }
        b.flat.removeFromParentNode()
        b.tall.removeFromParentNode()
    }

    /// Вид издалека: пока его нет, выше домов не поднимаемся — там было бы пусто.
    func set(far f: CityFar?) {
        over.set(f)
        words.whole = f?.stations ?? []
        top = f == nil ? 2000 : CityLook.far
        draw(look)
    }

    /// Начать заново в другом месте.
    func clear() {
        for c in Array(blocks.keys) { drop(c); words.remove(c) }
        place([])
        set(far: nil)
    }

    var streets: [CityStreet] { blocks.values.flatMap(\.block.streets) }

    // MARK: Товары, человек и путь

    func open(_ grid: CityGrid) {}   // наши дома уже приходят в метрах

    func place(_ list: [CityPlace]) {
        things.forEach { $0.node.removeFromParentNode() }
        things = list.map(CityThing.init)
        for (n, t) in things.enumerated() {
            t.bring(near: n < 5)   // список приходит от ближних к дальним
            scene.rootNode.addChildNode(t.node)
        }
        over.set(list)
        draw(look)
    }

    func select(_ item: CityItem?) {
        for t in things { t.show(item.flatMap { i in t.items.first { $0.id == i.id } }, k: labelSize * 0.9) }
    }

    /// Точка человека. Точность хуже 80 метров — круг такого размера и «Вы примерно здесь».
    func setMe(_ p: Meters?, accuracy: Float) {
        guard let p else { me.isHidden = true; return }
        meRough = accuracy > 80
        let rough = meRough, r = rough ? min(accuracy, 3000) : 15
        if me.childNodes.isEmpty {
            let dot = CityInk.circle(.white, radius: 7, edge: 1, fill: 1, depth: false)
            (dot.geometry as? SCNPlane)?.firstMaterial?.diffuse.contents = CityInk.draw(CGSize(width: 64, height: 64)) { q, _ in UIColor.white.setFill(); UIBezierPath(ovalIn: q).fill() }
            dot.renderingOrder = 21
            dot.simdPosition.y = 1.2
            me.addChildNode(dot)
        }
        let words = rough ? "Вы примерно здесь" : "Вы здесь"
        if meLabel?.name != words {
            meLabel?.removeFromParentNode()
            let n = CityInk.label(words, fill: UIColor(hex: 0x17181C, alpha: 0.94), ink: .white)
            n.name = words
            n.simdPosition.y = 15
            n.simdScale = SIMD3(repeating: labelSize * 0.9)
            me.addChildNode(n)
            meLabel = n
        }
        if (meRing?.name).flatMap(Float.init).map({ abs($0 - r) > $0 * 0.2 }) ?? true {
            meRing?.removeFromParentNode()
            let n = CityInk.circle(.white, radius: r, edge: rough ? 0.45 : 0.75, fill: rough ? 0.035 : 0.1, depth: false)
            n.name = String(r)
            n.renderingOrder = 20
            n.simdPosition.y = 1
            me.addChildNode(n)
            meRing = n
        }
        SCNTransaction.begin()
        SCNTransaction.animationDuration = me.isHidden ? 0 : 0.9
        me.simdPosition = SIMD3(p.x, 1, p.y)
        SCNTransaction.commit()
        me.isHidden = false
        draw(look)
    }

    func setWay(_ line: [Meters]?) {
        wayNode?.removeFromParentNode()
        wayNode = nil
        guard let line else { return }
        var m = CityMesh()
        m.ribbon(line, width: 7, y: 2.2)
        let n = SCNNode()
        for ink in [CityInk.wayBehind, CityInk.way] { if let c = CityInk.node(m, ink) { c.renderingOrder = 12; n.addChildNode(c) } }
        scene.rootNode.addChildNode(n)
        wayNode = n
    }
}

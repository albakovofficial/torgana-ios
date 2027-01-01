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
    private var wayNode: SCNNode?
    private(set) var things: [CityThing] = []
    private let words = CityWords()
    private var blocks: [CityCell: (node: SCNNode, block: CityBlock)] = [:]

    private(set) var target = Meters(0, 0)
    private(set) var distance: Float = 900
    private var yaw: Float = 0.42
    static let near: Float = 300, far: Float = 1500
    private static let pitch: Float = 0.9

    /// Камера остановилась на новом месте — пора проверить, все ли дома вокруг построены.
    var onMove: (Meters) -> Void = { _ in }

    init() {
        scene.background.contents = CityInk.sky
        scene.fogColor = CityInk.sky
        scene.fogDensityExponent = 1
        let cam = SCNCamera()
        cam.fieldOfView = 30
        cam.projectionDirection = .vertical
        cam.zNear = 20
        cam.zFar = 5000
        camera.camera = cam
        arm.eulerAngles.x = -Self.pitch
        arm.addChildNode(camera)
        rig.addChildNode(arm)

        let sun = SCNLight()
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
        let ground = SCNNode(geometry: SCNPlane(width: 9000, height: 9000))
        ground.geometry?.materials = [CityInk.ground]
        ground.eulerAngles.x = -.pi / 2
        ground.castsShadow = false
        follow.addChildNode(lamp)
        follow.addChildNode(ground)
        for n in [rig, land, words.node, me, sky, warm, follow] { scene.rootNode.addChildNode(n) }
        me.isHidden = true
        aim(target, distance, seconds: 0)
    }

    // MARK: Камера

    /// Посмотреть на точку. Она чуть выше середины экрана: внизу лежит карточка.
    func aim(_ p: Meters, _ d: Float?, seconds: Double) {
        target = p
        distance = min(Self.far, max(Self.near, d ?? distance))
        let back = distance * 0.1
        SCNTransaction.begin()
        SCNTransaction.animationDuration = seconds
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0, 0.15, 1)
        rig.simdPosition = SIMD3(p.x + sin(yaw) * back, 0, p.y + cos(yaw) * back)
        rig.eulerAngles.y = yaw
        follow.simdPosition = SIMD3(p.x, 0, p.y)
        camera.simdPosition.z = distance
        scene.fogStartDistance = CGFloat(distance * 1.1 + 180)
        scene.fogEndDistance = CGFloat(distance * 1.9 + 560)
        for t in things { t.labels(labelSize) }
        meLabel?.simdScale = SIMD3(repeating: labelSize * 0.9)
        SCNTransaction.commit()
        words.look(from: p, distance: distance, yaw: yaw)
        onMove(p)
    }

    private var labelSize: Float { distance * 0.0235 }

    /// Палец: сдвиг в точках экрана высотой height.
    func drag(_ dx: CGFloat, _ dy: CGFloat, height: CGFloat, seconds: Double = 0) {
        let k = 2 * distance * tan(.pi / 12) / Float(max(1, height))
        let x = -Float(dx) * k, y = -Float(dy) * k / sin(Self.pitch)
        aim(target + Meters(x * cos(yaw) + y * sin(yaw), -x * sin(yaw) + y * cos(yaw)), seconds: seconds)
    }

    /// Повернуться так, чтобы дома не закрывали товар: из сторон с лучшим обзором — ближайшая к нынешней.
    func face(_ p: Meters) {
        let near = blocks.values.flatMap(\.block.bulks).filter { CityShape.length(Meters($0.x, $0.y) - p) < 260 }
        var best = (yaw, Float.infinity)
        for k in 0..<16 {
            let a = yaw + Float(k) * .pi / 8, d = Meters(sin(a), cos(a))
            var cost = min(Float(k), Float(16 - k)) * 0.6
            for b in near {
                let v = Meters(b.x, b.y) - p, along = v.x * d.x + v.y * d.y
                guard along > 0 else { continue }
                // Луч от середины фото к камере поднимается на tan(наклона) с каждым метром.
                let side = max(0, abs(v.x * d.y - v.y * d.x) - b.z - 14), hides = b.w - (4 + max(0, along - b.z) * tan(Self.pitch))
                if side == 0, hides > 0 { cost += 2 + hides * 0.25 }
            }
            if cost < best.1 { best = (a, cost) }
        }
        yaw = (best.0 + .pi).truncatingRemainder(dividingBy: 2 * .pi) - .pi
        // Поворот — короткой дорогой.
        let now = rig.eulerAngles.y
        yaw += ((now - yaw) / (2 * .pi)).rounded() * 2 * .pi
    }

    /// Человек и ближайший товар в одном кадре: товар — впереди.
    func overview(_ me: Meters, _ thing: Meters?, seconds: Double) {
        guard let t = thing, CityShape.length(t - me) < 1100, CityShape.length(t - me) > 30 else { aim(me, 900, seconds: seconds); return }
        let d = t - me
        yaw = atan2(-d.x, -d.y)
        aim(me + d * 0.55, CityShape.length(d) * 1.8 + 460, seconds: seconds)
    }

    func turn(_ a: CGFloat) { yaw += Float(a); aim(target, seconds: 0) }
    func zoom(_ k: CGFloat) { aim(target, distance / Float(max(0.1, k)), seconds: 0) }

    // MARK: Дома

    func has(_ c: CityCell) -> Bool { blocks[c] != nil }

    func add(_ b: CityBlock, animated: Bool) {
        let n = SCNNode()
        for child in [CityInk.node(b.houses, CityInk.house, shadow: true), CityInk.node(b.roads, CityInk.road), CityInk.node(b.parks, CityInk.park),
                      CityInk.node(b.trees, CityInk.tree, shadow: true), CityInk.node(b.water, CityInk.water)] { if let child { n.addChildNode(child) } }
        blocks[b.cell]?.node.removeFromParentNode()
        var light = b
        for k in [\CityBlock.houses, \.roads, \.parks, \.trees, \.water] { light[keyPath: k] = CityMesh() }   // точки уже у видеочипа — второй раз не храним
        blocks[b.cell] = (n, light)
        land.addChildNode(n)
        words.add(b)
        words.look(from: target, distance: distance, yaw: yaw)
        if animated {   // дома вырастают из земли
            n.simdScale.y = 0.02
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.9
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeOut)
            n.simdScale.y = 1
            SCNTransaction.commit()
        }
    }

    /// Дальние квадраты убираем: в памяти держим только то, что может попасть в кадр.
    func keep(_ cells: Set<CityCell>) {
        guard blocks.count > 12 else { return }
        for (c, b) in blocks where !cells.contains(c) { b.node.removeFromParentNode(); blocks[c] = nil; words.remove(c) }
    }

    /// Начать заново в другом месте.
    func clear() {
        blocks.values.forEach { $0.node.removeFromParentNode() }
        blocks.keys.forEach(words.remove)
        blocks = [:]
        place([])
    }

    var streets: [CityStreet] { blocks.values.flatMap(\.block.streets) }

    // MARK: Товары, человек и путь

    func open(_ grid: CityGrid) {}   // наши дома уже приходят в метрах

    func place(_ list: [CityPlace]) {
        things.forEach { $0.node.removeFromParentNode() }
        things = list.map(CityThing.init)
        for (n, t) in things.enumerated() {
            t.bring(near: n < 5)   // список приходит от ближних к дальним
            t.labels(labelSize)
            scene.rootNode.addChildNode(t.node)
        }
    }

    func select(_ item: CityItem?) {
        for t in things { t.show(item.flatMap { i in t.items.first { $0.id == i.id } }, k: labelSize * 0.9) }
    }

    /// Точка человека. Точность хуже 80 метров — круг такого размера и «Вы примерно здесь».
    func setMe(_ p: Meters?, accuracy: Float) {
        guard let p else { me.isHidden = true; return }
        let rough = accuracy > 80, r = rough ? min(accuracy, 3000) : 15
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

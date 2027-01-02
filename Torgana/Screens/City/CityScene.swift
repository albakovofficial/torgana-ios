import SceneKit

/// Детали квадрата, готовые для видеочипа. Строятся в стороне; после этого их трогает только главный поток.
struct CityShapes: @unchecked Sendable {
    let flat, grand, main, plates, houses, trees, fine, digits: SCNGeometry?

    init(_ b: CityBlock) {
        flat = CityInk.shape(b.flat); grand = CityInk.shape(b.grand); main = CityInk.shape(b.main); plates = CityInk.shape(b.plates)
        houses = CityInk.shape(b.houses); trees = CityInk.shape(b.trees); fine = CityInk.shape(b.fine); digits = CityInk.shape(CityDigits.mesh(b.numbers))
    }
}

/// Сцена «Города»: дома, свет, камера и то, что на ней стоит. Что показывать, решает CityModel.
@MainActor
final class CityScene {
    let scene = SCNScene()
    let camera = SCNNode()
    let ink: CityInk
    /// Окно карты: размер нужен, чтобы знать, какие квадраты видны; само окно заранее готовит детали к показу.
    weak var view: SCNView?
    var size = CGSize(width: 393, height: 852)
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
    private let pictures: CityPictures
    private let words: CityWords
    private let labels: CityLabels
    private let over: CityOver
    private let digits: SCNMaterial
    private struct Built { let flat: SCNNode, plates: SCNNode?, tall: SCNNode, fine: SCNNode?, full: Bool, streets: [CityStreet], bulks: [SIMD4<Float>] }
    private var blocks: [CityCell: Built] = [:]
    /// Квадраты, которые сейчас в кадре.
    private var wanted: [CityCell] = []
    private let sun = SCNLight()
    private let ground = SCNNode(geometry: SCNPlane(width: 9000, height: 9000))

    /// look — что на экране сейчас, goal — куда камера летит.
    private(set) var look = CityLook()
    private var goal = CityLook()
    private let flight = CityFlight()
    private var top: Float = 2000
    private var tone = -1
    var target: Meters { goal.target }
    var distance: Float { goal.distance }
    /// Что увидит человек, когда камера долетит.
    var frame: CityFrame { goal.frame(Float(size.width), Float(size.height)) }

    /// Камера остановилась на новом месте — пора проверить, все ли дома вокруг построены.
    var onMove: (Meters) -> Void = { _ in }

    init(_ paint: CityPaint) {
        ink = CityInk(paint)
        pictures = CityPictures(paint)
        words = CityWords(pictures)
        labels = CityLabels(pictures)
        over = CityOver(ink)
        digits = CityDigits.ink(paint)
        let sky = UIColor(hex: paint.ground)
        scene.background.contents = sky
        scene.fogColor = sky
        scene.fogDensityExponent = 1
        let cam = SCNCamera()
        cam.fieldOfView = 30
        cam.projectionDirection = .vertical
        camera.camera = cam
        arm.addChildNode(camera)
        rig.addChildNode(arm)

        sun.type = .directional
        sun.color = UIColor.white
        sun.intensity = paint.sun
        sun.castsShadow = true
        sun.shadowMode = .forward
        sun.shadowMapSize = CGSize(width: 2048, height: 2048)
        sun.shadowSampleCount = 4
        sun.shadowRadius = 3
        sun.shadowColor = UIColor(white: 0, alpha: paint.shade)
        sun.shadowBias = 6
        sun.automaticallyAdjustsShadowProjection = false
        sun.zNear = 100
        sun.zFar = 2600
        // Свет не поворачивается вместе с камерой: тени лежат по сторонам света.
        let lamp = SCNNode()
        lamp.light = sun
        lamp.simdPosition = SIMD3(560, 1120, 240)
        lamp.look(at: SCNVector3(0, 0, 0))
        let air = SCNNode()
        air.light = SCNLight()
        air.light?.type = .ambient
        air.light?.color = UIColor.white
        air.light?.intensity = paint.sky
        ground.geometry?.materials = [ink.ground]
        ground.eulerAngles.x = -.pi / 2
        ground.castsShadow = false
        ground.renderingOrder = -40
        follow.addChildNode(lamp)
        follow.addChildNode(ground)
        for n in [rig, over.node, land, words.node, labels.node, me, air, follow] { scene.rootNode.addChildNode(n) }
        me.isHidden = true
        draw(look)
    }

    // MARK: Камера

    func aim(_ p: Meters, _ d: Float? = nil, seconds: Double) {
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
        camera.camera?.zNear = Double(d < 2000 ? max(12, d * 0.1) : d * 0.5)
        camera.camera?.zFar = Double(d * 2.6 + 1200)
        scene.fogStartDistance = CGFloat(d * 1.35 + 200)
        scene.fogEndDistance = CGFloat(d * 2.3 + 700)
        ground.simdScale = SIMD3(repeating: max(1, d / 1500))
        // Тень считаем на том куске, что виден: вблизи она резче.
        sun.orthographicScale = Double(min(1100, max(240, d * 0.68)))
        // Сами тени не выключаем даже высоко, где их нет: от этого видеочип пересобирает все краски и карта замирает на полсекунды.
        // Следы домов постепенно сливаются с землёй.
        let t = Int(CityLook.step(d, CityLook.plates) * 40)
        if t != tone { tone = t; ink.plates.diffuse.contents = Self.mix(ink.paint.roof, ink.paint.ground, CGFloat(t) / 40) }
        for b in blocks.values { level(b) }
        let size = labelSize, small = min(1, max(0.3, d / 520)), far = d > CityOver.bunch
        for t in things { t.node.isHidden = far; if !far { t.labels(size, scale: small) } }
        meLabel?.simdScale = SIMD3(repeating: size * 0.9)
        meLabel?.isHidden = d > 9000   // издалека — только точка: подпись закрывала бы район
        for n in me.childNodes where n !== meLabel && !(meRough && n === meRing) { n.simdScale = SIMD3(repeating: max(min(1, d / 900), d / 1100)) }
        let f = l.frame(Float(self.size.width), Float(self.size.height)), moved = over.look(l, covered: wanted.allSatisfy { blocks[$0] != nil })
        words.look(l, f)
        var busy: [(Meters, Float)] = over.groups.map { ($0.at, 22) }
        if !me.isHidden { busy.append((Meters(me.simdPosition.x, me.simdPosition.z), 50)) }
        labels.look(l, f, busy: busy + words.taken, force: moved || words.changed)
        SCNTransaction.commit()
    }

    private static func mix(_ a: UInt32, _ b: UInt32, _ t: CGFloat) -> UIColor {
        let f = { (s: UInt32) -> CGFloat in
            let x = CGFloat((a >> s) & 255), y = CGFloat((b >> s) & 255)
            return (x + (y - x) * t) / 255
        }
        return UIColor(red: f(16), green: f(8), blue: f(0), alpha: 1)
    }

    /// Чем выше камера, тем ниже дома: сначала город плоский со следами домов, потом остаются улицы.
    private func level(_ b: Built) {
        let d = look.distance, low = 1 - 0.96 * CityLook.step(d, CityLook.sink)
        b.flat.isHidden = d >= CityLook.plates.upperBound
        b.plates?.isHidden = b.flat.isHidden
        b.tall.isHidden = d >= CityLook.sink.upperBound
        if low < 1 || b.tall.name == "low" { b.tall.simdScale.y = low; b.tall.name = low < 1 ? "low" : nil }
        b.fine?.isHidden = d > 1100
    }

    private var labelSize: Float { look.distance * 0.0235 }

    // MARK: Пальцы

    /// Палец ведёт место, за которое взялся.
    func drag(from a: CGPoint, to b: CGPoint, seconds: Double = 0) {
        hold()
        aim(look.target + at(a) - at(b), seconds: seconds)
    }

    /// Приблизить или отдалить к месту под пальцами; turn — заодно повернуть.
    func zoom(_ k: CGFloat, turn: CGFloat = 0, at p: CGPoint, seconds: Double = 0) {
        hold()
        goal = look.zoomed(Float(k), turn: Float(turn), at: Float(p.x), Float(p.y), Float(size.width), Float(size.height), far: top)
        aim(goal.target, seconds: seconds)
    }

    private func at(_ p: CGPoint) -> Meters { look.ground(Float(p.x), Float(p.y), Float(size.width), Float(size.height)) }

    /// Палец остановил полёт: продолжаем с того, что на экране.
    private func hold() { flight.stop(); goal = look }

    /// Нажали на кружок — подлетаем к его товарам.
    func bunch(at p: CGPoint) -> Bool {
        guard let c = over.bunch(near: at(p), look) else { return false }
        aim(c, look.distance > 5200 ? look.distance / 2.8 : 1150, seconds: 0.8)
        return true
    }

    /// Повернуться так, чтобы дома не закрывали товар: из сторон с лучшим обзором — ближайшая к нынешней.
    func face(_ p: Meters) {
        let near = blocks.values.flatMap(\.bulks).filter { CityShape.length(Meters($0.x, $0.y) - p) < 260 }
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

    /// Есть ли квадрат; full — нужен с объёмными домами.
    func has(_ c: CityCell, full: Bool) -> Bool { blocks[c].map { $0.full || !full } ?? false }

    func want(_ cells: [CityCell]) { wanted = cells }

    /// Поставить готовый квадрат. Видеочип получает детали заранее, поэтому карта под пальцем не замирает.
    func add(_ b: CityBuilt) async {
        let s = b.shapes, flat = SCNNode(), tall = SCNNode()
        let fill = { (n: SCNNode, list: [SCNNode?]) in for c in list { if let c { n.addChildNode(c) } } }
        fill(tall, [CityInk.node(s.houses, ink.roof, shadow: true), CityInk.node(s.trees, ink.tree, shadow: true)])
        fill(flat, [CityInk.node(s.flat, ink.flat), CityInk.node(s.main, ink.main), CityInk.node(s.grand, ink.grand)])
        let fine = CityInk.node(s.fine, ink.flat), plates = CityInk.node(s.plates, ink.plates)
        await ready([flat, tall] + [fine, plates].compactMap { $0 })
        guard !Task.isCancelled, !has(b.cell, full: b.full) else { return }
        let grow = b.full && look.distance < CityLook.sink.lowerBound, built = Built(flat: flat, plates: plates, tall: tall, fine: fine, full: b.full, streets: b.streets, bulks: b.bulks)
        drop(b.cell)
        blocks[b.cell] = built
        fill(land, [flat, tall, fine, plates])
        level(built)
        words.add(b.cell, b.signs, s.digits, digits)
        draw(look)
        guard grow else { return }   // дома вырастают из своих следов
        tall.simdScale.y = 0.05
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.45
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeOut)
        tall.simdScale.y = 1
        SCNTransaction.commit()
    }

    private func ready(_ nodes: [SCNNode]) async {
        guard let view, view.window != nil, !nodes.isEmpty else { return }
        await withCheckedContinuation { c in view.prepare(nodes) { @Sendable _ in c.resume() } }
    }

    /// Далёкие квадраты убираем: в памяти держим только то, что рядом с кадром.
    func keep(_ cells: Set<CityCell>) {
        for c in Array(blocks.keys) where !cells.contains(c) { drop(c); words.remove(c) }
    }

    private func drop(_ c: CityCell) {
        guard let b = blocks.removeValue(forKey: c) else { return }
        for n in [b.flat, b.tall, b.fine, b.plates] { n?.removeFromParentNode() }
    }

    /// Вид издалека: пока его нет, выше домов не поднимаемся — там было бы пусто.
    func set(far f: CityFarShapes?) async {
        let nodes = over.set(f)
        await ready(nodes)
        over.show(nodes)
        words.set(far: f?.signs ?? [])
        labels.set(f?.places ?? [])
        top = f == nil ? CityLook.sink.upperBound : CityLook.far
        draw(look)
    }

    /// Начать заново в другом месте.
    func clear() {
        keep([])
        place([])
        _ = over.set(nil)
        words.set(far: [])
        labels.set([])
        top = CityLook.sink.upperBound
    }

    var streets: [CityStreet] { blocks.values.flatMap(\.streets) }

    // MARK: Товары, человек и путь

    func place(_ list: [CityPlace]) {
        things.forEach { $0.node.removeFromParentNode() }
        things = list.map { CityThing($0, ink) }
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
        let rough = meRough, r = rough ? min(accuracy, 3000) : 15, edge: UInt32 = ink.paint.dark ? 0xFFFFFF : 0x15171C
        if me.childNodes.isEmpty {
            let dot = ink.person()
            dot.simdPosition.y = 1.2
            me.addChildNode(dot)
        }
        let words = rough ? "Вы примерно здесь" : "Вы здесь"
        if meLabel?.name != words {
            meLabel?.removeFromParentNode()
            let n = ink.label(words)
            n.name = words
            n.pivot = SCNMatrix4MakeTranslation(0, -1.08, 0)   // над точкой при любом наклоне, даже сверху
            me.addChildNode(n)
            meLabel = n
        }
        if (meRing?.name).flatMap(Float.init).map({ abs($0 - r) > $0 * 0.2 }) ?? true {
            meRing?.removeFromParentNode()
            let n = ink.circle(edge, radius: r, edge: rough ? 0.4 : 0.6, fill: rough ? 0.04 : 0.1, depth: false)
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
        let n = SCNNode(), g = CityInk.shape(m)
        for (shape, ink) in [(g?.copy() as? SCNGeometry, ink.wayBehind), (g, ink.way)] { if let c = CityInk.node(shape, ink, order: 12) { n.addChildNode(c) } }
        scene.rootNode.addChildNode(n)
        wayNode = n
    }
}

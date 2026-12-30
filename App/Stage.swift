// 무대. 지도의 입체를 만들고, 한 장면마다 자세, 이름표, 상세 판의 자리를 맞춘다.
import QuartzCore
import RealityKit
import SwiftUI
import simd

/// 화면이 보는 것. 바뀌면 무대가 다시 칠한다
@Observable final class Board {
    var focus = Focus()
    var tab = DetailTab.summary
    var trouble: String?
    var cloud = Cloud.aws
}

final class Stage {
    let root = Entity()
    let board = Board()
    private(set) var graph: Graph?
    /// 머리글과 상세 판은 SwiftUI 로 그려 여기 붙인다
    let header = Entity(), detail = Entity(), bar = ModelEntity()
    private(set) var turner = Turner()
    private(set) var placed = false
    let deck = Deck()

    private var shapes: Shapes?
    private let map = Entity(), plates = ModelEntity(), rim = ModelEntity(), slab = Entity(), catcher = Entity()
    private let wires = ModelEntity(), glow = Entity(), ring = ModelEntity(), stem = ModelEntity()
    private var blocks: [String: ModelEntity] = [:], bodies: [String: MeshResource] = [:], lines: [String: MeshResource] = [:]
    private var skin = PhysicallyBasedMaterial()
    private var home = Pose(), fit = Pose.UNIT
    private var solids: [(SIMD3<Float>, Float)] = []
    /// 길을 따라 흐르는 구슬
    private var beads: [(e: ModelEntity, path: [SIMD3<Float>], marks: [Float], shift: Float)] = []
    private var pulses: [ModelEntity] = []
    private var clock: Float = 0, sinceSeat: Float = 9, below = false, veil: Float = 1, quarter = 0
    private var headerAt: SIMD3<Float>?, detailAt: SIMD3<Float>?, side: Float = 1
    private var painted: Focus?
    /// 한 장면에 이 앱이 쓴 때(밀리초)와 장면 사이(밀리초)
    private(set) var costs: [Double] = [], gaps: [Double] = []
    private(set) var triangles = 0, built = 0.0

    init() {
        root.name = "무대"
        setUp()
        open(.aws)
    }
    /// 다른 클라우드의 지도로 바꾼다. 놓은 자리와 돌려 둔 방향, 키운 만큼은 그대로 둔다
    func open(_ cloud: Cloud) {
        guard graph == nil || board.cloud != cloud else { return }
        do {
            let t0 = CACurrentMediaTime(), scene = try CloudScene.load(cloud), g = Graph(scene), s = Shapes(scene)
            for e in blocks.values { e.removeFromParent() }
            blocks = [:]; solids = []; quarter = 0
            painted = nil
            graph = g
            shapes = s
            board.focus = Focus(lens: board.focus.lens)
            let was = fit
            fit = Pose.fit(scene.bounds)
            home.unit = fit
            try build(g, s)
            if placed { turner.set { $0.unit *= fit / was } }
            board.trouble = nil
            built = (CACurrentMediaTime() - t0) * 1000
        } catch {
            board.trouble = "자료를 읽지 못했다: \(error)"
        }
        board.cloud = cloud
    }

    // ── 짓기
    /// 클라우드를 바꿔도 그대로 쓰는 것들
    private func setUp() {
        for (e, n) in [(map, "지도"), (plates, "판"), (rim, "테두리"), (wires, "선"), (glow, "강조"), (ring, "고른 것"), (slab, "바탕"), (catcher, "둘레"), (header, "머리글"), (detail, "상세"), (bar, "막대")] { e.name = n }
        for e in [plates, rim, wires, glow, ring, slab] as [Entity] { map.addChild(e) }
        slab.components.set(InputTargetComponent())
        catcher.components.set(CollisionComponent(shapes: [.generateBox(width: 1, height: 1, depth: 0.01)]))
        catcher.components.set(InputTargetComponent())
        var white = UnlitMaterial(color: .white)
        white.blending = .transparent(opacity: 0.75)
        bar.model = .init(mesh: .generateBox(width: 0.14, height: 0.009, depth: 0.006, cornerRadius: 0.003), materials: [white])
        bar.components.set(CollisionComponent(shapes: [.generateBox(width: 0.2, height: 0.04, depth: 0.03)]))
        bar.components.set(InputTargetComponent())
        bar.components.set(HoverEffectComponent(.highlight(.default)))
        stem.model = .init(mesh: .generateBox(size: 1), materials: [UnlitMaterial(color: UIColor(cgColor: Ink.cg(RGB("#2f6fd0"))))])
        for _ in 0..<40 {
            let e = ModelEntity(mesh: .generateSphere(radius: 0.24), materials: [UnlitMaterial(color: .white)])
            e.isEnabled = false
            glow.addChild(e)
            pulses.append(e)
        }
        for e in [map, catcher, deck.root, header, bar, detail, stem] as [Entity] { root.addChild(e) }
        // 놓을 자리를 알기 전에는 멀리 치워 둔다. 껐다 켜면 시뮬레이터의 화면이 죽은 일이 있다
        root.position.y = -200
        stem.isEnabled = false
        detail.isEnabled = false
        ring.isEnabled = false
    }
    private func build(_ g: Graph, _ s: Shapes) throws {
        let scene = g.scene
        // 색과 기호를 모두 그림 한 장에 먼저 적고, 그다음에 재질을 만든다
        let plate = s.plates(), out = s.outlines(), ringMold = s.ring(RGB("#2f6fd0"))
        var molds: [String: Mold] = [:]
        for n in scene.nodes {
            let looks = Lens.allCases.map { Look.of(n, $0, heat: scene.cfg.heat) } + [Look(tone: .muted)]
            for l in looks where molds[Self.key(n, l)] == nil { molds[Self.key(n, l)] = s.body(scene.kinds[n.kind]!, type: n.type, l) }
        }
        let all = scene.edges.map(\.id), rule = { (e: Edge) in e.src == "rule" }, w = RGB.white
        let wires: [String: Mold] = [
            "infra": s.edges(all, color: w.mix(RGB("#56627f"), 0.9), width: 0.15, dashed: rule), "infra-": s.edges(all, color: w.mix(RGB("#56627f"), 0.35), width: 0.11, dashed: rule),
            "plain": s.edges(all, color: w.mix(RGB("#b3b0a8"), 0.95), width: 0.13), "plain-": s.edges(all, color: w.mix(RGB("#b3b0a8"), 0.45), width: 0.1)
        ]
        for c in Self.INKS { _ = s.atlas.uv(RGB(c)) }
        let tex = try TextureResource(image: s.atlas.image, options: .init(semantic: .color, mipmapsMode: .allocateAndGenerateAll))
        skin.baseColor = .init(tint: .white, texture: .init(tex))
        skin.roughness = 0.75
        skin.metallic = .init(floatLiteral: 0)
        // 어두운 방에서도 색을 알아보게 스스로 조금 밝힌다
        skin.emissiveColor = .init(texture: .init(tex))
        skin.emissiveIntensity = 0.42

        bodies = try molds.reduce(into: [:]) { $0[$1.key] = try $1.value.resource($1.key) }
        lines = try wires.reduce(into: [:]) { $0[$1.key] = try $1.value.resource($1.key) }
        plates.model = .init(mesh: try plate.resource("판"), materials: [skin])
        rim.model = .init(mesh: try out.resource("테두리"), materials: [skin])
        ring.model = .init(mesh: try ringMold.resource("고른 것"), materials: [skin])
        let b = scene.bounds
        slab.components.set(CollisionComponent(shapes: [.generateBox(width: b.w, height: 0.6, depth: b.h)]))
        for e in [plates, rim, self.wires, glow, ring] as [Entity] { e.position = -s.mid }
        slab.position = [0, below ? 6 : 0.4 - s.mid.y, 0]

        for n in scene.nodes {
            let k = scene.kinds[n.kind]!, e = ModelEntity(), foot = s.foot(n)
            e.name = "자원"
            e.position = foot - s.mid
            e.components.set(CollisionComponent(shapes: [.generateBox(width: 1.8, height: k.height + 0.5, depth: 1.8).offsetBy(translation: [0, k.height / 2, 0])]))
            e.components.set(InputTargetComponent())
            e.components.set(HoverEffectComponent(.highlight(.default)))
            e.components.set(NodeTag(id: n.id))
            var a = AccessibilityComponent()
            a.isAccessibilityElement = true
            a.label = "\(n.name), \(k.label)"
            a.traits = .button
            a.systemActions = [.activate]
            e.components.set(a)
            map.addChild(e)
            blocks[n.id] = e
            solids.append((foot + [0, k.height / 2, 0], 0.95))
        }
        let shown = scene.nodes.reduce(0) { $0 + (molds[Self.key($1, Look.of($1, .infra, heat: scene.cfg.heat))]?.triangles ?? 0) }
        triangles = plate.triangles + out.triangles + wires["infra"]!.triangles + shown
        paint()
    }
    private static let INKS = ["#7b61d8", "#2f6fd0", "#d6293f", "#e5711f"]
    private static func key(_ n: Node, _ l: Look) -> String { "\(n.kind)|\(n.type ?? "")|\(l.tone)|\(l.dot ?? "")" }

    // ── 칠하기
    func paint() {
        guard let g = graph, let s = shapes, painted != board.focus else { return }
        let f = board.focus, scene = g.scene, was = painted
        painted = f
        var lit: Set<String>?, up: Set<String> = [], down: Set<String> = []
        if let id = f.selected {
            let a = g.reach(id, up: true), b = g.reach(id, up: false)
            up = a.edges; down = b.edges
            lit = a.nodes.union(b.nodes).union([id])
        }
        for n in scene.nodes {
            guard let e = blocks[n.id] else { continue }
            let look = lit.map { $0.contains(n.id) } ?? true ? Look.of(n, f.lens, heat: scene.cfg.heat) : Look(tone: .muted)
            if let m = bodies[Self.key(n, look)], e.model?.mesh !== m { e.model = .init(mesh: m, materials: [skin]) }
        }
        if let m = lines[(f.lens == .infra ? "infra" : "plain") + (lit == nil ? "" : "-")], wires.model?.mesh !== m { wires.model = .init(mesh: m, materials: [skin]) }

        // 강조하는 선과 그 위를 흐르는 구슬
        for c in Array(glow.children) where !pulses.contains(where: { $0 === c }) { c.removeFromParent() }
        beads = []
        func draw(_ ids: Set<String>, _ c: String, _ w: Float, _ lift: Float, flow: Bool) {
            guard !ids.isEmpty, let m = try? s.edges(ids, color: RGB(c), width: w, lift: lift).resource("강조") else { return }
            glow.addChild(ModelEntity(mesh: m, materials: [skin]))
            guard flow else { return }
            for id in ids.sorted() where beads.count < pulses.count {
                guard let p = s.paths[id] else { continue }
                var marks: [Float] = [0]
                for i in 1..<p.count { marks.append(marks[i - 1] + simd_distance(p[i - 1], p[i])) }
                for k in 0..<min(3, Int(marks.last! / 14) + 1) where beads.count < pulses.count {
                    let e = pulses[beads.count]
                    e.model?.materials = [UnlitMaterial(color: UIColor(cgColor: Ink.cg(RGB(c).mix(.white, 0.35))))]
                    beads.append((e, p, marks, Float(k) * 14))
                }
            }
        }
        if f.selected != nil {
            draw(up, "#7b61d8", 0.3, 0.05, flow: true)
            draw(down.subtracting(up), "#2f6fd0", 0.3, 0.05, flow: true)
        } else if f.lens == .security, !scene.attackPaths.isEmpty {
            let cur = scene.attackPaths[f.attack % scene.attackPaths.count]
            draw(Set(scene.attackPaths.flatMap(\.edges)).subtracting(cur.edges), "#e5711f", 0.22, 0.04, flow: false)
            draw(Set(cur.edges), "#d6293f", 0.42, 0.06, flow: true)
        }
        for (i, e) in pulses.enumerated() { e.isEnabled = i < beads.count }
        if let id = f.selected, let n = g.byId[id] { ring.position = s.foot(n) - s.mid; ring.isEnabled = true } else { ring.isEnabled = false }
        let open = f.selected != nil
        if was?.selected != f.selected { detailAt = nil; side = 0 }
        detail.isEnabled = open
        stem.isEnabled = open
        deck.tags = Tagger.all(g, f, floor: s.floor)
        sinceSeat = 9
    }

    // ── 손
    func select(_ id: String?) {
        guard board.focus.selected != id else { return }
        board.focus.selected = id
        paint()
    }
    func show(_ lens: Lens) { board.focus.lens = lens; board.tab = lens == .cost ? .cost : lens == .security ? .security : .summary; paint() }
    func attack(_ d: Int) {
        guard let n = graph?.scene.attackPaths.count, n > 0 else { return }
        board.focus.attack = (board.focus.attack + d + n) % n
        board.focus.selected = nil
        paint()
    }
    func target(_ e: Entity) -> Grip.Target? {
        if let t = e.components[NodeTag.self] { return .node(t.id) }
        return e === bar ? .bar : e === slab || e === catcher ? .map : nil
    }
    func touch(_ on: [Grip], ended: [Grip], cancelled: [Int], now: Double) {
        switch turner.touch(on, ended: ended, cancelled: cancelled, now: now) {
        case .node(let id): select(board.focus.selected == id ? nil : id)
        case .map: select(nil)
        default: break
        }
    }
    func reset() { turner.go(home) }
    /// 방의 가운데를 다시 잡았다. 다음 장면에 눈앞에 다시 놓는다
    func replace() { placed = false; headerAt = nil; detailAt = nil }
    func script(_ change: (inout Pose) -> Void) { turner.set(change) }

    // ── 한 장면
    func frame(_ dt: Float, head: simd_float4x4) {
        guard let g = graph, let s = shapes else { return }
        let t0 = CACurrentMediaTime()
        let eye = SIMD3(head.columns.3.x, head.columns.3.y, head.columns.3.z)
        if !placed {
            home = Pose.home(eye: eye, forward: -SIMD3(head.columns.2.x, head.columns.2.y, head.columns.2.z))
            home.unit = fit
            turner.place(home)
            placed = true
            root.position = .zero
        }
        turner.step(dt)
        clock += dt
        let p = turner.pose, rot = p.rotation, u = p.unit
        map.transform = Transform(scale: SIMD3(repeating: u), rotation: rot, translation: p.center)
        let toRoom = { (c: SIMD3<Float>) in p.center + rot.act((c - s.mid) * u) }
        let back = rot.inverse, eyeCell = back.act(eye - p.center) / u + s.mid

        // 밑에서 올려다보면 판을 비쳐 보이게 해 위에 선 자원이 보인다
        let was = below
        below = eyeCell.y < (below ? 1.2 : -0.6)
        if below != was { slab.position.y = below ? 6 : 0.4 - s.mid.y; sinceSeat = 9 }
        let goal: Float = below ? 0.3 : 1
        if veil != goal {
            veil = abs(goal - veil) < 0.01 ? goal : veil + (goal - veil) * (1 - exp(-dt * 10))
            if veil == 1 { plates.components.remove(OpacityComponent.self) } else { plates.components.set(OpacityComponent(opacity: veil)) }
        }
        // 윗면의 글자는 90도 단위로 보는 사람 쪽에 바로 선다
        let q = atan2(eyeCell.x - s.mid.x, eyeCell.z - s.mid.z) / (.pi / 2)
        if abs(q - Float(quarter)) > 0.6, abs(abs(q - Float(quarter)) - 4) > 0.6 {
            quarter = Int(q.rounded())
            let r = simd_quatf(angle: Float(quarter) * .pi / 2, axis: [0, 1, 0])
            for e in blocks.values { e.orientation = r }
        }
        for b in beads {
            let len = b.marks.last!, at = (clock * 5 + b.shift).truncatingRemainder(dividingBy: max(14, len) + 2)
            guard at < len, let i = b.marks.firstIndex(where: { $0 > at }), i > 0 else { b.e.position = b.path[0]; b.e.scale = .zero; continue }
            b.e.scale = .one
            b.e.position = b.path[i - 1] + (b.path[i] - b.path[i - 1]) * ((at - b.marks[i - 1]) / max(1e-4, b.marks[i] - b.marks[i - 1])) + [0, 0.12, 0]
        }

        // 눈에서 본 틀. 지도의 가운데를 앞으로 삼는다
        let far = simd_distance(p.center, eye), front = simd_normalize(p.center - eye), rightDir = simd_normalize(simd_cross(front, [0, 1, 0])), upDir = simd_cross(rightDir, front)
        let R = simd_length(SIMD2(s.scene.bounds.w, s.scene.bounds.h)) / 2 * u
        catcher.position = p.center + front * (R + 0.05)
        catcher.orientation = simd_quatf(simd_float3x3(rightDir, upDir, -front))
        catcher.scale = [R * 2.6 * (far + R) / far, R * 2.6 * (far + R) / far, 1]

        layHeader(eye, p, s, toRoom, dt)
        if let id = board.focus.selected, let n = g.byId[id] { layDetail(n, eye, front, rightDir, upDir, s, toRoom, dt) }

        sinceSeat += dt
        if sinceSeat > 0.12 {
            sinceSeat = 0
            let level = simd_normalize(simd_cross([0, 1, 0], rightDir)), look = Eye(at: eye, right: rightDir, up: [0, 1, 0], front: level), e = Eye(at: eyeCell, right: back.act(rightDir), up: back.act([0, 1, 0]), front: back.act(level))
            var out: [SIMD4<Float>] = []
            func block(_ at: SIMD3<Float>?, _ w: Float, _ h: Float) { // 미터로 적은 판의 반너비, 반높이
                guard let at, let v = look.see(at) else { return }
                let a = w / v.z * Eye.widen(v.y), b = h / v.z
                out.append([v.x - a, v.y - b, v.x + a, v.y + b])
            }
            block(headerAt, 0.31 * header.scale.x, 0.096 * header.scale.x)
            if board.focus.selected != nil { block(detailAt, Self.CARD.x / 2 * detail.scale.x, Self.CARD.y / 2 * detail.scale.x) }
            deck.seat(eye: e, below: below, blocks: solids, plates: s.scene.plates, keepOut: out)
        }
        deck.step(dt, eye: eye, to: toRoom)
        costs.append((CACurrentMediaTime() - t0) * 1000)
        gaps.append(Double(dt) * 1000)
    }
    func forgetCosts() { costs = []; gaps = [] }

    private func face(_ e: Entity, _ at: SIMD3<Float>, _ eye: SIMD3<Float>, _ scale: Float) {
        let z = simd_normalize(eye - at), x = simd_normalize(simd_cross([0, 1, 0], z))
        e.transform = Transform(scale: SIMD3(repeating: scale), rotation: simd_quatf(simd_float3x3(x, simd_cross(z, x), z)), translation: at)
    }
    /// 머리글은 지도의 위쪽에 뜬다. 지도가 커져 눈높이를 덮으면 그 앞으로 나온다
    private func layHeader(_ eye: SIMD3<Float>, _ p: Pose, _ s: Shapes, _ toRoom: (SIMD3<Float>) -> SIMD3<Float>, _ dt: Float) {
        let b = s.scene.bounds
        var top: Float = -1.2
        for x in [b.x, b.x + b.w] { for z in [b.y, b.y + b.h] { for y in [Float(0), 3] {
            let d = toRoom([x, y, z]) - eye
            top = max(top, atan2(d.y, max(0.12, hypot(d.x, d.z))))
        } } }
        let want = top + 9.5 * RAD, a = min(15 * RAD, max(-6 * RAD, want)), flat = SIMD3(p.center.x - eye.x, 0, p.center.z - eye.z), away = max(0.05, simd_length(flat))
        let r: Float = want > a ? 0.62 : min(1.3, max(0.75, away)), goal = eye + (flat / away * cos(a) + [0, sin(a), 0]) * r
        let now = headerAt.map { $0 + (goal - $0) * (1 - exp(-dt * 7)) } ?? goal
        headerAt = now
        face(header, now, eye, simd_distance(now, eye) * 0.95)
        face(bar, now + header.orientation.act([0, -0.088 * header.scale.x, 0]), eye, header.scale.x)
    }
    /// 상세 판의 크기(미터, 1m 앞에서)
    static let CARD = SIMD2<Float>(440, 560) / 1360
    /// 상세 판은 고른 자원의 바깥쪽 옆에 서고, 가는 줄로 이어진다
    private func layDetail(_ n: Node, _ eye: SIMD3<Float>, _ front: SIMD3<Float>, _ right: SIMD3<Float>, _ up: SIMD3<Float>, _ s: Shapes, _ toRoom: (SIMD3<Float>) -> SIMD3<Float>, _ dt: Float) {
        let tip = toRoom(s.foot(n) + [0, (s.scene.kinds[n.kind]?.height ?? 1) * 0.6, 0]), d = tip - eye, z = max(0.2, simd_dot(d, front)), x = simd_dot(d, right) / z, y = simd_dot(d, up) / z
        let half = Self.CARD / 2, reach = half.x + 0.09
        if side == 0 || x * side < -0.18 { side = x >= 0 ? 1 : -1 }
        // 바깥쪽에 설 자리가 없으면 안쪽에 선다. 고른 자원을 덮지 않는다
        if x * side + reach > 0.62 { side = -side }
        let r: Float = min(0.85, max(0.45, z * 0.88))
        let cx = min(0.62, max(-0.62, x + side * reach)), cy = min(0.2, max(-0.2, y + 0.1))
        let goal = eye + (front + right * cx + up * cy) * r
        let now = detailAt.map { $0 + (goal - $0) * (1 - exp(-dt * 9)) } ?? goal
        detailAt = now
        face(detail, now, eye, simd_distance(now, eye))
        // 판의 가까운 옆 모서리에서 자원까지 잇는 줄
        let edge = now + detail.orientation.act([-side * half.x, min(half.y * 0.8, max(-half.y * 0.8, 0)), 0] * detail.scale.x), v = tip - edge, len = max(0.001, simd_length(v))
        stem.transform = Transform(scale: [0.0016, 0.0016, len], rotation: simd_quatf(from: [0, 0, 1], to: v / len), translation: edge + v / 2)
    }

    /// 지금의 모습을 한 줄로
    var report: String {
        let p = turner.pose, c = costs.sorted(), q = gaps.sorted()
        func at(_ a: [Double], _ k: Double) -> String { a.isEmpty ? "-" : String(format: "%.2f", a[min(a.count - 1, Int(Double(a.count) * k))]) }
        return "\(board.cloud.label) 보기 \(board.focus.lens.rawValue) 고른 것 \(board.focus.selected.flatMap { graph?.byId[$0]?.name } ?? "-") 좌우 \(Int(wrap(p.yaw) / RAD)) 위아래 \(Int(p.pitch / RAD)) 크기 \(String(format: "%.2f", p.unit / fit)) 가운데 \(String(format: "%.2f,%.2f,%.2f", p.center.x, p.center.y, p.center.z)) 밑 \(below) 이름표 \(deck.count) 세모 \(triangles) 짓기 \(Int(built))ms 장면 \(c.count) 셈(ms) 중간 \(at(c, 0.5)) 95% \(at(c, 0.95)) 끝 \(at(c, 0.999)) 사이(ms) 중간 \(at(q, 0.5)) 95% \(at(q, 0.95)) 끝 \(at(q, 0.999))"
    }
}

nonisolated struct NodeTag: Component { let id: String }

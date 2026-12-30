// 이름표 한 장. 불투명한 종이에 적는다. 뒤가 밝은 벽이든 어두운 방이든 읽힌다.
import CoreGraphics
import CoreText
import RealityKit
import UIKit
import simd

/// 이름표의 그림. 크기는 윗줄 글자 한 자의 높이(em)를 1로 센다
final class Paper {
    let mesh: MeshResource, material: UnlitMaterial
    let size: SIMD2<Float>
    static let DOTS: CGFloat = 60
    private static var kept: [Int: SIMD2<Float>] = [:]

    private struct Run { let line: CTLine; let w: CGFloat; let bg: String? }
    private static func runs(_ t: Tag) -> (head: [Run], sub: [Run], size: CGSize) {
        func run(_ p: Tag.Piece, _ em: CGFloat, _ w: UIFont.Weight) -> Run { let l = Ink.line(p.text, em * DOTS, w, Ink.cg(RGB(p.fg)), mono: t.shape == .port); return Run(line: l, w: Ink.width(l) / DOTS, bg: p.bg) }
        let head = t.head.enumerated().map { run($1, 1, t.head.count > 1 && $0 == 0 ? .medium : t.shape == .name || t.shape == .port ? .semibold : .bold) }
        let sub = t.sub.map { run($0, 0.9, .bold) }
        let w1 = head.reduce(0) { $0 + $1.w } + 1, w2 = sub.reduce(0) { $0 + $1.w + ($1.bg == nil ? 0.3 : 1.0) } + 0.6
        return (head, sub, CGSize(width: max(w1, sub.isEmpty ? 0 : w2), height: sub.isEmpty ? 1.6 : 3.05))
    }
    static func measure(_ t: Tag) -> SIMD2<Float> {
        let k = t.face.hashValue
        if let s = kept[k] { return s }
        let s = runs(t).size, v = SIMD2(Float(s.width), Float(s.height))
        kept[k] = v
        return v
    }

    init?(_ t: Tag) {
        let r = Self.runs(t), D = Self.DOTS, W = Int((r.size.width * D).rounded(.up)), H = Int((r.size.height * D).rounded(.up))
        guard let c = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: Ink.space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let wide = CGFloat(W), high = CGFloat(H), top = 1.6 * D
        c.setFillColor(CGColor(gray: 1, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: wide, height: high))
        c.setFillColor(Ink.cg(RGB(t.bg)))
        c.fill(CGRect(x: 0, y: high - top, width: wide, height: top))
        var x = (wide - r.head.reduce(0) { $0 + $1.w } * D) / 2
        for q in r.head { c.textPosition = CGPoint(x: x, y: high - top / 2 - 0.36 * D); CTLineDraw(q.line, c); x += q.w * D }
        if !r.sub.isEmpty {
            let gap = 0.3 * D, mid = (high - top) / 2
            x = (wide - r.sub.reduce(0) { $0 + $1.w * D + ($1.bg == nil ? 0 : 0.7 * D) } - gap * CGFloat(r.sub.count - 1)) / 2
            for q in r.sub {
                let pad = q.bg == nil ? 0 : 0.35 * D
                if let bg = q.bg {
                    c.setFillColor(Ink.cg(RGB(bg)))
                    c.addPath(CGPath(roundedRect: CGRect(x: x, y: mid - 0.58 * D, width: q.w * D + pad * 2, height: 1.16 * D), cornerWidth: 0.25 * D, cornerHeight: 0.25 * D, transform: nil))
                    c.fillPath()
                }
                c.textPosition = CGPoint(x: x + pad, y: mid - 0.33 * D)
                CTLineDraw(q.line, c)
                x += q.w * D + pad * 2 + gap
            }
        }
        guard let img = c.makeImage(), let tex = try? TextureResource(image: img, options: .init(semantic: .color, mipmapsMode: .allocateAndGenerateAll)) else { return nil }
        size = [Float(r.size.width), Float(r.size.height)]
        guard let mesh = try? Self.sheet(size, tail: t.shape != .port) else { return nil }
        self.mesh = mesh
        var m = UnlitMaterial(applyPostProcessToneMap: false)
        m.color = .init(tint: .white, texture: .init(tex))
        m.faceCulling = .none
        material = m
    }
    /// 모서리가 둥근 판과 아래의 뾰족한 꼬리. 꼬리의 끝이 (0,0) 이다. 불투명하므로 뒤의 것과 섞이는 차례를 걱정하지 않는다
    static let TAIL: Float = 0.45
    private static func sheet(_ s: SIMD2<Float>, tail: Bool) throws -> MeshResource {
        var m = Mold()
        let y0 = tail ? TAIL : 0, q = Mold.rounded(Rect(x: -s.x / 2, y: y0, w: s.x, h: s.y), 0.3), n = V3(0, 0, 1)
        func uv(_ p: V2) -> V2 { [(p.x + s.x / 2) / s.x, (p.y - y0) / s.y] }
        for i in 1..<(q.count - 1) { m.tri(([q[0].x, q[0].y, 0], [q[i].x, q[i].y, 0], [q[i + 1].x, q[i + 1].y, 0]), (n, n, n), (uv(q[0]), uv(q[i]), uv(q[i + 1]))) }
        if tail { let c = V2(0.5, 0.02); m.tri(([-0.35, y0 + 0.01, 0], [0.35, y0 + 0.01, 0], [0, 0, 0]), (n, n, n), (c, c, c)) }
        return try m.resource("이름표")
    }
}

/// 떠 있는 이름표들. 자리가 바뀌면 미끄러져 가고, 나타나고 사라질 때는 자라고 줄어든다
final class Deck {
    let root = Entity()
    private final class Slip {
        var tag: Tag
        let e = ModelEntity()
        var spot: SIMD3<Float>, goal: SIMD3<Float>
        var depth: Float, deep: Float
        var show: Float = 0
        var want = true
        var face = 0
        init(_ t: Tag, _ s: Seating.Seat) { tag = t; spot = s.spot; goal = s.spot; depth = s.depth; deep = s.depth }
    }
    private var slips: [String: Slip] = [:]
    private var papers: [Int: Paper] = [:]
    var tags: [Tag] = [] { didSet { sizes = tags.map(Self.span) } }
    private var sizes: [SIMD2<Float>] = []
    var count: Int { slips.values.filter(\.want).count }
    var names: [String] { slips.values.filter(\.want).map { $0.tag.head.map(\.text).joined() }.sorted() }

    /// 글자 한 자의 높이(라디안쯤). 1m 앞에서 1.1cm 다
    static func em(_ t: Tag) -> Float { switch t.shape { case .chip: 0.0102; case .pin: 0.0102; case .name: 0.0102; case .port: 0.0088 } }
    private static func span(_ t: Tag) -> SIMD2<Float> { (Paper.measure(t) + [0, t.shape == .port ? 0 : Paper.TAIL]) * em(t) }

    func seat(eye: Eye, below: Bool, blocks: [(SIMD3<Float>, Float)], plates: [Plate], keepOut: [SIMD4<Float>]) {
        let shown = slips.filter { $0.value.want }.mapValues(\.goal)
        let seats = Seating.seat(tags, size: { self.sizes[$0] }, eye: eye, below: below, blocks: blocks, plates: plates, shown: shown, keepOut: keepOut)
        for s in slips.values { s.want = false }
        for s in seats {
            let t = tags[s.tag]
            if let o = slips[t.key] { o.tag = t; o.goal = s.spot; o.deep = s.depth; o.want = true } else { slips[t.key] = Slip(t, s) }
        }
    }
    /// 한 장면. 이름표는 저마다 눈을 보고 바로 선다. to 는 칸에서 방으로 옮기는 셈이다
    func step(_ dt: Float, eye: SIMD3<Float>, to: (SIMD3<Float>) -> SIMD3<Float>) {
        let k = 1 - exp(-dt * 12)
        var left = 3
        for (key, s) in slips {
            let face = s.tag.face.hashValue
            if s.want, s.face != face {
                if papers[face] == nil {
                    guard left > 0 else { continue } // 한꺼번에 그리면 끊긴다
                    left -= 1
                    papers[face] = Paper(s.tag)
                }
                guard let p = papers[face] else { continue }
                s.e.model = ModelComponent(mesh: p.mesh, materials: [p.material])
                s.face = face
                if s.e.parent == nil { root.addChild(s.e) }
            }
            s.show = min(1, max(0, s.show + (s.want ? dt : -dt) / 0.16))
            if s.show == 0, !s.want { s.e.removeFromParent(); slips[key] = nil; continue }
            s.spot += (s.goal - s.spot) * k
            s.depth += (s.deep - s.depth) * k
            let p = to(s.spot), at = eye + (p - eye) * s.depth, d = eye - at, far = simd_length(d)
            guard far > 0.05 else { continue }
            let z = d / far, x = simd_normalize(simd_cross([0, 1, 0], abs(z.y) > 0.98 ? [0, 0, 1] : z)), y = simd_cross(z, x)
            s.e.setTransformMatrix(simd_float4x4(columns: (SIMD4(x, 0), SIMD4(y, 0), SIMD4(z, 0), SIMD4(at, 1))) * simd_float4x4(diagonal: { let q = Self.em(s.tag) * far * max(0.01, s.show * (2 - s.show)); return [q, q, q, 1] }()), relativeTo: nil)
        }
    }
}

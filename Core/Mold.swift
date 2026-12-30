// 그물을 짓는다. 좌표는 지도의 칸이고 x 는 오른쪽, y 는 위, z 는 지도의 아래쪽(보는 사람 쪽)이다.
import Foundation
import RealityKit
import simd

typealias V2 = SIMD2<Float>
typealias V3 = SIMD3<Float>

nonisolated struct Mold: Sendable {
    private(set) var pos: [V3] = [], nrm: [V3] = [], uv: [V2] = [], idx: [UInt32] = []
    var triangles: Int { idx.count / 3 }

    mutating func tri(_ p: (V3, V3, V3), _ n: (V3, V3, V3), _ t: (V2, V2, V2)) {
        let i = UInt32(pos.count), face = simd_cross(p.1 - p.0, p.2 - p.0)
        guard simd_length_squared(face) > 1e-14 else { return }
        pos += [p.0, p.1, p.2]; nrm += [n.0, n.1, n.2]; uv += [t.0, t.1, t.2]
        // 바깥을 보게 감는 쪽을 맞춘다
        idx += simd_dot(face, n.0 + n.1 + n.2) >= 0 ? [i, i + 1, i + 2] : [i, i + 2, i + 1]
    }
    mutating func quad(_ a: V3, _ b: V3, _ c: V3, _ d: V3, _ n: V3, _ t: V2) {
        tri((a, b, c), (n, n, n), (t, t, t)); tri((a, c, d), (n, n, n), (t, t, t))
    }
    /// 그림을 붙인 네모. u 는 그림의 오른쪽, v 는 그림의 위쪽이다
    mutating func decal(_ at: V3, _ u: V3, _ v: V3, _ r: SIMD4<Float>) {
        let n = simd_normalize(simd_cross(u, v)), a = at - u - v, b = at + u - v, c = at + u + v, d = at - u + v
        tri((a, b, c), (n, n, n), ([r.x, r.y], [r.z, r.y], [r.z, r.w])); tri((a, c, d), (n, n, n), ([r.x, r.y], [r.z, r.w], [r.x, r.w]))
    }
    mutating func add(_ m: Mold, at o: V3 = .zero) {
        let i = UInt32(pos.count)
        pos += m.pos.map { $0 + o }; nrm += m.nrm; uv += m.uv; idx += m.idx.map { $0 + i }
    }

    /// 볼록한 밑그림을 z0 에서 z1 까지 세운다. 모서리는 둥글린다. top 은 윗면이 밑면의 몇 배인가
    mutating func solid(_ raw: [V2], _ z0: Float, _ z1: Float, _ side: V2, _ lid: V2, top k: Float = 1, bevel: Float = 0.045) {
        let n = raw.count, h = z1 - z0, b = min(bevel, h * 0.3), mid = raw.reduce(.zero, +) / Float(n)
        // 시계 반대 방향으로 맞춘다. 그래야 바깥 방향이 정해진다
        var area: Float = 0
        for i in 0..<n { let a = raw[i], c = raw[(i + 1) % n]; area += a.x * c.y - c.x * a.y }
        let base: [V2] = area < 0 ? raw.reversed() : raw
        let out: [V2] = (0..<n).map { i -> V2 in let d: V2 = base[(i + 1) % n] - base[i]; return simd_normalize(V2(d.y, -d.x)) }
        // 꼭짓점을 안쪽으로 미는 방향. 두 변에서 같은 거리만큼 물러난다
        let miter: [V2] = (0..<n).map { i -> V2 in
            let a: V2 = out[(i + n - 1) % n], c: V2 = out[i], k: Float = 1 / max(0.3, 1 + simd_dot(a, c))
            return (a + c) * k
        }
        // 비스듬히 벌어진 옆면은 그만큼 아래를 본다
        let lean = k == 1 ? 0 : simd_dot(base[0] - mid, out[0]) * (k - 1) / h
        // 옆에서 본 윤곽: 얼마나 물러나나, 높이, 위를 보는 정도(도)
        typealias Step = (inset: Float, z: Float, up: Float)
        var steps: [Step] = [(0, 0, 0), (0, h, 0)]
        if b > 0.004 {
            let c: Float = b * 0.293
            let low: [Step] = [(b, 0, -90), (c, c, -45), (0, b, 0)], high: [Step] = [(0, h - b, 0), (c, h - c, 45), (b, h, 90)]
            steps = low + high
        }
        func point(_ i: Int, _ s: Step) -> V3 {
            let p = mid + (base[i] - miter[i] * s.inset - mid) * (1 + (k - 1) * s.z / h)
            return [p.x, z0 + s.z, p.y]
        }
        func normal(_ d: V2, _ up: Float) -> V3 { let a = up * .pi / 180; return simd_normalize(V3(d.x * cos(a), sin(a) - lean * cos(a), d.y * cos(a))) }
        for i in 0..<n {
            let j = (i + 1) % n, prev = out[(i + n - 1) % n], next = out[j], me = out[i]
            // 이웃한 면과 40도 안쪽으로 꺾이면 둥근 면으로 본다
            let na = simd_dot(prev, me) > 0.766 ? simd_normalize(prev + me) : me, nb = simd_dot(next, me) > 0.766 ? simd_normalize(next + me) : me
            for s in 1..<steps.count {
                let lo = steps[s - 1], hi = steps[s], a = point(i, lo), c = point(j, lo), d = point(j, hi), e = point(i, hi)
                let t = lo.up >= 45 ? lid : side
                tri((a, c, d), (normal(na, lo.up), normal(nb, lo.up), normal(nb, hi.up)), (t, t, t))
                tri((a, d, e), (normal(na, lo.up), normal(nb, hi.up), normal(na, hi.up)), (t, t, t))
            }
        }
        for i in 1..<(n - 1) {
            let u = V3(0, 1, 0), hi = steps.last!, lo = steps[0]
            tri((point(0, hi), point(i, hi), point(i + 1, hi)), (u, u, u), (lid, lid, lid))
            tri((point(0, lo), point(i, lo), point(i + 1, lo)), (-u, -u, -u), (side, side, side))
        }
    }
    /// 꺾인 길을 따라가는 네모난 막대. dash 는 (그은 길이, 뗀 길이)다
    mutating func bar(_ pts: [V3], _ w: Float, _ h: Float, _ t: V2, dash: V2? = nil) {
        var left = dash?.x ?? .infinity, on = true
        for i in 1..<max(1, pts.count) {
            let a = pts[i - 1], b = pts[i], len = simd_distance(a, b)
            guard len > 1e-5 else { continue }
            let d = (b - a) / len
            var at: Float = 0
            while at < len - 1e-5 {
                let go = min(left, len - at)
                if on { rod(a + d * (at - (at == 0 ? w * 0.4 : 0)), a + d * (at + go + (at + go >= len - 1e-5 ? w * 0.4 : 0)), w, h, t) }
                at += go
                left -= go
                if let dash, left <= 1e-5 { on.toggle(); left = on ? dash.x : dash.y }
            }
        }
    }
    private mutating func rod(_ a: V3, _ b: V3, _ w: Float, _ h: Float, _ t: V2) {
        let d = simd_normalize(b - a), flat = abs(d.y) < 0.9
        let r = simd_normalize(simd_cross(d, flat ? [0, 1, 0] : [1, 0, 0])), u = simd_cross(r, d), x = r * w / 2, y = u * (flat ? h : w) / 2
        quad(a - x + y, a + x + y, b + x + y, b - x + y, u, t); quad(a - x - y, a + x - y, b + x - y, b - x - y, -u, t)
        quad(a + x - y, a + x + y, b + x + y, b + x - y, r, t); quad(a - x - y, a - x + y, b - x + y, b - x - y, -r, t)
        quad(a - x - y, a + x - y, a + x + y, a - x + y, -d, t); quad(b - x - y, b + x - y, b + x + y, b - x + y, d, t)
    }
    /// 바닥에 누운 화살촉
    mutating func head(_ at: V3, _ dir: V2, _ size: Float, _ t: V2) {
        let d = V3(dir.x, 0, dir.y), r = V3(-dir.y, 0, dir.x) * size * 0.55, up = V3(0, size * 0.35, 0), back = at - d * size
        let rim = [back + r, back + up, back - r, back - up * 0.4]
        for i in 0..<4 {
            let a = rim[i], b = rim[(i + 1) % 4], n = simd_normalize((a + b) / 2 - back + d * 0.2 * size)
            tri((at, a, b), (n, n, n), (t, t, t))
        }
        quad(rim[0], rim[1], rim[2], rim[3], -d, t)
    }
    mutating func ball(_ at: V3, _ r: Float, _ t: V2, _ m: Int = 12) {
        func p(_ i: Int, _ j: Int) -> V3 { let a = Float(i) / Float(m) * 2 * .pi, b = Float(j) / Float(m / 2) * .pi; return [sin(b) * cos(a), cos(b), sin(b) * sin(a)] }
        for i in 0..<m { for j in 0..<(m / 2) {
            let a = p(i, j), b = p(i + 1, j), c = p(i + 1, j + 1), d = p(i, j + 1)
            tri((at + a * r, at + b * r, at + c * r), (a, b, c), (t, t, t)); tri((at + a * r, at + c * r, at + d * r), (a, c, d), (t, t, t))
        } }
    }
    @MainActor func resource(_ name: String) throws -> MeshResource {
        var d = MeshDescriptor(name: name)
        d.positions = .init(pos); d.normals = .init(nrm); d.textureCoordinates = .init(uv); d.primitives = .triangles(idx)
        return try .generate(from: [d])
    }

    static func box(_ w: Float, _ d: Float, _ x: Float = 0, _ y: Float = 0) -> [V2] { [[x - w / 2, y - d / 2], [x + w / 2, y - d / 2], [x + w / 2, y + d / 2], [x - w / 2, y + d / 2]] }
    static func rounded(_ r: Rect, _ radius: Float, grow g: Float = 0) -> [V2] {
        let w = r.w + g * 2, h = r.h + g * 2, q = min(radius, w / 2, h / 2)
        return [(w - q, h - q, 0), (q, h - q, 90), (q, q, 180), (w - q, q, 270)].flatMap { cx, cy, a in
            (0...5).map { i in let t = (Float(a) + Float(i) * 18) * .pi / 180; return V2(r.x - g + cx + cos(t) * q, r.y - g + cy + sin(t) * q) }
        }
    }
}

/// 지도의 모양. 판의 층계를 알고, 자원과 판과 선의 그물을 짓는다
final class Shapes {
    let scene: CloudScene
    let atlas = Atlas()
    /// 지도의 한가운데(칸). 여기가 돌리는 가운데다
    let mid: V3
    private let levels: [(r: Rect, z: Float)]
    /// 선을 따라가는 입체의 길
    private(set) var paths: [String: [V3]] = [:]

    init(_ s: CloudScene) {
        scene = s
        mid = [s.bounds.x + s.bounds.w / 2, 0.9, s.bounds.y + s.bounds.h / 2]
        levels = s.plates.map { ($0.rect, $0.top) }.sorted { $0.1 > $1.1 }
        for e in s.edges where e.route.pts.count > 1 { paths[e.id] = climb(e.route.pts.map { V2($0[0], $0[1]) }) }
    }
    /// 그 자리에서 가장 위에 있는 판의 높이
    func floor(_ x: Float, _ y: Float) -> Float {
        for (r, z) in levels where x >= r.x - 1e-4 && y >= r.y - 1e-4 && x <= r.x + r.w + 1e-4 && y <= r.y + r.h + 1e-4 { return z }
        return 0
    }
    /// 자원이 선 자리(칸)
    func foot(_ n: Node) -> V3 { [n.pos.x, floor(n.pos.x, n.pos.y), n.pos.y] }

    /// 평면의 길을 판의 층계를 오르내리는 입체의 길로 바꾼다
    func climb(_ v: [V2]) -> [V3] {
        var soft = [v[0]]
        for i in 1..<max(1, v.count - 1) {
            let a = v[i - 1], b = v[i], c = v[i + 1], l1 = simd_distance(a, b), l2 = simd_distance(b, c), r = min(0.42, l1 / 2, l2 / 2)
            guard r >= 0.03 else { soft.append(b); continue }
            let p = b + (a - b) / l1 * r, q = b + (c - b) / l2 * r
            for j in 0...4 { let t = Float(j) / 4, u = 1 - t; soft.append(u * u * p + 2 * u * t * b + t * t * q) }
        }
        soft.append(v[v.count - 1])
        var out: [V3] = []
        func put(_ p: V2, _ z: Float) { let q = V3(p.x, z, p.y); if out.last.map({ simd_distance($0, q) > 1e-4 }) ?? true { out.append(q) } }
        for i in 1..<soft.count {
            let a = soft[i - 1], d = soft[i] - a
            var ts: [Float] = [0, 1]
            for (r, _) in levels {
                if abs(d.x) > 1e-7 { for e in [r.x, r.x + r.w] { let t = (e - a.x) / d.x; if t > 0, t < 1 { ts.append(t) } } }
                if abs(d.y) > 1e-7 { for e in [r.y, r.y + r.h] { let t = (e - a.y) / d.y; if t > 0, t < 1 { ts.append(t) } } }
            }
            ts.sort()
            for j in 1..<ts.count where ts[j] - ts[j - 1] > 1e-6 {
                let m = a + d * (ts[j] + ts[j - 1]) / 2, z = floor(m.x, m.y) + 0.05
                put(a + d * ts[j - 1], z); put(a + d * ts[j], z)
            }
        }
        return out
    }

    // ── 판
    func plates() -> Mold {
        var m = Mold()
        for p in scene.plates {
            let st = PlateStyle.of(p.level, line: scene.levelColors[p.level]?.line ?? "#999999"), thick = p.depth > 0 ? Plate.STEP : Plate.STEP + 0.12
            m.solid(Mold.rounded(p.rect, p.level == "account" ? 0.5 : 0.35), p.top - thick, p.top, atlas.uv(st.side), atlas.uv(st.face), bevel: 0.03)
        }
        for n in scene.nodes {
            let f = foot(n)
            guard f.y > 0, let on = scene.plates.filter({ abs($0.top - f.y) < 1e-3 && $0.rect.x <= f.x && $0.rect.x + $0.rect.w >= f.x && $0.rect.y <= f.z && $0.rect.y + $0.rect.h >= f.z }).first else { continue }
            let st = PlateStyle.of(on.level, line: scene.levelColors[on.level]?.line ?? "#999999")
            m.decal(f + [0, 0.02, 0], [1.02, 0, 0], [0, 0, -1.02], atlas.shadow(on: st.face))
        }
        return m
    }
    func outlines() -> Mold {
        var m = Mold()
        for p in scene.plates {
            let st = PlateStyle.of(p.level, line: scene.levelColors[p.level]?.line ?? "#999999"), q = Mold.rounded(p.rect, p.level == "account" ? 0.5 : 0.35).map { V3($0.x, p.top + 0.02, $0.y) }
            m.bar(q + [q[0]], p.level == "vpc" ? 0.17 : 0.13, 0.05, atlas.uv(st.line), dash: st.dash ? [0.6, 0.4] : nil)
        }
        return m
    }

    // ── 자원
    func body(_ k: Kind, type: String?, _ look: Look) -> Mold {
        var m = Mold()
        let T = Kind.TALL, tone = look.tone, c = tone.paint(RGB(k.color)), uv = atlas.uv
        for p in k.prisms {
            let base = p.base.map { V2($0[0], $0[1]) }, side = tone.paint(RGB(p.color))
            m.solid(base, p.z0 * T, p.z1 * T, uv(side), uv(p.topColor.map { tone.paint(RGB($0)) } ?? side), top: p.top ?? 1)
        }
        if k.shape == "box" {
            // 서버: 네 면 아래쪽의 통풍 틈과 상태등
            let slot = uv(tone == .muted ? c.shade(0.86) : c.mix(RGB("#2b3a63"), 0.72)), led = uv(tone == .muted ? c.shade(0.72) : tone == .color ? RGB("#2fd08a") : tone.paint(RGB(k.accent), accent: true))
            m.solid(Mold.box(1.175, 1.175), 0.09, 0.16, slot, slot, bevel: 0); m.solid(Mold.box(1.175, 1.175), 0.2, 0.24, slot, slot, bevel: 0)
            for (x, y) in [(0.42, 0.585), (-0.42, -0.585), (0.585, -0.42), (-0.585, 0.42)] as [(Float, Float)] { m.solid(Mold.box(0.09, 0.09, x, y), 0.085, 0.165, led, led, bevel: 0) }
        }
        if k.extra == "rim" { let s = uv(tone.paint(RGB(k.color).shade(0.42))); m.solid(Mold.box(0.86, 0.86), 0.985 * T, 0.995 * T, s, s, bevel: 0) }
        if let r = atlas.glyph(k, type: type, tone: tone), k.extra != "rim" {
            let z = k.glyphZ * T
            m.decal([0, z + 0.008, 0], [0.42, 0, 0], [0, 0, -0.42], r)
            if let (d, y, s) = k.shape == "box" ? (Float(0.592), Float(0.6), Float(0.3)) : k.shape == "cube" ? (0.51, 0.7, 0.38) : nil {
                for i in 0..<4 {
                    let a = Float(i) * .pi / 2, out = V3(sin(a), 0, cos(a)), right = V3(cos(a), 0, -sin(a))
                    m.decal(out * d + [0, y, 0], right * s, [0, s, 0], r)
                }
            }
        }
        if k.extra == "rim", let r = atlas.glyph(k, type: type, tone: tone) {
            // 통은 벌어진 네 옆면에 기호를 붙인다. 위는 비어 있다
            for i in 0..<4 {
                let a = Float(i) * .pi / 2, out = V3(sin(a), 0, cos(a)), right = V3(cos(a), 0, -sin(a)), h = k.prisms[0].z1 * T, slope = (0.31 * 0.72) / h, y: Float = 0.92
                m.decal(out * (0.31 + slope * y + 0.006) + [0, y, 0], right * 0.3, simd_normalize(V3(0, 1, 0) + out * slope) * 0.3, r)
            }
        }
        if let dot = look.dot { m.ball([0, k.height + 0.3, 0], 0.17, uv(RGB(dot))) }
        return m
    }

    // ── 선
    func edges(_ ids: some Sequence<String>, color: RGB, width w: Float, lift: Float = 0, dashed: (Edge) -> Bool = { _ in false }) -> Mold {
        var m = Mold()
        let want = Set(ids), t = atlas.uv(color)
        for e in scene.edges where want.contains(e.id) {
            guard let p = paths[e.id] else { continue }
            let pts = p.map { $0 + [0, lift, 0] }
            m.bar(pts, w, w * 0.55, t, dash: dashed(e) ? [0.5, 0.36] : nil)
            let r = e.route.pts, a = r[r.count - 2], b = r[r.count - 1], d = simd_normalize(V2(b[0] - a[0], b[1] - a[1]))
            m.head([b[0], floor(b[0], b[1]) + 0.06 + lift, b[1]], d, w * 3.4, t)
        }
        return m
    }
    /// 고른 자원의 발치에 두르는 테
    func ring(_ color: RGB) -> Mold {
        var m = Mold()
        let q = Mold.rounded(Rect(x: -0.95, y: -0.95, w: 1.9, h: 1.9), 0.25).map { V3($0.x, 0.06, $0.y) }
        m.bar(q + [q[0]], 0.16, 0.12, atlas.uv(color))
        return m
    }
}

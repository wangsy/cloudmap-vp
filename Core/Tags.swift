// 이름표에 무엇을 적고, 지금 자리에서 어느 것을 보일지 정한다. 눈에서 본 각도로 자리를 잡아 겹치지 않는 것만 남긴다.
import Foundation
import simd

nonisolated struct Tag: Hashable, Sendable {
    enum Shape: Hashable, Sendable { case chip, pin, name, port }
    struct Piece: Hashable, Sendable { var text: String; var fg: String; var bg: String? }
    let key: String
    var shape: Shape
    /// 윗줄. 앞은 보통 굵기, 뒤는 굵게
    var head: [Piece]
    var sub: [Piece] = []
    var bg = "#ffffff"
    var prio: Float
    /// 설 수 있는 자리들(칸)
    var at: [SIMD3<Float>]
    /// 밑에서 볼 때의 자리들
    var under: [SIMD3<Float>] = []
    /// 가리키는 것이 눈에 이만큼(라디안) 이상 크게 보일 때만 나온다. span 은 그것의 크기(칸)다
    var span: Float = 0
    var least: Float = 0
    /// 그림이 같은가
    var face: [AnyHashable] { [shape, head, sub, bg] }

    static func == (a: Tag, b: Tag) -> Bool { a.key == b.key && a.face == b.face && a.prio == b.prio }
    func hash(into h: inout Hasher) { h.combine(key) }
}

/// 지금의 보기와 고른 것
nonisolated struct Focus: Equatable, Sendable {
    var lens = Lens.infra
    var selected: String?
    var attack = 0
}

nonisolated enum Tagger {
    static func cut(_ s: String, _ n: Int) -> String { s.count > n ? s.prefix(n - 1) + "…" : s }

    static func all(_ g: Graph, _ f: Focus, floor: (Float, Float) -> Float) -> [Tag] {
        let s = g.scene, attack = f.lens == .security && !s.attackPaths.isEmpty ? s.attackPaths[f.attack % s.attackPaths.count] : nil
        var out: [Tag] = []
        for p in s.plates {
            let ns = p.members.compactMap { g.byId[$0] }
            guard !ns.isEmpty, let c = s.levelColors[p.level] else { continue }
            var sub: [Tag.Piece] = []
            switch f.lens {
            case .infra:
                if p.level != "cluster" { sub.append(.init(text: "자원 \(ns.count)", fg: "#0b1433")) }
                let off = ns.filter(\.stopped).count
                if off > 0 { sub.append(.init(text: "중지 \(off)", fg: "#ffffff", bg: "#5b6480")) }
            case .cost: sub.append(.init(text: s.money.short(ns.reduce(0) { $0 + $1.cost }) + s.cfg.per, fg: "#0b1433"))
            case .security:
                for sev in Severity.allCases {
                    let k = ns.reduce(0) { $0 + $1.findings.filter { $0.sev == sev }.count }
                    if k > 0, sub.count < 2 { sub.append(.init(text: "\(k) \(sev.label)", fg: "#ffffff", bg: sev.color)) }
                }
            }
            let base: Float = ["cluster": 68, "vpc": 72, "region": 76, "account": 70][p.level] ?? 60, r = p.rect
            let spots: [(Float, Float)] = [(0, 0), (0.5, 0), (1, 0), (1, 0.5), (1, 1), (0.5, 1), (0, 1), (0, 0.5)]
            let pre = p.level == "cluster" ? s.cfg.cluster ?? "oke cluster" : s.cfg.level[p.level] ?? p.level
            out.append(Tag(key: "p:\(p.id)", shape: .chip, head: [.init(text: pre + ":", fg: c.fg), .init(text: cut(p.label, 26), fg: c.fg)], sub: sub, bg: c.bg, prio: base + min(3, Float(ns.count) / 60),
                           at: spots.map { [r.x + r.w * $0.0, p.top, r.y + r.h * $0.1] }, under: spots.map { [r.x + r.w * $0.0, p.top - Plate.STEP, r.y + r.h * $0.1] },
                           span: r.w + r.h, least: p.level == "account" && ns.contains { $0.vpc != nil } ? 0.2 : base > 69 ? 0.1 : 0.22))
        }
        var near: Set<String> = []
        if let id = f.selected { for e in g.upstream(id) { near.insert(e.from) }; for e in g.downstream(id) { near.insert(e.to) } }
        for n in s.nodes {
            guard let k = s.kinds[n.kind] else { continue }
            let mine = n.id == f.selected, lift: Float = mine ? 60 : near.contains(n.id) ? 34 : 0
            let z = floor(n.pos.x, n.pos.y), top = SIMD3<Float>(n.pos.x, z + k.height + 0.35, n.pos.y), low = SIMD3<Float>(n.pos.x, z - 0.35, n.pos.y)
            func add(_ shape: Tag.Shape, _ head: [Tag.Piece], _ sub: [Tag.Piece] = [], bg: String = "#ffffff", prio: Float, least: Float) {
                out.append(Tag(key: "n:\(n.id)", shape: shape, head: head, sub: sub, bg: bg, prio: prio + lift, at: [top], under: [low], span: 1.16, least: lift > 0 ? 0 : least))
            }
            if f.lens == .cost, let h = Heat.of(n.cost, s.cfg.heat) {
                add(.pin, [.init(text: cut(n.name, 24), fg: "#ffffff")], [.init(text: s.money.short(n.cost) + s.cfg.per, fg: h.color)], bg: h.color, prio: 60 + min(38, Float(n.cost / s.cfg.heat[2]) * 14), least: h.tone == .heat1 ? 0.012 : 0)
            } else if f.lens == .security, let w = n.worst, w.rank >= 3, let top = n.findings.max(by: { $0.sev.rank < $1.sev.rank }) {
                add(.pin, [.init(text: cut(top.title, 24), fg: "#ffffff")], [.init(text: cut(n.name, 26), fg: w.color)], bg: w.color, prio: 66 + Float(w.rank) * 4 + (attack?.target == n.id ? 60 : 0), least: 0)
            } else if let i = attack?.nodes.firstIndex(of: n.id), n.kind != "internet" {
                add(.name, [.init(text: "\(i)  \(k.label)", fg: "#ffffff")], bg: "#a84d0c", prio: 120 - Float(i), least: 0)
            } else {
                let extra = f.lens == .cost && n.cost > 0 ? "  " + s.money.short(n.cost) : ""
                add(.name, [.init(text: cut(n.name, 28) + extra, fg: "#0b1433")], prio: 20 + Float(n.cost / s.cfg.heat[2]) / 2 + (n.kind == "internet" ? 55 : 0), least: n.kind == "internet" ? 0 : 0.02)
            }
        }
        if let id = f.selected { for e in g.upstream(id) + g.downstream(id) where !e.port.isEmpty {
            let m = e.route.mid, z = floor(m[0], m[1])
            out.append(Tag(key: "e:\(e.id)", shape: .port, head: [.init(text: cut(e.port, 26), fg: "#3d4866")], prio: 50, at: [[m[0], z + 0.1, m[1]]], under: [[m[0], z - 0.35, m[1]]]))
        } }
        return out.sorted { $0.prio == $1.prio ? $0.key < $1.key : $0.prio > $1.prio }
    }
}

/// 눈. 지도의 칸으로 적는다. up 은 방의 위, front 는 눈높이에서 지도 쪽이다
nonisolated struct Eye: Sendable {
    var at, right, up, front: SIMD3<Float>
    /// (좌우 각도, 위아래 각도, 거리). 이름표는 저마다 눈을 보고 바로 서므로 각도로 재야 옆쪽에서도 겹치지 않는다. 등 뒤에 있으면 nil
    func see(_ p: SIMD3<Float>) -> SIMD3<Float>? {
        let d = p - at, z = simd_length(d), x = simd_dot(d, right), f = simd_dot(d, front)
        return z < 1e-3 || f < -0.2 * z ? nil : [atan2(x, f), asin(min(1, max(-1, simd_dot(d, up) / z))), z]
    }
    /// 이 각도로 나가는 줄
    func ray(_ az: Float, _ el: Float) -> SIMD3<Float> { (front * cos(az) + right * sin(az)) * cos(el) + up * sin(el) }
    /// 위나 아래를 볼수록 같은 폭이 더 넓은 좌우 각도를 차지한다
    static func widen(_ el: Float) -> Float { 1 / max(0.3, cos(el)) }
}

/// 어느 이름표를 어디에 앉히나
nonisolated struct Seating: Sendable {
    struct Seat: Sendable { let tag: Int; let spot: SIMD3<Float>; let depth: Float }
    /// 한꺼번에 보이는 수의 끝
    static let MOST = 34
    /// tags 는 중요한 차례다. size 는 거리 1 에서의 판의 크기, blocks 는 가릴 수 있는 것의 가운데와 반지름(칸)이다. shown 은 지금 보이는 것과 그 자리다
    static func seat(_ tags: [Tag], size: (Int) -> SIMD2<Float>, eye: Eye, below: Bool, blocks: [(SIMD3<Float>, Float)], plates: [Plate] = [], shown: [String: SIMD3<Float>], keepOut: [SIMD4<Float>] = []) -> [Seat] {
        var out: [Seat] = [], taken = keepOut
        let seen = blocks.compactMap { b in eye.see(b.0).map { ($0, b.1) } }
        for (i, t) in tags.enumerated() {
            guard out.count < MOST else { break }
            let spots = (below && !t.under.isEmpty ? t.under : t.at).compactMap { p in eye.see(p).map { (p, $0) } }
            guard let first = spots.first else { continue }
            let was = shown[t.key]
            // 보이던 것은 조금 작아져도 남긴다. 들락거리지 않는다
            if t.least > 0, t.span / first.1.z < t.least * (was == nil ? 1 : 0.88) { continue }
            let s = size(i)
            // 뒤쪽 모서리(눈에 높이 보이는 자리)부터 본다. 지금 자리는 조금 봐준다
            let order = spots.count == 1 ? spots : spots.sorted { a, b in
                a.1.y + (a.0 == was ? 0.05 : 0) > b.1.y + (b.0 == was ? 0.05 : 0)
            }
            for (p, v) in order.prefix(5) {
                let w = (s.x / 2 + 0.004) * Eye.widen(v.y + s.y), box = SIMD4(v.x - w, v.y - 0.002, v.x + w, v.y + s.y + 0.006)
                if taken.contains(where: { $0.x < box.z && box.x < $0.z && $0.y < box.w && box.y < $0.w }) { continue }
                taken.append(box)
                // 앞을 가리는 블록이 있으면 그 앞까지 당긴다
                var z = v.z - 1.2
                for (b, r) in seen where b.z - r < z && b.x + r / b.z > box.x && b.x - r / b.z < box.z && b.y + r / b.z > box.y && b.y - r / b.z < box.w { z = b.z - r - 0.3 }
                // 판이 이름표를 자르지 않게, 네 귀퉁이와 가운데로 나가는 줄이 판에 닿기 전까지 당긴다
                for (az, el) in [(box.x, box.y), (box.z, box.y), (box.x, box.w), (box.z, box.w), (v.x, box.w), (v.x, (box.y + box.w) / 2)] {
                    let d = eye.ray(az, el)
                    guard abs(d.y) > 1e-4 else { continue }
                    for q in plates {
                        let t = ((d.y < 0 ? q.top : q.top - Plate.STEP) - eye.at.y) / d.y
                        guard t > 0, t - 0.8 < z else { continue }
                        let h = eye.at + d * t
                        if h.x > q.rect.x, h.x < q.rect.x + q.rect.w, h.z > q.rect.y, h.z < q.rect.y + q.rect.h { z = t - 0.8 }
                    }
                }
                out.append(Seat(tag: i, spot: p, depth: max(z, v.z * 0.55) / v.z))
                break
            }
        }
        return out
    }
}

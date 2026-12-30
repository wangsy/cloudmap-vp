// 샘플 넷이 앞뒤가 맞는지, 앱과 같은 코드로 읽고 지어 본다.
@testable import CloudMapVP
import Foundation
import RealityKit
import simd
import Testing

nonisolated let SAMPLES: [Cloud] = [.aws, .oci, .gcp, .azure]

@MainActor struct DataTests {
    @Test func menu() {
        #expect(Cloud.here().starts(with: SAMPLES))
        #expect(Stage().board.cloud == .aws)
    }
    @Test(arguments: SAMPLES) func holdsTogether(_ c: Cloud) throws {
        let s = try CloudScene.load(c), g = Graph(s)
        #expect(s.sample == true)
        #expect(s.nodes.count > 120 && s.edges.count > 100 && s.plates.count > 35 && s.attackPaths.count > 3)
        #expect(g.byId.count == s.nodes.count && g.edgeById.count == s.edges.count)
        #expect(abs(s.nodes.reduce(0) { $0 + $1.cost } - s.total) < 0.01)
        for n in s.nodes {
            #expect(s.kinds[n.kind] != nil)
            #expect(abs((n.bill ?? []).reduce(0) { $0 + $1.amount } - n.cost) < 0.01)
            #expect(abs((n.daily ?? []).reduce(0, +) - n.cost) < 0.05)
        }
        for v in Severity.allCases { #expect(s.nodes.contains { $0.findings.contains { $0.sev == v } }) }
        for e in s.edges { #expect(g.byId[e.from] != nil && g.byId[e.to] != nil) }
        for p in s.plates { #expect(p.members.allSatisfy { g.byId[$0] != nil }) }
        for a in s.attackPaths { #expect(a.edges.allSatisfy { g.edgeById[$0] != nil } && a.nodes.last == a.target) }
        for (i, a) in s.nodes.enumerated() { for b in s.nodes[..<i] { #expect(abs(a.pos.x - b.pos.x) > 1.9 || abs(a.pos.y - b.pos.y) > 1.9, "\(a.name) \(b.name)") } }
    }
    @Test func money() {
        let won = Money(won: true), usd = Money(won: false)
        #expect(won.short(308_222) == "₩30.8만" && won.short(1_800_000) == "₩180만" && won.short(0.3) == "< ₩1")
        #expect(usd.full(28446.4) == "$28,446" && usd.short(28446) == "$28.4K" && usd.short(734) == "$734" && usd.short(0.3) == "< $1")
    }
    /// 모든 자원이 자기 판 위에 서고, 모든 선과 블록이 그려진다
    @Test(arguments: SAMPLES) func shapes(_ c: Cloud) throws {
        let s = try CloudScene.load(c), sh = Shapes(s)
        #expect(sh.paths.count == s.edges.count)
        for n in s.nodes where n.kind != "internet" {
            let deep = s.plates.filter { $0.members.contains(n.id) }.map(\.top).max()
            #expect(deep.map { abs($0 - sh.foot(n).y) < 1e-3 } ?? false, "\(n.name)")
        }
        for n in s.nodes { #expect(sh.body(s.kinds[n.kind]!, type: n.type, Look(tone: .color)).triangles > 20) }
        let m = sh.plates()
        #expect(m.pos.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
        #expect(m.pos.map(\.x).min()! >= -0.01 && m.pos.map(\.x).max()! <= s.bounds.w + 0.01)
    }
    /// 클라우드를 바꾸면 보기는 그대로이고, 고른 것은 풀리고, 앞의 자원이 남지 않는다
    @Test func switching() {
        let st = Stage()
        st.show(.cost)
        for c in [Cloud.oci, .gcp, .azure, .aws] {
            st.select(st.graph?.scene.nodes[5].id)
            st.open(c)
            #expect(st.board.trouble == nil && st.board.cloud == c && st.board.focus == Focus(lens: .cost))
            #expect(st.triangles > 50_000 && st.triangles < 200_000)
            #expect(count(st.root, "자원") == st.graph?.scene.nodes.count)
        }
    }
    private func count(_ e: Entity, _ name: String) -> Int { (e.name == name ? 1 : 0) + e.children.reduce(0) { $0 + count($1, name) } }
}

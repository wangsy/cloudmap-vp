// 이름표가 어느 각도에서도 겹치지 않고, 한꺼번에 쏟아지지 않는지 본다.
@testable import CloudMapVP
import simd
import Testing

@MainActor struct TagTests {
    @Test(arguments: SAMPLES, Lens.allCases) func neverOverlap(_ cloud: Cloud, _ lens: Lens) throws {
        let s = try CloudScene.load(cloud), g = Graph(s), sh = Shapes(s)
        for picked in [nil, s.nodes.first { $0.subnet != nil && $0.findings.count > 0 }?.id, "internet"] {
            let tags = Tagger.all(g, Focus(lens: lens, selected: picked), floor: sh.floor)
            #expect(Set(tags.map(\.key)).count == tags.count)
            for zoom in [Float(1), 2.5] { for pitch in stride(from: Float(-110), through: 90, by: 40) { for yaw in stride(from: Float(0), to: 360, by: 60) {
                var p = Pose.home(eye: [0, 1.2, 0], forward: [0, 0, -1]); p.pitch = pitch * RAD; p.yaw = yaw * RAD; p.unit = Pose.fit(s.bounds) * zoom
                let inv = p.rotation.inverse, at = inv.act([0, 1.2, 0] - p.center) / p.unit + sh.mid
                let eye = Eye(at: at, right: inv.act([1, 0, 0]), up: inv.act([0, 1, 0]), front: inv.act([0, 0, -1]))
                let size = { (i: Int) in Paper.measure(tags[i]) * Deck.em(tags[i]) }
                let seats = Seating.seat(tags, size: size, eye: eye, below: at.y < 0, blocks: [], plates: s.plates, shown: [:])
                #expect(seats.count <= Seating.MOST)
                let box = seats.map { q -> SIMD4<Float> in let v = eye.see(q.spot)!, z = size(q.tag), w = z.x / 2 * Eye.widen(v.y + z.y); return [v.x - w, v.y, v.x + w, v.y + z.y] }
                for i in box.indices { for j in 0..<i { #expect(!(box[i].x < box[j].z && box[j].x < box[i].z && box[i].y < box[j].w && box[j].y < box[i].w)) } }
                for q in seats { #expect(q.depth > 0.5 && q.depth <= 1) }
            } } }
        }
    }
}

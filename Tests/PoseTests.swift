// 손으로 돌리고 키우고 놓을 때 튀거나 뒤집히지 않는지 본다.
@testable import CloudMapVP
import simd
import Testing

@MainActor struct PoseTests {
    private func start() -> Turner { var t = Turner(); t.place(.home(eye: [0, 1.2, 0], forward: [0, 0, -1])); return t }
    /// 한 손으로 끈다. 마지막 자리에서 hold 초 멈췄다가 놓는다
    @discardableResult private func drag(_ t: inout Turner, _ d: SIMD3<Float>, hold: Double = 0.3, target: Grip.Target = .map) -> Float {
        var now = 1.0, last = t.pose, jump: Float = 0
        func put(_ k: Float) -> Grip { Grip(id: 1, target: target, hand: [0.2, 1, -0.3] + d * k) }
        for i in 0...40 { _ = t.touch([put(Float(i) / 40)], now: now); now += 1 / 90; jump = max(jump, abs(t.pose.yaw - last.yaw) + abs(t.pose.pitch - last.pitch)); last = t.pose }
        for _ in 0..<Int(hold * 90) { _ = t.touch([put(1)], now: now); now += 1 / 90 }
        _ = t.touch([], ended: [put(1)], now: now)
        return jump
    }

    @Test func leftRight() {
        var t = start(); let a = t.pose
        let jump = drag(&t, [0.3, 0, 0])
        #expect(abs((t.pose.yaw - a.yaw) / RAD - 130) < 8)
        #expect(t.pose.pitch == a.pitch)
        #expect(jump < 6 * RAD)
    }
    @Test func upDown() {
        var t = start(); let a = t.pose
        drag(&t, [0, 0.4, 0])
        #expect(t.pose.pitch < a.pitch - 100 * RAD) // 위로 끌면 밑면이 보인다
        #expect(t.rotatedUp.y < 0.3)
        #expect(t.pose.yaw == a.yaw)
    }
    @Test func neverFlips() {
        var t = start()
        drag(&t, [0, 3, 0]); #expect(t.pose.pitch == Pose.TILT.lowerBound)
        drag(&t, [0, -3, 0]); #expect(t.pose.pitch == Pose.TILT.upperBound)
    }
    @Test func staysWhenLetGo() {
        var t = start()
        drag(&t, [0.2, -0.05, 0])
        let a = t.pose
        for _ in 0..<200 { t.step(1 / 90) }
        #expect(t.pose == a)
    }
    @Test func glidesAndStops() {
        var t = start()
        drag(&t, [0.3, 0, 0], hold: 0)
        let a = t.pose
        var last = a.yaw, most: Float = 0
        for _ in 0..<300 { t.step(1 / 90); most = max(most, abs(t.pose.yaw - last)); #expect(t.pose.yaw >= last - 1e-5); last = t.pose.yaw }
        #expect(!t.moving)
        #expect(t.pose.yaw > a.yaw && t.pose.yaw - a.yaw < 60 * RAD)
        #expect(most < 4 * RAD)
    }
    @Test func twoHands() {
        var t = start(); let a = t.pose
        func two(_ gap: Float, _ up: Float) -> [Grip] { [Grip(id: 1, target: .map, hand: [-gap / 2, 1 + up, -0.3]), Grip(id: 2, target: .map, hand: [gap / 2, 1 + up, -0.3])] }
        _ = t.touch(two(0.2, 0), now: 1)
        #expect(t.pose == a)
        _ = t.touch(two(0.4, 0.05), now: 1.1)
        #expect(abs(t.pose.unit / a.unit - 2) < 0.01)
        #expect(abs(t.pose.center.y - a.center.y - 0.05 * Turner.REACH) < 1e-3)
        #expect(abs(t.pose.yaw - a.yaw) < 1e-4)
        // 한 손을 먼저 놓아도 튀지 않고 남은 손으로 이어 돌린다
        let b = t.pose
        _ = t.touch([two(0.4, 0.05)[1]], ended: [two(0.4, 0.05)[0]], now: 1.2)
        #expect(t.pose == b)
    }
    @Test func tap() {
        var t = start(); let a = t.pose
        let g = Grip(id: 1, target: .node("x"), hand: [0.2, 1, -0.3])
        #expect(t.touch([g], now: 1) == nil)
        #expect(t.touch([], ended: [g], now: 1.1) == .node("x"))
        #expect(t.pose == a)
        // 끌었으면 고른 것이 아니다
        _ = t.touch([g], now: 2)
        var h = g; h.hand.x += 0.05
        _ = t.touch([h], now: 2.1)
        #expect(t.touch([], ended: [h], now: 2.2) == nil)
    }
    @Test func barMovesOnly() {
        var t = start(); let a = t.pose
        drag(&t, [0.1, 0.1, 0], target: .bar)
        #expect(t.pose.yaw == a.yaw && t.pose.pitch == a.pitch && t.pose.unit == a.unit)
        #expect(t.pose.center.x > a.center.x + 0.1)
    }
    @Test func comesHome() {
        var t = start(); let a = t.pose
        drag(&t, [0.9, 0.2, 0]); t.go(a)
        for _ in 0..<90 { t.step(1 / 90) }
        #expect(abs(wrap(t.pose.yaw - a.yaw)) < 1e-3 && abs(t.pose.pitch - a.pitch) < 1e-4 && simd_distance(t.pose.center, a.center) < 1e-4)
    }
}
private extension Turner { var rotatedUp: SIMD3<Float> { pose.rotation.act([0, 1, 0]) } }

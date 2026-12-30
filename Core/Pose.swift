// 지도의 자세와 손의 뜻. 화면도 기기도 모르는 셈만 있다. 각도는 라디안, 길이는 미터다.
import Foundation
import simd

nonisolated struct Pose: Equatable, Sendable {
    /// 지도 한가운데의 자리
    var center = SIMD3<Float>.zero
    /// 보는 사람이 처음 향한 쪽. 지도의 앞뒤가 여기서 정해진다
    var heading: Float = 0
    /// 지도의 위아래 축으로 돈 만큼과, 보는 사람 쪽으로 기운 만큼. 0 이면 바닥과 나란하고 +90도면 윗면이 정면을 본다
    var yaw: Float = 0
    var pitch: Float = 0
    /// 지도 한 칸의 길이
    var unit: Float = Pose.UNIT
    /// 처음 자리에서의 한 칸의 길이. 지도가 크든 작든 처음에는 비슷한 크기로 놓인다
    static func fit(_ b: Rect) -> Float { 1 / max(b.w, b.h * 1.3, 40) }

    /// 너비 106칸이 1m 다
    static let UNIT: Float = 1.0 / 106
    static let HOME = (yaw: Float(-24) * RAD, pitch: Float(34) * RAD)
    /// 윗면이 정면인 데서 밑면이 다 보이는 데까지. 그 너머로는 넘어가지 않아 위아래가 뒤집히지 않는다
    static let TILT: ClosedRange<Float> = (-110 * RAD)...(90 * RAD)
    static let SIZE: ClosedRange<Float> = (UNIT * 0.4)...(UNIT * 6)

    var rotation: simd_quatf { simd_quatf(angle: heading, axis: [0, 1, 0]) * simd_quatf(angle: pitch, axis: [1, 0, 0]) * simd_quatf(angle: yaw, axis: [0, 1, 0]) }
    var right: SIMD3<Float> { [cos(heading), 0, -sin(heading)] }
    var toward: SIMD3<Float> { [sin(heading), 0, cos(heading)] }

    /// 머리에서 본 처음 자리. 앞으로 1m, 눈보다 22cm 아래다. 손을 뻗으면 앞자락에 닿는다
    static func home(eye: SIMD3<Float>, forward: SIMD3<Float>) -> Pose {
        var p = Pose()
        let f = SIMD3<Float>(forward.x, 0, forward.z), d = simd_length(f) > 0.05 ? simd_normalize(f) : [0, 0, -1]
        p.heading = atan2(-d.x, -d.z)
        p.center = eye + d * 1.0 - [0, 0.22, 0]
        p.yaw = HOME.yaw
        p.pitch = HOME.pitch
        return p
    }
    mutating func clamp() {
        pitch = min(Self.TILT.upperBound, max(Self.TILT.lowerBound, pitch))
        unit = min(Self.SIZE.upperBound, max(Self.SIZE.lowerBound, unit))
    }
}
nonisolated let RAD: Float = .pi / 180
/// -π 와 π 사이로
nonisolated func wrap(_ a: Float) -> Float { let r = (a + .pi).truncatingRemainder(dividingBy: 2 * .pi); return (r < 0 ? r + 2 * .pi : r) - .pi }

/// 집은 손 하나
nonisolated struct Grip: Sendable {
    /// map: 지도나 그 둘레, bar: 옮기는 막대
    enum Target: Equatable, Sendable { case node(String), map, bar }
    let id: Int
    var target: Target
    var hand: SIMD3<Float>
    /// 멀리서 보고 집은 것이 아니라 손을 대고 집었나
    var direct = false
}

/// 손을 받아 자세를 바꾼다. 한 손은 돌리고, 두 손은 키우고 옮기고 돌린다. 짧게 집었다 놓으면 고른 것이다
nonisolated struct Turner: Sendable {
    /// 손이 30cm 가면 135도 돈다
    static let GAIN: Float = 450 * RAD
    /// 이만큼 움직이기 전까지는 고르려는 것으로 본다
    static let STILL: Float = 0.012
    /// 멀리서 집어 옮기면 손이 간 거리의 몇 배를 가나
    static let REACH: Float = 1.6
    /// 이보다 느리게(라디안/초) 놓으면 그 자리에 선다. 손을 펼 때의 떨림에 끌려가지 않는다
    static let CALM: Float = 28 * RAD
    static let FAST: Float = 260 * RAD

    private(set) var pose = Pose()
    private struct Held { var g: Grip; var from: SIMD3<Float>; var moved = false; let since: Double }
    private var held: [Int: Held] = [:]
    private var order: [Int] = []
    /// 잡은 때의 자세. 여기서부터 잰다
    private var base = Pose()
    private var pair: (mid: SIMD3<Float>, gap: Float, yaw: Float) = (.zero, 1, 0)
    private var trail: [(t: Double, yaw: Float, pitch: Float)] = []
    private var spin = SIMD2<Float>.zero
    /// 처음 자리로 돌아가는 중이면 떠난 자세, 갈 자세, 온 만큼(0~1)
    private var trip: (from: Pose, to: Pose, t: Float)?

    var holding: Bool { !held.isEmpty }
    var moving: Bool { !held.isEmpty || trip != nil || spin != .zero }

    mutating func place(_ p: Pose) { pose = p; base = p; spin = .zero; trip = nil; held = [:]; order = []; trail = [] }
    mutating func go(_ p: Pose) {
        var from = pose
        // 가까운 쪽으로 돌아간다
        from.yaw = p.yaw + wrap(pose.yaw - p.yaw)
        from.heading = p.heading + wrap(pose.heading - p.heading)
        trip = (from, p, 0); spin = .zero; held = [:]; order = []
    }

    /// 지금 집고 있는 손과 방금 놓은 손과 놓친 손. 톡 집은 것이 있으면 돌려준다
    mutating func touch(_ on: [Grip], ended: [Grip] = [], cancelled: [Int] = [], now: Double) -> Grip.Target? {
        var tapped: Grip.Target?, regrip = false
        for g in ended {
            guard let h = held.removeValue(forKey: g.id) else { continue }
            order.removeAll { $0 == g.id }
            if !h.moved, simd_distance(g.hand, h.from) <= Self.STILL, now - h.since < 0.8, held.isEmpty { tapped = h.g.target }
            regrip = true
            if held.isEmpty, h.moved { release(now) }
        }
        for id in cancelled where held.removeValue(forKey: id) != nil { order.removeAll { $0 == id }; regrip = true }
        for g in on {
            guard var h = held[g.id] else {
                // 사람의 손은 둘이다
                guard held.count < 2 else { continue }
                held[g.id] = Held(g: g, from: g.hand, since: now)
                order.append(g.id)
                spin = .zero; trip = nil
                regrip = true
                continue
            }
            h.g.hand = g.hand
            if !h.moved, simd_distance(g.hand, h.from) > Self.STILL {
                h.moved = true
                h.from = g.hand // 고르기와 가르느라 기다린 만큼 뛰지 않게 여기서부터 잰다
                if held.count == 1 { base = pose; trail = [] }
            }
            held[g.id] = h
        }
        if regrip {
            // 잡은 손이 바뀌었다. 지금 자세에서 다시 잰다. 그래서 튀지 않는다
            base = pose
            trail = []
            let both = held.count == 2
            for id in order { held[id]!.from = held[id]!.g.hand; if both { held[id]!.moved = true } }
            if both { pair = Self.span(held[order[0]]!.g.hand, held[order[1]]!.g.hand) }
        }
        follow(now)
        return tapped
    }
    private mutating func follow(_ now: Double) {
        if order.count == 2 {
            let s = Self.span(held[order[0]]!.g.hand, held[order[1]]!.g.hand), direct = order.allSatisfy { held[$0]!.g.direct }
            pose.unit = base.unit * s.gap / pair.gap
            pose.center = base.center + (s.mid - pair.mid) * (direct ? 1 : Self.REACH)
            pose.yaw = base.yaw + wrap(s.yaw - pair.yaw)
            pose.clamp()
        } else if let id = order.first, let h = held[id], h.moved {
            let d = h.g.hand - h.from
            if h.g.target == .bar { pose.center = base.center + d * (h.g.direct ? 1 : Self.REACH); return }
            // 손을 대고 집었으면 집은 데가 손끝을 따라오는 만큼만 돈다
            let gain = h.g.direct ? 1 / min(0.7, max(0.22, simd_distance(h.from, base.center))) : Self.GAIN
            pose.yaw = base.yaw + simd_dot(d, pose.right) * gain
            // 아래로 끌면 윗면이 앞으로 온다
            pose.pitch = base.pitch - d.y * gain
            pose.clamp()
            trail.append((now, pose.yaw, pose.pitch))
            trail.removeAll { now - $0.t > 0.12 }
        }
    }
    private mutating func release(_ now: Double) {
        guard let a = trail.first, let b = trail.last, b.t - a.t > 0.03, now - b.t < 0.1 else { spin = .zero; return }
        let v = SIMD2(b.yaw - a.yaw, b.pitch - a.pitch) / Float(b.t - a.t), s = simd_length(v)
        spin = s < Self.CALM ? .zero : v * min(1, Self.FAST / s) * 0.7
    }
    /// 한 장면. 놓은 뒤의 남은 힘과 처음 자리로 가는 길
    mutating func step(_ dt: Float) {
        if var t = trip {
            t.t = min(1, t.t + dt / 0.55)
            let k = t.t * t.t * (3 - 2 * t.t), a = t.from, b = t.to
            pose.center = a.center + (b.center - a.center) * k
            pose.yaw = a.yaw + (b.yaw - a.yaw) * k
            pose.pitch = a.pitch + (b.pitch - a.pitch) * k
            pose.heading = a.heading + (b.heading - a.heading) * k
            pose.unit = a.unit * pow(b.unit / a.unit, k)
            trip = t.t >= 1 ? nil : t
        } else if held.isEmpty, spin != .zero {
            pose.yaw += spin.x * dt
            pose.pitch += spin.y * dt
            if !Pose.TILT.contains(pose.pitch) { spin.y = 0 }
            pose.clamp()
            spin *= exp(-dt * 4.5)
            if simd_length(spin) < 2 * RAD { spin = .zero }
        }
    }
    /// 대본이 쓰는 것. 손 없이 자세를 정한다
    mutating func set(_ change: (inout Pose) -> Void) { change(&pose); pose.clamp(); base = pose }

    private static func span(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> (mid: SIMD3<Float>, gap: Float, yaw: Float) {
        let d = b - a
        // 두 손이 위아래로 나란하면 좌우의 각도를 알 수 없다
        return ((a + b) / 2, max(0.05, simd_length(d)), hypot(d.x, d.z) > 0.1 ? atan2(-d.z, d.x) : 0)
    }
}

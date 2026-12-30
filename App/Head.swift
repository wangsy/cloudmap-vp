// 머리가 어디에 있나. 처음 놓을 자리, 이름표가 볼 쪽, 밑에서 보는지가 여기서 나온다.
import ARKit
import QuartzCore
import simd

final class Head {
    private var session: ARKitSession?, world: WorldTrackingProvider?
    private var last: simd_float4x4?, calmSince: Double?, began: Double?
    private(set) var sure = false

    /// 권한을 묻지 않는다. 한번 멈춘 것은 다시 돌릴 수 없어 들어올 때마다 새로 만든다
    func run() async {
        guard WorldTrackingProvider.isSupported else { return }
        let s = ARKitSession(), w = WorldTrackingProvider()
        session = s
        world = w
        try? await s.run([w])
    }
    /// 지금 머리의 자리. 막 열린 몰입 공간은 몇 장면 동안 엉뚱한 자리를 알려 준다. 0.3초 동안 튀지 않아야 믿는다.
    /// 3초가 지나도 모르면 앞을 보고 앉은 사람으로 친다. 빈 방에 세워 두지 않는다
    func now() -> simd_float4x4? {
        let t = CACurrentMediaTime()
        began = began ?? t
        let a = world?.state == .running ? world?.queryDeviceAnchor(atTimestamp: t) : nil
        guard let m = a.flatMap({ $0.trackingState == .untracked ? nil : $0.originFromAnchorTransform }), m != matrix_identity_float4x4 else {
            if sure { return last }
            return t - began! > 3 ? simd_float4x4(columns: ([1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 1.2, 0, 1])) : nil
        }
        if !sure {
            if last.map({ simd_distance($0.columns.3, m.columns.3) > 0.08 }) ?? true { calmSince = t }
            sure = t - (calmSince ?? t) > 0.3
        }
        last = m
        return sure ? m : nil
    }
    func forget() { session?.stop(); session = nil; world = nil; last = nil; calmSince = nil; began = nil; sure = false }
}

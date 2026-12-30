// 색의 셈. 상태마다 블록을 무슨 색으로 칠하는지 정한다.
import simd

nonisolated struct RGB: Hashable, Sendable {
    var v: SIMD3<Float>
    init(_ v: SIMD3<Float>) { self.v = v }
    init(_ hex: String) {
        let n = UInt32(hex.dropFirst(), radix: 16) ?? 0
        v = SIMD3(Float(n >> 16 & 255), Float(n >> 8 & 255), Float(n & 255)) / 255
    }
    func mix(_ b: RGB, _ t: Float) -> RGB { RGB(v + (b.v - v) * t) }
    /// 1 보다 작으면 어둡게, 크면 밝게
    func shade(_ f: Float) -> RGB { f <= 1 ? RGB(v * f) : mix(RGB(.one), min(1, f - 1)) }
    var lum: Float { simd_dot(v, [0.3, 0.59, 0.11]) }
    static let white = RGB(.one)
}

nonisolated enum Tone: Hashable, Sendable {
    case color, muted, heat1, heat2, heat3, crit, high
    private var tint: String? {
        switch self {
        case .heat1: "#f1c84b"
        case .heat2: "#ee8b2d"
        case .heat3: "#d6293f"
        case .crit: "#a1122b"
        case .high: "#e0475a"
        default: nil
        }
    }
    func paint(_ c: RGB, accent: Bool = false) -> RGB {
        if let tint {
            let t = RGB(tint)
            return accent ? t.shade(0.62) : t.mix(c.lum > 0.5 ? .white : RGB("#3b1d1d"), 0.16)
        }
        guard self == .muted else { return c }
        return accent ? RGB("#b9b6ae").mix(RGB("#f6f5f1"), c.lum) : RGB("#d2cfc7").mix(RGB("#f1efea"), c.lum)
    }
}

/// 자원 하나를 어떤 색으로, 머리 위에 어떤 점을 달아 그리나
nonisolated struct Look: Hashable, Sendable {
    var tone: Tone
    var dot: String?
    static func of(_ n: Node, _ lens: Lens, heat: [Double]) -> Look {
        switch lens {
        case .infra: return n.stopped ? Look(tone: .muted, dot: "#7a84a0") : Look(tone: .color)
        case .cost:
            if let h = Heat.of(n.cost, heat) { return Look(tone: h.tone) }
            return Look(tone: .muted, dot: n.cost >= 1.5 ? "#e0a106" : nil)
        case .security:
            switch n.worst {
            case .CRITICAL: return Look(tone: .crit)
            case .HIGH: return Look(tone: .high)
            case .MEDIUM: return Look(tone: .muted, dot: "#e5711f")
            case .LOW: return Look(tone: .muted, dot: "#e0a106")
            case nil: return Look(tone: .muted)
            }
        }
    }
}
nonisolated enum Heat {
    static func of(_ v: Double, _ steps: [Double]) -> (tone: Tone, color: String)? {
        v >= steps[2] ? (.heat3, "#c21f36") : v >= steps[1] ? (.heat2, "#c2560c") : v >= steps[0] ? (.heat1, "#8a6500") : nil
    }
}

nonisolated struct PlateStyle: Sendable {
    let face, side, line: RGB
    let dash: Bool
    static func of(_ level: String, line: String) -> PlateStyle {
        let fill = ["account": "#fafaff", "region": "#f7f4ff", "vpc": "#f0fbf8", "service": "#e6edfc", "sg": "#edf4ff", "subnet": "#fff7ee", "cluster": "#fbf0e9"][level] ?? "#ffffff"
        let slab = ["account": "#e6e6f5", "region": "#e4dcf8", "vpc": "#c5e9df", "service": "#c4d1ef", "sg": "#c5daf8", "subnet": "#f3dcc3", "cluster": "#e3cdbf"][level] ?? "#dddddd"
        let l = RGB(line)
        return PlateStyle(face: RGB(fill).mix(l, 0.1), side: RGB(slab).mix(l, 0.32), line: l, dash: level == "subnet")
    }
}

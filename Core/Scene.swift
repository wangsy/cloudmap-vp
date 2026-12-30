// 지도 하나의 자료를 읽는다. 배치, 색, 비용, 보안 지적이 모두 여기 들어 있다. 없는 값은 nil 로 두고 지어내지 않는다.
import Foundation

nonisolated enum Severity: String, Codable, CaseIterable, Sendable {
    case CRITICAL, HIGH, MEDIUM, LOW
    var rank: Int { switch self { case .CRITICAL: 4; case .HIGH: 3; case .MEDIUM: 2; case .LOW: 1 } }
    var color: String { switch self { case .CRITICAL: "#a1122b"; case .HIGH: "#d6293f"; case .MEDIUM: "#c2560c"; case .LOW: "#8a6500" } }
    var label: String { rawValue.prefix(1) + rawValue.dropFirst().lowercased() }
}

/// 볼 수 있는 클라우드. 넷은 지어낸 샘플이고, mine 은 data/scene.json 을 넣고 지었을 때만 나온다
nonisolated enum Cloud: String, CaseIterable, Identifiable, Sendable {
    case aws, oci, gcp, azure, mine
    var id: String { rawValue }
    var label: String { switch self { case .aws: "AWS"; case .oci: "OCI"; case .gcp: "Google Cloud"; case .azure: "Azure"; case .mine: "내 OCI" } }
    func url(_ b: Bundle) -> URL? { b.url(forResource: self == .mine ? "scene" : "sample-\(rawValue)", withExtension: "json") }
    static func here(_ b: Bundle = .main) -> [Cloud] { allCases.filter { $0.url(b) != nil } }
}

/// 지도의 세 보기
nonisolated enum Lens: String, CaseIterable, Identifiable, Sendable {
    case infra, cost, security
    var id: String { rawValue }
    var label: String { switch self { case .infra: "Infrastructure"; case .cost: "Cost"; case .security: "Security" } }
    var icon: String { switch self { case .infra: "square.stack.3d.up"; case .cost: "creditcard"; case .security: "shield.lefthalf.filled" } }
}

/// 글이거나 숫자인 값. 글로만 쓴다
nonisolated struct Loose: Decodable, Sendable {
    let text: String
    init(from d: Decoder) throws {
        let c = try d.singleValueContainer()
        if let s = try? c.decode(String.self) { text = s } else if let i = try? c.decode(Int.self) { text = String(i) } else { text = String(try c.decode(Double.self)) }
    }
}

nonisolated struct Rect: Decodable, Sendable { var x, y, w, h: Float }

nonisolated struct Finding: Decodable, Identifiable, Sendable {
    let id, rule, title, desc: String
    let sev: Severity
    let steps: [String]
}
nonisolated struct Bill: Decodable, Sendable { let label: String; let qty: Double; let unit: String; let amount: Double }

nonisolated struct Node: Decodable, Identifiable, Sendable {
    let id, name, kind, account, region: String
    let vpc, subnet, sg, service, cluster, type, env: String?
    let findings: [Finding]
    /// 7일 평균 사용률(%). 지표가 없으면 -1
    let cpu, mem: Double
    let cpuMax, gb, created: Double?
    let state: String?
    let bill: [Bill]?
    let daily: [Double]?
    /// 이름마다 [때(밀리초), 값]. 한 시간 단위 7일
    let series: [String: [[Double]]]?
    let containers: [String]?
    let info: [[Loose]]
    let cost: Double
    let pos: Rect
    var stopped: Bool { state == "stopped" }
    var worst: Severity? { findings.map(\.sev).max { $0.rank < $1.rank } }
}

nonisolated struct Edge: Decodable, Identifiable, Sendable {
    struct Route: Decodable, Sendable { let pts: [[Float]]; let len: Float; let mid: [Float] }
    let id, from, to, port: String
    /// lb: 로드밸런서 백엔드 설정, rule: 방화벽 규칙이 허용하는 경로(오간 것을 본 것은 아니다)
    let src: String?
    let rps, p99: Double
    let note: String?
    let route: Route
}

nonisolated struct Plate: Decodable, Identifiable, Sendable {
    let id, level, label: String
    let rect: Rect
    let depth: Int
    let members: [String]
    /// 판의 윗면 높이
    var top: Float { 0.12 + Float(depth + 1) * Plate.STEP }
    static let STEP: Float = 0.3
}

nonisolated struct Prism: Decodable, Sendable {
    let base: [[Float]]
    let z0, z1: Float
    let top: Float?
    let color: String
    let topColor: String?
}
nonisolated struct Kind: Decodable, Sendable {
    let label, desc, cat, shape, color, accent, glyph: String
    let prisms: [Prism]
    let glyphZ: Float
    let extra: String?
    /// 블록의 키(칸)
    var height: Float { (prisms.map(\.z1).max() ?? 0) * Kind.TALL }
    static let TALL: Float = 1.6
}
nonisolated struct AttackPath: Decodable, Identifiable, Sendable {
    let id: String
    let nodes, edges: [String]
    let target: String
    let finding: Finding
    let score: Double
}
nonisolated struct LevelColor: Decodable, Sendable { let bg, fg, line: String }
nonisolated struct Config: Decodable, Sendable {
    let currency, per: String
    let heat: [Double]
    /// 판의 이름표 앞에 붙는 말
    let level: [String: String]
    /// 상세 판에 적는 말. 없으면 OCI 의 말이다
    let names: [String: String]?
    let cluster: String?
    func name(_ k: String) -> String { names?[k] ?? ["account": "Compartment", "vpc": "VCN", "subnet": "Subnet", "sg": "NSG"][k] ?? k }
}

nonisolated struct CloudScene: Decodable, Sendable {
    /// 지어낸 자료인가
    let sample: Bool?
    let syncedAt, from, to, total: Double
    let tenancy, home, currency: String
    let cfg: Config
    let levelColors: [String: LevelColor]
    let kinds: [String: Kind]
    let bounds: Rect
    let plates: [Plate]
    let nodes: [Node]
    let edges: [Edge]
    let attackPaths: [AttackPath]

    var money: Money { Money(won: currency == "KRW") }

    static func load(_ cloud: Cloud, _ bundle: Bundle = .main) throws -> CloudScene {
        guard let url = cloud.url(bundle) else { throw CocoaError(.fileNoSuchFile) }
        return try JSONDecoder().decode(CloudScene.self, from: Data(contentsOf: url))
    }
}

/// 이어진 것을 찾는 셈
nonisolated struct Graph: Sendable {
    let scene: CloudScene
    let byId: [String: Node]
    let edgeById: [String: Edge]
    private let out, into: [String: [Edge]]
    init(_ s: CloudScene) {
        scene = s
        byId = Dictionary(s.nodes.map { ($0.id, $0) }) { a, _ in a }
        edgeById = Dictionary(s.edges.map { ($0.id, $0) }) { a, _ in a }
        out = Dictionary(grouping: s.edges, by: \.from)
        into = Dictionary(grouping: s.edges, by: \.to)
    }
    func upstream(_ id: String) -> [Edge] { into[id] ?? [] }
    func downstream(_ id: String) -> [Edge] { out[id] ?? [] }
    /// 거슬러 오르거나 따라 내려가 닿는 자원과 선
    func reach(_ id: String, up: Bool) -> (nodes: Set<String>, edges: Set<String>) {
        var seen: Set<String> = [], es: Set<String> = [], front = [id]
        while !front.isEmpty {
            var next: [String] = []
            for f in front { for e in (up ? into[f] : out[f]) ?? [] {
                es.insert(e.id)
                let o = up ? e.from : e.to
                if o != id, seen.insert(o).inserted { next.append(o) }
            } }
            front = next
        }
        return (seen, es)
    }
    /// 비용 순위. 1 부터
    func rank(_ n: Node) -> Int { scene.nodes.reduce(1) { $0 + ($1.cost > n.cost ? 1 : 0) } }
}

/// 돈의 표기. 원은 만과 억으로, 달러는 K 로 줄인다
nonisolated struct Money: Sendable {
    let won: Bool
    private var sign: String { won ? "₩" : "$" }
    func full(_ v: Double) -> String { sign + Int(v.rounded()).formatted(.number.locale(Locale(identifier: "en_US"))) }
    func short(_ v: Double) -> String {
        if v > 0, v < 1 { return "< \(sign)1" }
        guard won else { return v >= 1e4 ? String(format: "$%.1fK", v / 1e3) : full(v) }
        if v >= 1e8 { return String(format: "₩%.2f억", v / 1e8) }
        guard v >= 1e4 else { return full(v) }
        let s = String(format: v >= 1e6 ? "%.0f" : "%.1f", v / 1e4)
        return "₩" + (s.hasSuffix(".0") ? String(s.dropLast(2)) : s) + "만"
    }
}

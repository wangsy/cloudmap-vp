// 지도 위에 뜨는 머리글. 보기를 고르고, 처음 자리로 되돌리고, 색의 뜻을 알려 준다. 답은 여기가 아니라 지도에 적힌다.
import SwiftUI

extension Color { init(hex: String) { let c = RGB(hex).v; self.init(.sRGB, red: Double(c.x), green: Double(c.y), blue: Double(c.z)) } }

struct HeaderView: View {
    let stage: Stage
    var body: some View {
        VStack(spacing: 10) {
            if let g = stage.graph, stage.board.trouble == nil, Cloud.here().contains(stage.board.cloud) {
                HStack(spacing: 14) {
                    Picker("클라우드", selection: Binding { stage.board.cloud } set: { stage.open($0) }) {
                        ForEach(Cloud.here()) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 660)
                    Button("처음 자리", systemImage: "arrow.counterclockwise") { stage.reset() }.labelStyle(.iconOnly).help("처음 자리로")
                }
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text(g.scene.tenancy).font(.headline)
                            if g.scene.sample == true { Text("샘플").font(.caption2.bold()).padding(.horizontal, 6).padding(.vertical, 2).background(.white.opacity(0.2), in: .capsule) }
                        }
                        Text("최근 30일 \(g.scene.money.full(g.scene.total))").font(.callout).monospacedDigit().foregroundStyle(.secondary)
                    }
                    .fixedSize()
                    Picker("보기", selection: Binding { stage.board.focus.lens } set: { stage.show($0) }) {
                        ForEach(Lens.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 400)
                }
                legend(g).font(.callout).frame(height: 32)
            } else { Text(stage.board.trouble ?? "자료가 없다") }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .glassBackgroundEffect()
    }

    @ViewBuilder private func legend(_ g: Graph) -> some View {
        let s = g.scene, f = stage.board.focus
        HStack(spacing: 16) {
            switch f.lens {
            case .infra:
                key { Capsule().fill(.white).frame(width: 24, height: 3) } _: { "로드밸런서 백엔드" }
                key { HStack(spacing: 3) { ForEach(0..<3, id: \.self) { _ in Capsule().fill(.white).frame(width: 6, height: 3) } } } _: { "방화벽이 허용하는 경로" }
                key { Circle().fill(Color(hex: "#7a84a0")).frame(width: 10) } _: { "중지됨 \(s.nodes.filter(\.stopped).count)" }
            case .cost:
                ForEach(Array(zip(["#f1c84b", "#ee8b2d", "#d6293f"], s.cfg.heat)), id: \.0) { c, v in key { RoundedRectangle(cornerRadius: 3).fill(Color(hex: c)).frame(width: 14, height: 14) } _: { "\(s.money.short(v)) 이상" } }
                Text("30일 청구액").foregroundStyle(.secondary)
            case .security:
                ForEach(Severity.allCases, id: \.self) { v in
                    Text("\(v.label) \(s.nodes.reduce(0) { $0 + $1.findings.filter { $0.sev == v }.count })").fontWeight(.semibold).foregroundStyle(.white).padding(.horizontal, 8).padding(.vertical, 3).background(Color(hex: v.color), in: .rect(cornerRadius: 6))
                }
                if !s.attackPaths.isEmpty {
                    HStack(spacing: 6) {
                        Button("앞 경로", systemImage: "chevron.left") { stage.attack(-1) }
                        Text("공격 경로 \(f.attack + 1)/\(s.attackPaths.count)").monospacedDigit().fixedSize()
                        Button("다음 경로", systemImage: "chevron.right") { stage.attack(1) }
                    }
                    .labelStyle(.iconOnly).buttonStyle(.borderless).controlSize(.small)
                }
            }
        }
        .fixedSize()
    }
    private func key(@ViewBuilder _ mark: () -> some View, _ text: () -> String) -> some View { HStack(spacing: 6) { mark(); Text(text()) } }
}

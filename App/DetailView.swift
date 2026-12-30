// 고른 자원의 상세. 자원 옆에 서서 줄로 이어진다. 없는 값은 줄을 만들지 않는다.
import Charts
import SwiftUI

enum DetailTab: String, CaseIterable, Identifiable {
    case summary, cost, metrics, security, links
    var id: String { rawValue }
    var label: String { switch self { case .summary: "요약"; case .cost: "비용"; case .metrics: "지표"; case .security: "보안"; case .links: "연결" } }
}

struct DetailView: View {
    let stage: Stage
    var body: some View {
        Group {
            if let g = stage.graph, let n = stage.board.focus.selected.flatMap({ g.byId[$0] }), let k = g.scene.kinds[n.kind] { card(g, n, k) } else { Color.clear }
        }
        .frame(width: 440, height: 560)
        .glassBackgroundEffect(displayMode: stage.board.focus.selected == nil ? .never : .always)
    }

    private func card(_ g: Graph, _ n: Node, _ k: Kind) -> some View {
        @Bindable var board = stage.board
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(n.name).font(.title3.bold()).lineLimit(2).minimumScaleFactor(0.8)
                    Text([k.label, n.type, n.region.isEmpty ? nil : n.region].compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("닫기", systemImage: "xmark") { stage.select(nil) }.labelStyle(.iconOnly).controlSize(.small)
            }
            if n.state != nil {
                Label(n.stopped ? "중지됨. 저장소 요금은 계속 나올 수 있다" : "실행 중", systemImage: n.stopped ? "pause.circle.fill" : "checkmark.circle.fill")
                    .font(.caption.weight(.semibold)).padding(.horizontal, 10).padding(.vertical, 5).background(Color(hex: n.stopped ? "#5b6480" : "#0d7f52"), in: .capsule)
            }
            Picker("내용", selection: $board.tab) { ForEach(DetailTab.allCases) { Text($0 == .security && !n.findings.isEmpty ? "\($0.label) \(n.findings.count)" : $0.label).tag($0) } }.pickerStyle(.segmented)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch board.tab {
                    case .summary: summary(g, n)
                    case .cost: cost(g, n)
                    case .metrics: metrics(g, n)
                    case .security: security(n)
                    case .links: links(g, n)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(n.id + board.tab.rawValue)
        }
        .padding(20)
    }

    // ── 요약
    @ViewBuilder private func summary(_ g: Graph, _ n: Node) -> some View {
        LazyVGrid(columns: [.init(), .init()], spacing: 8) {
            if n.cpu >= 0 { gauge("CPU 7일 평균", percent(n.cpu), n.cpu) }
            if n.mem >= 0 { gauge("메모리 7일 평균", percent(n.mem), n.mem) }
            if n.bill != nil { gauge("최근 30일", g.scene.money.full(n.cost), nil) }
            gauge("보안 지적", "\(n.findings.count)", nil)
        }
        VStack(spacing: 0) {
            ForEach(Array(facts(g.scene.cfg, n).enumerated()), id: \.offset) { _, r in row(r.0, r.1) }
        }
    }
    /// 비어 있는 것은 뺀다
    private func facts(_ c: Config, _ n: Node) -> [(String, String)] {
        let sizes = ["용량", "크기", "저장 공간", "영역"], own = n.info.contains { i in sizes.contains { i[0].text.contains($0) } }
        let disk: String? = own ? nil : n.gb.flatMap { $0 > 0 ? "\($0.formatted()) GB" : nil }
        let born: String? = n.created.flatMap { $0 > 0 ? Date(timeIntervalSince1970: $0 / 1000).formatted(date: .abbreviated, time: .shortened) : nil }
        let head: [(String, String?)] = [(c.name("account"), n.account), ("Region", n.region), (c.name("vpc"), n.vpc), (c.name("subnet"), n.subnet), (c.name("sg"), n.sg)]
        let own2: [(String, String?)] = n.info.filter { $0.count == 2 }.map { ($0[0].text, $0[1].text) }
        let tail: [(String, String?)] = [("스토리지", disk), ("컨테이너", n.containers?.joined(separator: ", ")), ("서비스", n.service), ("환경", n.env), ("생성일", born), ("OCID", n.id.hasPrefix("ocid1") ? n.id : nil)]
        return (head + own2 + tail).compactMap { r in r.1.flatMap { $0.isEmpty ? nil : (r.0, $0) } }
    }
    private func row(_ k: String, _ v: String) -> some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline) { Text(k).foregroundStyle(.secondary).frame(width: 120, alignment: .leading); Text(v).frame(maxWidth: .infinity, alignment: .leading) }.font(.callout)
            Divider()
        }
        .padding(.top, 6)
    }
    private func gauge(_ k: String, _ v: String, _ bar: Double?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(k).font(.caption).foregroundStyle(.secondary)
            Text(v).font(.title3.bold()).monospacedDigit()
            if let bar { ProgressView(value: min(100, max(0, bar)), total: 100).tint(bar > 85 ? .red : .white) }
        }
        .padding(10).frame(maxWidth: .infinity, minHeight: 64, alignment: .topLeading).background(.black.opacity(0.18), in: .rect(cornerRadius: 12))
    }
    private func percent(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(0...1))) + "%" }
    private func note(_ s: String) -> some View { Text(s).font(.callout).foregroundStyle(.secondary) }

    // ── 비용
    @ViewBuilder private func cost(_ g: Graph, _ n: Node) -> some View {
        if n.cost <= 0 { note("최근 30일 동안 이 자원에 청구된 금액이 없다.") } else {
            HStack(alignment: .firstTextBaseline) { Text(g.scene.money.full(n.cost)).font(.title.bold()).monospacedDigit(); Text(g.scene.sample == true ? "최근 30일, 샘플 금액" : "최근 30일 실제 청구액").font(.caption).foregroundStyle(.secondary) }
            note("전체의 \((n.cost / g.scene.total * 100).formatted(.number.precision(.fractionLength(1))))%, 자원 \(g.scene.nodes.count)개 가운데 \(g.rank(n))위")
            if let d = n.daily, !d.isEmpty {
                Chart(Array(d.enumerated()), id: \.offset) { i, v in BarMark(x: .value("날", day(g, i), unit: .day), y: .value("금액", v)).foregroundStyle(.white.opacity(0.85)) }
                    .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) { v in AxisGridLine(); AxisValueLabel { if let x = v.as(Double.self) { Text(g.scene.money.short(x)) } } } }
                    .frame(height: 110)
                    .accessibilityLabel("일별 청구액")
            }
            VStack(spacing: 0) {
                ForEach(Array((n.bill ?? []).filter { $0.amount > 0 }.enumerated()), id: \.offset) { _, b in
                    VStack(spacing: 6) {
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading) { Text(b.label); Text("\(b.qty.formatted(.number.precision(.fractionLength(0...1)))) \(b.unit)").font(.caption).foregroundStyle(.secondary) }
                            Spacer()
                            Text(b.amount < 1 ? g.scene.money.short(b.amount) : g.scene.money.full(b.amount)).monospacedDigit()
                        }
                        .font(.callout)
                        Divider()
                    }
                    .padding(.top, 6)
                }
            }
        }
    }
    private func day(_ g: Graph, _ i: Int) -> Date { Date(timeIntervalSince1970: g.scene.from / 1000 + Double(i) * 86400) }

    // ── 지표
    @ViewBuilder private func metrics(_ g: Graph, _ n: Node) -> some View {
        let s = n.series ?? [:]
        if s.values.allSatisfy(\.isEmpty) { note(n.stopped ? "중지된 자원이라 최근 7일 지표가 없다." : "이 자원에는 모인 지표가 없다.") } else {
            note(g.scene.sample == true ? "지어낸 샘플 지표, 최근 7일" : "OCI Monitoring 의 한 시간 단위 값, 최근 7일")
            line("CPU", s["cpu"], "%", top: 100)
            if let m = n.cpuMax { note("순간 최고 CPU \(percent(m))") }
            line("메모리", s["mem"], "%", top: 100)
            line("요청", s["rps"], " rps", digits: 3)
            line("평균 응답 시간", s["ms"], " ms")
        }
    }
    @ViewBuilder private func line(_ name: String, _ pts: [[Double]]?, _ unit: String, top: Double? = nil, digits: Int = 1) -> some View {
        if let p = pts?.filter({ $0.count == 2 }), let last = p.last {
            let vs = p.map { $0[1] }, f = { (v: Double) in v.formatted(.number.precision(.fractionLength(0...digits))) + unit }
            // 두 시간 넘게 빈 데는 잇지 않는다
            let parts = p.indices.reduce(into: [Int]()) { a, i in a.append(i == 0 ? 0 : a[i - 1] + (p[i][0] - p[i - 1][0] > 7_200_000 ? 1 : 0)) }
            VStack(alignment: .leading, spacing: 4) {
                HStack { Text(name); Spacer(); Text(f(last[1])).bold().monospacedDigit() }.font(.callout)
                Chart(Array(p.enumerated()), id: \.offset) { i, v in
                    LineMark(x: .value("때", Date(timeIntervalSince1970: v[0] / 1000)), y: .value(name, v[1]), series: .value("토막", parts[i])).foregroundStyle(.white).lineStyle(.init(lineWidth: 1.6))
                }
                .chartYScale(domain: 0...(top ?? max(vs.max() ?? 0, 0.0001) * 1.2))
                .chartXAxis { AxisMarks(values: .stride(by: .day, count: 2)) { AxisGridLine(); AxisValueLabel(format: .dateTime.month(.defaultDigits).day()) } }
                .frame(height: 84)
                Text("평균 \(f(vs.reduce(0, +) / Double(vs.count))) · 최고 \(f(vs.max() ?? 0))").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    // ── 보안
    @ViewBuilder private func security(_ n: Node) -> some View {
        if n.findings.isEmpty { note("점검한 항목에서 문제가 나오지 않았다.") }
        ForEach(n.findings.sorted { $0.sev.rank > $1.sev.rank }) { f in
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(f.sev.rawValue).font(.caption2.bold()).padding(.horizontal, 7).padding(.vertical, 3).background(Color(hex: f.sev.color), in: .rect(cornerRadius: 5))
                    Text(f.title).font(.headline)
                }
                Text(f.desc).font(.callout)
                Text("조치").font(.caption.bold()).foregroundStyle(.secondary)
                ForEach(Array(f.steps.enumerated()), id: \.offset) { i, s in Text("\(i + 1). \(s)").font(.callout) }
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(.black.opacity(0.18), in: .rect(cornerRadius: 12))
        }
    }

    // ── 연결
    @ViewBuilder private func links(_ g: Graph, _ n: Node) -> some View {
        note("로드밸런서 설정과 방화벽 규칙이 허용하는 경로다. 오간 트래픽을 본 것은 아니다.")
        let inside = g.scene.nodes.filter { $0.cluster == n.id }
        if !inside.isEmpty { part("워커 노드", inside.map { ($0, nil, nil) }, g) }
        if let host = n.cluster.flatMap({ g.byId[$0] }) { part("올라가 있는 곳", [(host, nil, nil)], g) }
        part("들어오는 쪽", g.upstream(n.id).compactMap { e in g.byId[e.from].map { ($0, e.port, e.note) } }, g)
        part("나가는 쪽", g.downstream(n.id).compactMap { e in g.byId[e.to].map { ($0, e.port, e.note) } }, g)
    }
    private func part(_ title: String, _ list: [(Node, String?, String?)], _ g: Graph) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(title) \(list.count)").font(.headline)
            if list.isEmpty { note("연결 없음") }
            ForEach(Array(list.enumerated()), id: \.offset) { _, r in
                Button { stage.select(r.0.id) } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(r.0.name).lineLimit(1)
                            Text([g.scene.kinds[r.0.kind]?.label, r.2].compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        }
                        Spacer()
                        if let p = r.1 { Text(p).font(.caption.monospaced()).lineLimit(2).multilineTextAlignment(.trailing) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.bordered).buttonBorderShape(.roundedRectangle(radius: 12))
            }
        }
    }
}

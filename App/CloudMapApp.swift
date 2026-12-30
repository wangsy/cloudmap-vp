// 클라우드 지도를 진짜 방에 물건처럼 놓고 손으로 돌려 본다. 창은 없다. 켜면 바로 눈앞에 선다.
import RealityKit
import SwiftUI

@main struct CloudMapApp: App {
    @State private var stage = Stage()
    @State private var style: any ImmersionStyle = .mixed
    init() { NodeTag.registerComponent() }
    var body: some SwiftUI.Scene {
        ImmersiveSpace(id: "지도") { RoomView(stage: stage) }
            .immersionStyle(selection: $style, in: .mixed)
    }
}

struct RoomView: View {
    let stage: Stage
    @State private var head = Head()
    @State private var ids: [SpatialEventCollection.Event.ID: Int] = [:]
    @State private var heard: [EventSubscription] = []

    var body: some View {
        RealityView { content in
            content.add(stage.root)
            stage.header.components.set(ViewAttachmentComponent(rootView: HeaderView(stage: stage)))
            stage.detail.components.set(ViewAttachmentComponent(rootView: DetailView(stage: stage)))
            heard = [
                content.subscribe(to: SceneEvents.Update.self) { e in
                    guard let at = head.now() else { return }
                    stage.frame(min(0.05, Float(e.deltaTime)), head: at)
                },
                content.subscribe(to: AccessibilityEvents.Activate.self) { e in
                    if case .node(let id) = stage.target(e.entity) { stage.select(id) }
                }
            ]
        }
        .gesture(SpatialEventGesture().targetedToAnyEntity().onChanged { hand($0, over: false) }.onEnded { hand($0, over: true) })
        .onWorldRecenter { if $0 == .ended { stage.replace() } }
        .task {
            await head.run()
            await rehearse()
        }
        .onDisappear { head.forget(); stage.replace(); heard = [] }
    }

    /// 두 손의 일이 한데 묶여 온다. 손마다 번호를 붙여 무대에 넘긴다
    private func hand(_ v: EntityTargetValue<SpatialEventCollection>, over: Bool) {
        var on: [Grip] = [], ended: [Grip] = [], cancelled: [Int] = [], now = 0.0
        for e in v.gestureValue {
            now = max(now, e.timestamp)
            guard let what = e.targetedEntity.flatMap(stage.target) else { continue }
            let id = ids[e.id] ?? (ids.values.max() ?? 0) + 1
            let at: SIMD3<Float> = v.convert(e.inputDevicePose?.pose3D.position ?? e.location3D, from: .local, to: .scene)
            let g = Grip(id: id, target: what, hand: at, direct: e.kind == .directPinch)
            switch e.phase {
            case .active where !over: ids[e.id] = id; on.append(g)
            case .cancelled: ids[e.id] = nil; cancelled.append(id)
            default: ids[e.id] = nil; ended.append(g)
            }
        }
        // 놓았다는 소식 없이 끝난 손은 놓친 것이다
        if over { cancelled += ids.values; ids = [:] }
        stage.touch(on, ended: ended, cancelled: cancelled, now: now)
    }

    /// 켤 때 대본을 주면 손 없이 해 본다. 그림을 찍고 재는 데 쓴다.  -do "wait:3;lens:cost;pick:storefront-2;turn:40,30;spin:5;stat"
    private func rehearse() async {
        for line in (UserDefaults.standard.string(forKey: "do") ?? "").split(separator: ";") {
            let p = line.split(separator: ":", maxSplits: 1).map(String.init), v = p.count > 1 ? p[1] : "", n = v.split(separator: ",").compactMap { Float($0) }
            switch p[0] {
            case "wait": try? await Task.sleep(for: .seconds(Double(n.first ?? 1)))
            case "lens": if let l = Lens(rawValue: v) { stage.show(l) }
            case "cloud": if let c = Cloud(rawValue: v) { stage.open(c) }
            case "pick": stage.select(stage.graph?.scene.nodes.first { $0.name == v }?.id)
            case "tab": if let t = DetailTab(rawValue: v) { stage.board.tab = t }
            case "attack": stage.attack(Int(n.first ?? 1))
            case "turn" where n.count == 2: stage.script { $0.yaw = n[0] * RAD; $0.pitch = n[1] * RAD }
            case "size": stage.script { $0.unit = Pose.fit(stage.graph?.scene.bounds ?? Rect(x: 0, y: 0, w: 106, h: 72)) * (n.first ?? 1) }
            case "reset": stage.reset()
            case "watch":
                // 손짓을 보내는 동안 자세를 적는다
                for _ in 0..<Int((n.first ?? 10) * 5) { print("지금 \(stage.report)"); try? await Task.sleep(for: .milliseconds(200)) }
            case "spin":
                stage.forgetCosts()
                let end = Date.now.addingTimeInterval(Double(n.first ?? 5))
                while Date.now < end { stage.script { $0.yaw += 1.5 * RAD; $0.pitch = 25 * RAD + 60 * RAD * sin($0.yaw) }; try? await Task.sleep(for: .milliseconds(11)) }
            default: break
            }
            print("대본 \(line) | \(stage.report)")
            // 밖에서 이 줄을 보고 그림을 찍는다. 다 찍을 때까지 기다린다
            if p[0] == "shot" { try? await Task.sleep(for: .seconds(1.2)) }
        }
    }
}

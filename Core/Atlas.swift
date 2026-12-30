// 그림 한 장에 색과 기호를 모두 담는다. 모든 것이 재질 하나를 나눠 쓰므로 자원 하나가 한 번에 그려진다.
import CoreGraphics
import CoreText
import Foundation
import simd
import UIKit

nonisolated enum Ink {
    static let space = CGColorSpace(name: CGColorSpace.sRGB)!
    static func cg(_ c: RGB, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: space, components: [CGFloat(c.v.x), CGFloat(c.v.y), CGFloat(c.v.z), a])! }
    static func line(_ s: String, _ size: CGFloat, _ weight: UIFont.Weight, _ color: CGColor, mono: Bool = false) -> CTLine {
        let f = mono ? UIFont.monospacedSystemFont(ofSize: size, weight: weight) : UIFont.systemFont(ofSize: size, weight: weight)
        return CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: f, NSAttributedString.Key(kCTForegroundColorAttributeName as String): color]))
    }
    static func width(_ l: CTLine) -> CGFloat { CGFloat(CTLineGetTypographicBounds(l, nil, nil, nil)) }
}

final class Atlas {
    static let W = 4096, H = 2048, CHIP = 16, CELL = 192
    /// 색 칸이 차지하는 위쪽의 높이
    private static let TOP = 128
    private let ctx: CGContext
    private var chips: [RGB: SIMD2<Float>] = [:]
    private var cells: [String: SIMD4<Float>] = [:]
    var used: (chips: Int, cells: Int) { (chips.count, cells.count) }

    init() {
        ctx = CGContext(data: nil, width: Self.W, height: Self.H, bitsPerComponent: 8, bytesPerRow: 0, space: Ink.space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.setFillColor(CGColor(gray: 0.8, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: Self.W, height: Self.H))
    }
    var image: CGImage { ctx.makeImage()! }

    /// 이 색의 자리. v 는 아래가 0 이다
    func uv(_ c: RGB) -> SIMD2<Float> {
        if let p = chips[c] { return p }
        let i = chips.count, per = Self.W / Self.CHIP
        precondition(i < per * (Self.TOP / Self.CHIP), "색 칸이 모자란다")
        let x = i % per * Self.CHIP, y = Self.H - (i / per + 1) * Self.CHIP
        ctx.setFillColor(Ink.cg(c))
        ctx.fill(CGRect(x: x, y: y, width: Self.CHIP, height: Self.CHIP))
        let p = SIMD2((Float(x) + 8) / Float(Self.W), (Float(y) + 8) / Float(Self.H))
        chips[c] = p
        return p
    }
    /// 그림 칸 하나. (왼쪽, 아래, 오른쪽, 위). 그리는 쪽의 좌표는 가운데가 0, 위가 +, 한 변이 1 이다
    func cell(_ key: String, bg: RGB, _ draw: (CGContext) -> Void) -> SIMD4<Float> {
        if let r = cells[key] { return r }
        let i = cells.count, per = Self.W / Self.CELL, n = Self.CELL
        precondition(i < per * ((Self.H - Self.TOP) / n), "그림 칸이 모자란다")
        let x = i % per * n, y = Self.H - Self.TOP - (i / per + 1) * n
        ctx.saveGState()
        ctx.clip(to: CGRect(x: x, y: y, width: n, height: n))
        ctx.setFillColor(Ink.cg(bg))
        ctx.fill(CGRect(x: x, y: y, width: n, height: n))
        ctx.translateBy(x: CGFloat(x) + CGFloat(n) / 2, y: CGFloat(y) + CGFloat(n) / 2)
        ctx.scaleBy(x: CGFloat(n), y: CGFloat(n))
        draw(ctx)
        ctx.restoreGState()
        let e: Float = 1.5, w = Float(Self.W), h = Float(Self.H)
        let r = SIMD4((Float(x) + e) / w, (Float(y) + e) / h, (Float(x + n) - e) / w, (Float(y + n) - e) / h)
        cells[key] = r
        return r
    }

    /// 블록 밑의 부드러운 그늘. 판의 색에서 조금 어두워진다
    func shadow(on face: RGB) -> SIMD4<Float> {
        cell("그늘\(face.v)", bg: face) { c in
            let dark = face.v * SIMD3<Float>(0.66, 0.69, 0.78)
            let g = CGGradient(colorsSpace: Ink.space, colors: [Ink.cg(RGB(dark)), Ink.cg(RGB(dark), 0.8), Ink.cg(face, 0)] as CFArray, locations: [0, 0.45, 1])!
            c.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 0.49, options: [])
        }
    }
    /// 종류의 기호. y 가 아래로 자라는 좌표로 적었으므로 뒤집어 그린다
    func glyph(_ kind: Kind, type: String?, tone: Tone) -> SIMD4<Float>? {
        guard !kind.glyph.isEmpty else { return nil }
        let bg = tone.paint(RGB(kind.color)), ac = tone.paint(RGB(kind.accent), accent: true)
        let text = kind.glyph == "type" ? Self.family(type) : kind.glyph
        return cell("\(kind.glyph)|\(text)|\(bg.v)|\(ac.v)", bg: bg) { c in
            c.scaleBy(x: 1, y: -1)
            c.setLineCap(.round)
            c.setLineJoin(.round)
            if kind.glyph == "type" {
                c.setFillColor(Ink.cg(ac))
                c.addPath(CGPath(roundedRect: CGRect(x: -0.43, y: -0.245, width: 0.86, height: 0.49), cornerWidth: 0.09, cornerHeight: 0.09, transform: nil))
                c.fillPath()
                Self.text(text, text.count > 4 ? 0.23 : 0.32, .white, c)
            } else { Self.draw(kind.glyph, Ink.cg(ac), c) }
        }
    }
    /// VM 의 계열. A1.Flex → A1
    static func family(_ t: String?) -> String {
        let f = String((t?.split { "._-".contains($0) }.first ?? "VM").prefix(5))
        return f.prefix(1).uppercased() + f.dropFirst()
    }

    private static func text(_ s: String, _ size: CGFloat, _ color: RGB, _ c: CGContext) { text(s, size, Ink.cg(color), c) }
    private static func text(_ s: String, _ size: CGFloat, _ color: CGColor, _ c: CGContext) {
        let l = Ink.line(s, 100, .bold, color), k = size / 100
        c.saveGState()
        c.scaleBy(x: k, y: -k)
        c.textPosition = CGPoint(x: -Ink.width(l) / 2, y: -36)
        CTLineDraw(l, c)
        c.restoreGState()
    }
    private static func draw(_ g: String, _ ink: CGColor, _ c: CGContext) {
        c.setStrokeColor(ink)
        c.setFillColor(ink)
        func ring(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> CGRect { CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2) }
        func path(_ w: CGFloat, _ ps: [[(CGFloat, CGFloat)]], close: Bool = false) {
            c.setLineWidth(w)
            for p in ps { c.addLines(between: p.map { CGPoint(x: $0.0, y: $0.1) }); if close { c.closePath() } }
            c.strokePath()
        }
        func fill(_ p: [(CGFloat, CGFloat)]) { c.addLines(between: p.map { CGPoint(x: $0.0, y: $0.1) }); c.closePath(); c.fillPath() }
        switch g {
        case "globe":
            c.setLineWidth(0.065); c.strokeEllipse(in: ring(0, 0, 0.34, 0.34))
            c.setLineWidth(0.05); c.strokeEllipse(in: ring(0, 0, 0.15, 0.34))
            path(0.05, [[(-0.34, 0), (0.34, 0)]])
        case "k8s":
            c.setLineWidth(0.07); c.strokeEllipse(in: ring(0, 0, 0.25, 0.25))
            path(0.05, [[(0, -0.4), (0, 0.4)], [(-0.4, 0), (0.4, 0)], [(-0.28, -0.28), (0.28, 0.28)], [(0.28, -0.28), (-0.28, 0.28)]])
        case "lb":
            c.fillEllipse(in: ring(0, 0, 0.4, 0.4))
            c.setStrokeColor(Ink.cg(.white)); c.setFillColor(Ink.cg(.white))
            path(0.055, [[(-0.2, 0), (-0.02, 0)], [(-0.02, 0), (0.2, -0.2)], [(-0.02, 0), (0.22, 0)], [(-0.02, 0), (0.2, 0.2)]])
            for (x, y) in [(-0.23, 0), (0.22, -0.21), (0.25, 0), (0.22, 0.21)] as [(CGFloat, CGFloat)] { c.fillEllipse(in: ring(x, y, 0.07, 0.07)) }
        case "star":
            path(0.09, [[(-0.3, -0.2), (0.12, -0.2)], [(-0.3, 0.04), (0.02, 0.04)]])
            c.addLines(between: [(0.18, -0.1), (0.24, 0.06), (0.4, 0.1), (0.24, 0.16), (0.18, 0.32), (0.12, 0.16), (-0.02, 0.1), (0.12, 0.06)].map { CGPoint(x: $0.0, y: $0.1) })
            c.fillPath()
        case "fx": path(0.09, [[(-0.17, -0.27), (-0.07, -0.27), (0.18, 0.27)], [(-0.01, -0.06), (-0.19, 0.27)]])
        case "bolt": fill([(0.08, -0.34), (-0.2, 0.06), (0, 0.06), (-0.08, 0.34), (0.2, -0.08), (0, -0.08)])
        case "play": fill([(-0.16, -0.26), (0.28, 0), (-0.16, 0.26)])
        case "flame": fill([(0.02, -0.34), (0.2, -0.04), (0.24, 0.14), (0.14, 0.32), (-0.14, 0.32), (-0.24, 0.12), (-0.12, -0.06), (-0.06, 0.04)])
        case "code": path(0.08, [[(-0.16, -0.2), (-0.36, 0), (-0.16, 0.2)], [(0.16, -0.2), (0.36, 0), (0.16, 0.2)]])
        case "search":
            c.setLineWidth(0.075); c.strokeEllipse(in: ring(-0.06, -0.06, 0.2, 0.2))
            path(0.1, [[(0.1, 0.1), (0.29, 0.29)]])
        case "disk":
            c.setLineWidth(0.06); c.strokeEllipse(in: ring(0, 0, 0.27, 0.27))
            c.fillEllipse(in: ring(0, 0, 0.08, 0.08))
        case "bucket":
            path(0.055, [[(-0.22, -0.14), (0.22, -0.14), (0.15, 0.22), (-0.15, 0.22)]], close: true)
            c.strokeEllipse(in: ring(0, -0.14, 0.22, 0.07))
        case "gate":
            c.setLineWidth(0.07)
            c.move(to: CGPoint(x: -0.24, y: 0.24)); c.addLine(to: CGPoint(x: -0.24, y: -0.02))
            c.addArc(center: CGPoint(x: 0, y: -0.02), radius: 0.24, startAngle: .pi, endAngle: 0, clockwise: false)
            c.addLine(to: CGPoint(x: 0.24, y: 0.24)); c.strokePath()
            path(0.07, [[(-0.36, 0.24), (0.36, 0.24)], [(0, -0.02), (0, 0.24)]])
        case "swap": path(0.075, [[(-0.26, -0.1), (0.22, -0.1), (0.08, -0.24)], [(0.26, 0.1), (-0.22, 0.1), (-0.08, 0.24)]])
        case "bell":
            c.setLineWidth(0.065)
            c.move(to: CGPoint(x: -0.26, y: 0.14))
            c.addCurve(to: CGPoint(x: 0, y: -0.26), control1: CGPoint(x: -0.12, y: 0.04), control2: CGPoint(x: -0.2, y: -0.26))
            c.addCurve(to: CGPoint(x: 0.26, y: 0.14), control1: CGPoint(x: 0.2, y: -0.26), control2: CGPoint(x: 0.12, y: 0.04))
            c.closePath(); c.strokePath()
            path(0.065, [[(-0.05, 0.26), (0.05, 0.26)]])
        default: text(g, g.count > 2 ? 0.34 : 0.46, ink, c)
        }
    }
}

// swift scripts/svg2png.swift <svg> <png>  SVG 를 1024 점 PNG 로 그린다
import AppKit
let a = CommandLine.arguments, img = NSImage(contentsOfFile: a[1])!
let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
img.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 1024))
try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[2]))

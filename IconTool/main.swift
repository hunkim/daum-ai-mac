// 앱 아이콘 — 흰 라운드 사각형 위 이음 캐릭터
import Cocoa
let S: CGFloat = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(S), pixelsHigh: Int(S), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
let cg = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
cg.translateBy(x: 0, y: S); cg.scaleBy(x: 1, y: -1)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)
let bg = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
NSGradient(starting: .white, ending: NSColor(srgbRed: 0.95, green: 0.95, blue: 0.97, alpha: 1))!.draw(in: bg, angle: 90)
let tr = NSAffineTransform(); tr.translateX(by: 172, yBy: 150); tr.scale(by: 6.8); tr.concat()
drawIeum(lift: 0, look: 0, blink: false, shadow: false)
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))

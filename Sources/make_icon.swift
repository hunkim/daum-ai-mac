import Cocoa
let S: CGFloat = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(S), pixelsHigh: Int(S), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let path = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
NSGradient(colors: [NSColor(srgbRed: 0.20, green: 0.45, blue: 1.00, alpha: 1),
                    NSColor(srgbRed: 0.62, green: 0.36, blue: 1.00, alpha: 1),
                    NSColor(srgbRed: 1.00, green: 0.55, blue: 0.30, alpha: 1)])!.draw(in: path, angle: -45)
let s = NSAttributedString(string: "AI", attributes: [.font: NSFont.systemFont(ofSize: 360, weight: .heavy),
                                                       .foregroundColor: NSColor.white])
let sz = s.size()
s.draw(at: NSPoint(x: (S - sz.width) / 2, y: (S - sz.height) / 2))
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))

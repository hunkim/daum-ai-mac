// 이음 캐릭터 — 이음큐브 로고 모양에 눈·볼·입을 더한 버전.
// 100×100 단위 좌표(위쪽이 y=0)로 그린다. 호출 전 컨텍스트는 flipped + 스케일 상태여야 한다.
import Cocoa

private func C(_ r: Int, _ g: Int, _ b: Int, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: a)
}

private func quad(_ p: NSBezierPath, to: NSPoint, ctrl c: NSPoint) {
    let p0 = p.currentPoint
    p.curve(to: to,
            controlPoint1: NSPoint(x: p0.x + (c.x - p0.x) * 2 / 3, y: p0.y + (c.y - p0.y) * 2 / 3),
            controlPoint2: NSPoint(x: to.x + (c.x - to.x) * 2 / 3, y: to.y + (c.y - to.y) * 2 / 3))
}

private func gradient(_ stops: [(NSColor, CGFloat)]) -> NSGradient {
    let locs: [CGFloat] = stops.map { $0.1 }
    return locs.withUnsafeBufferPointer {
        NSGradient(colors: stops.map { $0.0 }, atLocations: $0.baseAddress, colorSpace: .sRGB)!
    }
}

struct IeumPose {
    var lift: CGFloat = 0        // 위로 뜬 정도
    var lookX: CGFloat = 0       // 눈동자 방향
    var lookY: CGFloat = 0
    var eyeOpen: CGFloat = 1     // 1 = 뜸, 0 = 감음
    var happy = false            // ^ ^ 웃는 눈
    var star: CGFloat = 1        // 별 크기 (반짝임)
    var squash: CGFloat = 0      // + 납작, - 길쭉
    var shadow = true
}

func drawIeum(lift: CGFloat = 0, look: CGFloat = 0, blink: Bool = false, shadow: Bool = true) {
    var p = IeumPose(); p.lift = lift; p.lookX = look; p.eyeOpen = blink ? 0 : 1; p.shadow = shadow
    drawIeum(p)
}

func drawIeum(_ pose: IeumPose) {
    let lift = pose.lift
    func P(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: x, y: y - lift) }

    if pose.shadow {
        let sw = 50 * (1 - lift / 25)
        C(0, 0, 0, 0.15).setFill()
        NSBezierPath(ovalIn: NSRect(x: 50 - sw / 2, y: 94, width: sw, height: 5)).fill()
    }

    NSGraphicsContext.saveGraphicsState()
    if pose.squash != 0 {
        let t = NSAffineTransform()
        t.translateX(by: 50, yBy: 94 - lift)
        t.scaleX(by: 1 + pose.squash, yBy: 1 - pose.squash)
        t.translateX(by: -50, yBy: -(94 - lift))
        t.concat()
    }

    // 몸통 (이음큐브 로고 실루엣)
    let body = NSBezierPath()
    body.move(to: P(50, 76))
    body.curve(to: P(36, 86), controlPoint1: P(44, 76), controlPoint2: P(40, 80))
    body.curve(to: P(13, 84), controlPoint1: P(31, 94), controlPoint2: P(16, 94))
    body.curve(to: P(20, 30), controlPoint1: P(9, 70), controlPoint2: P(10, 46))
    body.curve(to: P(80, 30), controlPoint1: P(30, 12), controlPoint2: P(70, 12))
    body.curve(to: P(87, 84), controlPoint1: P(90, 46), controlPoint2: P(91, 70))
    body.curve(to: P(64, 86), controlPoint1: P(84, 94), controlPoint2: P(69, 94))
    body.curve(to: P(50, 76), controlPoint1: P(60, 80), controlPoint2: P(56, 76))
    body.close()

    NSGraphicsContext.saveGraphicsState()
    body.addClip()
    gradient([(C(255, 35, 70), 0), (C(255, 77, 109), 0.55), (C(58, 141, 255), 1)])
        .draw(from: P(50, 14), to: P(50, 94), options: [.drawsBeforeStartingLocation, .drawsAfterEndingLocation])
    func radial(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ stops: [(NSColor, CGFloat)]) {
        gradient(stops).draw(fromCenter: P(cx, cy), radius: 0, toCenter: P(cx, cy), radius: r, options: [])
    }
    radial(12, 78, 42, [(C(169, 91, 255), 0), (C(255, 61, 154, 0.85), 0.45), (C(255, 61, 154, 0), 1)])
    radial(90, 66, 40, [(C(255, 194, 26), 0), (C(255, 154, 31, 0.85), 0.5), (C(255, 154, 31, 0), 1)])
    radial(50, 96, 26, [(C(58, 141, 255), 0), (C(58, 141, 255, 0), 1)])
    radial(80, 92, 22, [(C(34, 199, 184), 0), (C(34, 199, 184, 0), 1)])
    C(255, 255, 255, 0.28).setFill()
    NSBezierPath(ovalIn: NSRect(origin: P(25, 23), size: NSSize(width: 18, height: 10))).fill()
    NSGraphicsContext.restoreGraphicsState()

    // 이마의 별 (반짝임)
    let k = pose.star, sc = P(50, 30.5)
    func SP(_ dx: CGFloat, _ dy: CGFloat) -> NSPoint { NSPoint(x: sc.x + dx * k, y: sc.y + dy * k) }
    let star = NSBezierPath()
    star.move(to: SP(0, -8.5))
    quad(star, to: SP(8, 0), ctrl: SP(1.6, -1.5))
    quad(star, to: SP(0, 8.5), ctrl: SP(1.6, 1.5))
    quad(star, to: SP(-8, 0), ctrl: SP(-1.6, 1.5))
    quad(star, to: SP(0, -8.5), ctrl: SP(-1.6, -1.5))
    star.close()
    NSColor.white.setFill(); star.fill()

    // 눈
    let ink = C(27, 23, 48)
    for ex in [38, 62] as [CGFloat] {
        if pose.happy {
            let a = NSBezierPath()
            a.move(to: P(ex - 4.5, 55))
            quad(a, to: P(ex + 4.5, 55), ctrl: P(ex, 46))
            a.lineWidth = 2.6; a.lineCapStyle = .round
            ink.setStroke(); a.stroke()
            continue
        }
        let x = ex + pose.lookX, cy: CGFloat = 53 + pose.lookY
        let h = max(13 * pose.eyeOpen, 2.6)
        ink.setFill()
        NSBezierPath(roundedRect: NSRect(origin: P(x - 5, cy - h / 2), size: NSSize(width: 10, height: h)),
                     xRadius: 5, yRadius: min(5, h / 2)).fill()
        if pose.eyeOpen > 0.5 {
            NSColor.white.setFill()
            NSBezierPath(ovalIn: NSRect(origin: P(x, cy - 4.2), size: NSSize(width: 3.6, height: 3.6))).fill()
        }
    }
    // 볼
    C(255, 150, 180, 0.6).setFill()
    NSBezierPath(ovalIn: NSRect(origin: P(24.5, 59.4), size: NSSize(width: 9, height: 5.2))).fill()
    NSBezierPath(ovalIn: NSRect(origin: P(66.5, 59.4), size: NSSize(width: 9, height: 5.2))).fill()
    // 입
    let m = NSBezierPath()
    m.move(to: P(46, 62))
    quad(m, to: P(54, 62), ctrl: P(50, 66))
    m.lineWidth = 2.2; m.lineCapStyle = .round
    ink.setStroke(); m.stroke()
    NSGraphicsContext.restoreGraphicsState()
}

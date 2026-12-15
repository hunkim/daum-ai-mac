// Daum AI — ai.daum.net/moai 를 감싸는 가벼운 macOS 앱
import Cocoa
import WebKit
import Carbon.HIToolbox

let homeURL = URL(string: "https://ai.daum.net/moai")!
let internalDomains = ["daum.net", "kakao.com", "daumcdn.net", "kakaocdn.net", "kakao.co.kr"]
let safariUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

func isInternal(_ url: URL) -> Bool {
    guard let host = url.host?.lowercased() else { return true }
    return internalDomains.contains { host == $0 || host.hasSuffix("." + $0) }
}

func askURL(_ q: String) -> URL {
    var c = URLComponents(url: homeURL, resolvingAgainstBaseURL: false)!
    c.queryItems = [URLQueryItem(name: "w", value: "ai"), URLQueryItem(name: "q", value: q)]
    return c.url!
}


// MARK: - 이음둥둥이 (떠다니는 캐릭터)
final class DungPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

final class TrackView: NSView {
    var onExit: (() -> Void)?
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseExited(with e: NSEvent) { onExit?() }
}

final class DungView: NSView {
    var t: CGFloat = 0
    var lookLeft = true
    var onHover: (() -> Void)?
    var onClick: (() -> Void)?
    var onMoved: (() -> Void)?
    private var downMouse = NSPoint.zero
    private var downOrigin = NSPoint.zero
    private var dragged = false

    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with e: NSEvent) { onHover?() }
    override func mouseDown(with e: NSEvent) {
        downMouse = NSEvent.mouseLocation
        downOrigin = window?.frame.origin ?? .zero
        dragged = false
    }
    override func mouseDragged(with e: NSEvent) {
        let p = NSEvent.mouseLocation
        let dx = p.x - downMouse.x, dy = p.y - downMouse.y
        if abs(dx) + abs(dy) > 3 { dragged = true }
        window?.setFrameOrigin(NSPoint(x: downOrigin.x + dx, y: downOrigin.y + dy))
    }
    override func mouseUp(with e: NSEvent) { if dragged { onMoved?() } else { onClick?() } }

    override func draw(_ dirty: NSRect) {
        let b = bounds
        let bob = sin(t) * 4
        // 그림자
        let sw = (b.width - 34) * (1 - bob / 22)
        NSColor.black.withAlphaComponent(0.16).setFill()
        NSBezierPath(ovalIn: NSRect(x: b.midX - sw / 2, y: 3, width: sw, height: 8)).fill()
        // 몸통
        let body = NSRect(x: 10, y: 14 + bob, width: b.width - 20, height: b.height - 26)
        let path = NSBezierPath(roundedRect: body, xRadius: body.width * 0.46, yRadius: body.height * 0.46)
        NSGradient(colors: [NSColor(srgbRed: 0.36, green: 0.58, blue: 1.00, alpha: 1),
                            NSColor(srgbRed: 0.66, green: 0.48, blue: 1.00, alpha: 1),
                            NSColor(srgbRed: 1.00, green: 0.66, blue: 0.42, alpha: 1)])!.draw(in: path, angle: -60)
        // 하이라이트
        NSColor.white.withAlphaComponent(0.35).setFill()
        NSBezierPath(ovalIn: NSRect(x: body.minX + 12, y: body.maxY - 20, width: 18, height: 10)).fill()
        // 눈 (가끔 깜빡임)
        let blink = (Int(t * 10) % 46) < 2
        let cx = body.midX, cy = body.midY + 3
        let look: CGFloat = lookLeft ? -2 : 2
        for dx in [-11.0, 11.0] as [CGFloat] {
            if blink {
                NSColor(white: 0.15, alpha: 1).setFill()
                NSBezierPath(roundedRect: NSRect(x: cx + dx - 6, y: cy - 1, width: 12, height: 2.5), xRadius: 1.2, yRadius: 1.2).fill()
            } else {
                NSColor.white.setFill()
                NSBezierPath(ovalIn: NSRect(x: cx + dx - 6.5, y: cy - 7, width: 13, height: 15)).fill()
                NSColor(white: 0.13, alpha: 1).setFill()
                NSBezierPath(ovalIn: NSRect(x: cx + dx - 3.5 + look, y: cy - 4, width: 7, height: 8)).fill()
            }
        }
        // 볼
        NSColor(srgbRed: 1, green: 0.45, blue: 0.55, alpha: 0.45).setFill()
        NSBezierPath(ovalIn: NSRect(x: cx - 24, y: cy - 13, width: 9, height: 5)).fill()
        NSBezierPath(ovalIn: NSRect(x: cx + 15, y: cy - 13, width: 9, height: 5)).fill()
        // 입
        let m = NSBezierPath()
        m.move(to: NSPoint(x: cx - 4, y: cy - 12))
        m.curve(to: NSPoint(x: cx + 4, y: cy - 12), controlPoint1: NSPoint(x: cx - 2, y: cy - 16), controlPoint2: NSPoint(x: cx + 2, y: cy - 16))
        m.lineWidth = 2; m.lineCapStyle = .round
        NSColor(white: 0.15, alpha: 1).setStroke(); m.stroke()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate, NSTextFieldDelegate {
    var window: NSWindow!
    var webView: WKWebView!
    var hotKeyRef: EventHotKeyRef?
    var titleObs: NSKeyValueObservation?
    var pendingURL: URL?
    // 둥둥이
    var dungPanel: DungPanel!
    var dung: DungView!
    var bubble: NSVisualEffectView!
    var dungField: NSTextField!
    var dungTimer: Timer?
    var dungOnLeft = false
    var dungExpanded = false
    var dungMenuItem: NSMenuItem?
    let dungW: CGFloat = 380, dungH: CGFloat = 96, dungM: CGFloat = 88

    // MARK: lifecycle
    func applicationWillFinishLaunching(_ n: Notification) {
        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(handleGetURL(_:reply:)),
            forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        buildMenu()

        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()          // 로그인 쿠키 유지
        config.preferences.setValue(true, forKey: "developerExtrasEnabled")
        webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = safariUA
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        webView.navigationDelegate = self
        webView.uiDelegate = self
        let z = UserDefaults.standard.double(forKey: "pageZoom")
        webView.pageZoom = z > 0 ? z : 1.0

        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 820),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "Daum AI"
        window.minSize = NSSize(width: 480, height: 400)
        window.isReleasedWhenClosed = false
        window.contentView = webView
        if !window.setFrameUsingName("DaumAIMain") { window.center() }
        window.setFrameAutosaveName("DaumAIMain")

        titleObs = webView.observe(\.title, options: [.new]) { [weak self] wv, _ in
            if let t = wv.title, !t.isEmpty { self?.window.title = t }
        }

        load(pendingURL ?? homeURL)
        pendingURL = nil
        registerHotKey()
        setupDung()
        Updater.shared.start()
        showWindow()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow(); return true
    }

    // daumai://ask?q=질문  (Raycast·Alfred·단축어에서 호출)
    @objc func handleGetURL(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let s = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let u = URLComponents(string: s) else { return }
        let q = u.queryItems?.first(where: { $0.name == "q" })?.value ?? ""
        let target = q.isEmpty ? homeURL : askURL(q)
        if webView == nil { pendingURL = target } else { load(target); showWindow() }
    }

    // MARK: actions
    func load(_ url: URL) { webView.load(URLRequest(url: url)) }

    func showWindow() {
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        webView.evaluateJavaScript(
            "(document.querySelector('textarea[placeholder], textarea, [contenteditable=true]')||{focus(){}}).focus()")
    }

    func toggleWindow() {
        if NSApp.isActive && window.isVisible && window.isKeyWindow { NSApp.hide(nil) } else { showWindow() }
    }

    @objc func newChat(_ s: Any?) { load(homeURL); showWindow() }
    @objc func goHome(_ s: Any?) { load(homeURL) }
    @objc func reload(_ s: Any?) { webView.reload() }
    @objc func goBack(_ s: Any?) { webView.goBack() }
    @objc func goForward(_ s: Any?) { webView.goForward() }
    @objc func zoomIn(_ s: Any?) { setZoom(webView.pageZoom + 0.1) }
    @objc func zoomOut(_ s: Any?) { setZoom(webView.pageZoom - 0.1) }
    @objc func zoomReset(_ s: Any?) { setZoom(1.0) }
    func setZoom(_ z: CGFloat) {
        let v = min(max(z, 0.5), 3.0)
        webView.pageZoom = v
        UserDefaults.standard.set(Double(v), forKey: "pageZoom")
    }
    @objc func copyURL(_ s: Any?) {
        guard let u = webView.url else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(u.absoluteString, forType: .string)
    }
    @objc func openInBrowser(_ s: Any?) { if let u = webView.url { NSWorkspace.shared.open(u) } }

    @objc func quickAsk(_ s: Any?) {
        showWindow()
        let alert = NSAlert()
        alert.messageText = "Daum AI에게 질문"
        alert.informativeText = "새 대화로 바로 질문합니다."
        alert.addButton(withTitle: "질문")
        alert.addButton(withTitle: "취소")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 360, height: 24))
        field.placeholderString = "무엇이든 물어보세요"
        if let clip = NSPasteboard.general.string(forType: .string), clip.count < 300,
           (s as? NSMenuItem)?.tag == 1 { field.stringValue = clip }
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for: window) { [weak self] resp in
            let q = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if resp == .alertFirstButtonReturn, !q.isEmpty { self?.load(askURL(q)) }
        }
    }

    // MARK: 둥둥이
    func setupDung() {
        let W = dungW, H = dungH, M = dungM
        let p = DungPanel(contentRect: NSRect(x: 0, y: 0, width: W, height: H),
                          styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .floating
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        let root = TrackView(frame: NSRect(x: 0, y: 0, width: W, height: H))
        root.onExit = { [weak self] in
            guard let self = self else { return }
            if self.dungField.stringValue.isEmpty { self.collapseDung() }
        }
        p.contentView = root

        bubble = NSVisualEffectView(frame: NSRect(x: 4, y: (H - 46) / 2, width: W - M - 8, height: 46))
        bubble.material = .popover
        bubble.blendingMode = .behindWindow
        bubble.state = .active
        bubble.wantsLayer = true
        bubble.layer?.cornerRadius = 23
        bubble.layer?.masksToBounds = true
        bubble.isHidden = true
        bubble.alphaValue = 0
        dungField = NSTextField(frame: NSRect(x: 18, y: 12, width: bubble.frame.width - 36, height: 22))
        dungField.isBordered = false
        dungField.drawsBackground = false
        dungField.focusRingType = .none
        dungField.font = .systemFont(ofSize: 15)
        dungField.placeholderString = "이음에게 물어보세요 ↵"
        dungField.target = self
        dungField.action = #selector(dungSubmit(_:))
        dungField.delegate = self
        bubble.addSubview(dungField)
        root.addSubview(bubble)

        dung = DungView(frame: NSRect(x: W - M, y: (H - M) / 2, width: M, height: M))
        dung.onHover = { [weak self] in self?.expandDung() }
        dung.onClick = { [weak self] in self?.showWindow() }
        dung.onMoved = { [weak self] in self?.saveDungPosition() }
        root.addSubview(dung)
        dungPanel = p

        let d = UserDefaults.standard
        if d.object(forKey: "dungX") != nil {
            p.setFrameOrigin(NSPoint(x: d.double(forKey: "dungX"), y: d.double(forKey: "dungY")))
        } else if let vf = NSScreen.main?.visibleFrame {
            p.setFrameOrigin(NSPoint(x: vf.maxX - W - 16, y: vf.minY + 40))
        }
        if d.object(forKey: "dungVisible") == nil || d.bool(forKey: "dungVisible") { showDung() }
    }

    func showDung() {
        dungPanel.orderFrontRegardless()
        dungTimer?.invalidate()
        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            guard let dung = self?.dung else { return }
            dung.t += 0.09
            dung.needsDisplay = true
        }
        RunLoop.main.add(t, forMode: .common)
        dungTimer = t
        dungMenuItem?.state = .on
        UserDefaults.standard.set(true, forKey: "dungVisible")
    }

    func hideDung() {
        collapseDung()
        dungPanel.orderOut(nil)
        dungTimer?.invalidate(); dungTimer = nil
        dungMenuItem?.state = .off
        UserDefaults.standard.set(false, forKey: "dungVisible")
    }

    @objc func toggleDung(_ s: Any?) { dungPanel.isVisible ? hideDung() : showDung() }

    func saveDungPosition() {
        let mascotX = dungPanel.frame.minX + dung.frame.minX
        let o = NSPoint(x: mascotX - (dungW - dungM), y: dungPanel.frame.minY) // 기본(오른쪽) 배치 기준으로 저장
        UserDefaults.standard.set(Double(o.x), forKey: "dungX")
        UserDefaults.standard.set(Double(o.y), forKey: "dungY")
    }

    func layoutDung(left: Bool) {
        guard left != dungOnLeft else { return }
        let mascotX = dungPanel.frame.minX + dung.frame.minX
        let newDungX: CGFloat = left ? 0 : dungW - dungM
        dung.frame.origin.x = newDungX
        bubble.frame.origin.x = left ? dungM + 4 : 4
        dungPanel.setFrameOrigin(NSPoint(x: mascotX - newDungX, y: dungPanel.frame.minY))
        dung.lookLeft = !left
        dungOnLeft = left
    }

    func expandDung() {
        guard !dungExpanded else { return }
        dungExpanded = true
        let screen = dungPanel.screen ?? NSScreen.main
        let mascotX = dungPanel.frame.minX + dung.frame.minX
        if let vf = screen?.visibleFrame { layoutDung(left: mascotX - (dungW - dungM) < vf.minX) }
        bubble.isHidden = false
        NSAnimationContext.runAnimationGroup { $0.duration = 0.18; bubble.animator().alphaValue = 1 }
        dungPanel.makeKey()
        dungPanel.makeFirstResponder(dungField)
    }

    func collapseDung() {
        guard dungExpanded else { return }
        dungExpanded = false
        dungField.stringValue = ""
        dungPanel.makeFirstResponder(nil)
        if dungPanel.isKeyWindow && !NSApp.isActive {   // 키보드 포커스를 원래 앱으로 돌려줌
            dungPanel.orderOut(nil); dungPanel.orderFrontRegardless()
        }
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.15; bubble.animator().alphaValue = 0 },
                                             completionHandler: { [weak self] in
            guard let self = self, !self.dungExpanded else { return }
            self.bubble.isHidden = true
        })
    }

    @objc func dungSubmit(_ s: Any?) {
        let q = dungField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        collapseDung()
        guard !q.isEmpty else { return }
        load(askURL(q))
        showWindow()
    }

    func control(_ c: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        if c === dungField && sel == #selector(NSResponder.cancelOperation(_:)) { collapseDung(); return true }
        return false
    }

    // MARK: global hotkey  ⌥⇧Space  (Carbon — 손쉬운 사용 권한 불필요)
    func registerHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { (NSApp.delegate as? AppDelegate)?.toggleWindow() }
            return noErr
        }, 1, &spec, nil, nil)
        let id = EventHotKeyID(signature: OSType(0x44414941), id: 1) // 'DAIA'
        RegisterEventHotKey(UInt32(kVK_Space), UInt32(optionKey | shiftKey), id,
                            GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    // MARK: navigation — 외부 링크는 기본 브라우저로
    func webView(_ wv: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let url = action.request.url, let scheme = url.scheme?.lowercased() {
            if scheme == "http" || scheme == "https" {
                if action.navigationType == .linkActivated, !isInternal(url) {
                    NSWorkspace.shared.open(url); decisionHandler(.cancel); return
                }
            } else if scheme != "about" && scheme != "blob" && scheme != "data" {
                NSWorkspace.shared.open(url); decisionHandler(.cancel); return   // mailto:, kakaotalk: 등
            }
        }
        if action.shouldPerformDownload { decisionHandler(.download); return }
        decisionHandler(.allow)
    }

    // MARK: downloads — ~/Downloads 에 저장 후 Finder에서 표시
    func webView(_ wv: WKWebView, decidePolicyFor resp: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        var attach = false
        if let h = resp.response as? HTTPURLResponse,
           let cd = h.value(forHTTPHeaderField: "Content-Disposition")?.lowercased(),
           cd.contains("attachment") { attach = true }
        decisionHandler((attach || !resp.canShowMIMEType) ? .download : .allow)
    }
    func webView(_ wv: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }
    func webView(_ wv: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                  suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        let dir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        let name = suggestedFilename.isEmpty ? "download" : suggestedFilename
        let base = (name as NSString).deletingPathExtension, ext = (name as NSString).pathExtension
        var dest = dir.appendingPathComponent(name), n = 1
        while FileManager.default.fileExists(atPath: dest.path) {
            dest = dir.appendingPathComponent(ext.isEmpty ? "\(base) (\(n))" : "\(base) (\(n)).\(ext)"); n += 1
        }
        completionHandler(dest)
    }
    func downloadDidFinish(_ download: WKDownload) {
        if let u = download.progress.fileURL { NSWorkspace.shared.activateFileViewerSelecting([u]) }
        NSSound(named: "Glass")?.play()
    }
    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        let a = NSAlert(); a.messageText = "다운로드 실패"; a.informativeText = error.localizedDescription
        a.beginSheetModal(for: window) { _ in }
    }

    // target=_blank / window.open
    func webView(_ wv: WKWebView, createWebViewWith config: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url {
            if isInternal(url) { wv.load(action.request) } else { NSWorkspace.shared.open(url) }
        }
        return nil
    }

    func webView(_ wv: WKWebView, didFail nav: WKNavigation!, withError e: Error) { }

    // 파일 첨부
    func webView(_ wv: WKWebView, runOpenPanelWith p: WKOpenPanelParameters,
                 initiatedByFrame f: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = p.allowsMultipleSelection
        panel.canChooseDirectories = p.allowsDirectories
        panel.canChooseFiles = true
        panel.beginSheetModal(for: window) { completionHandler($0 == .OK ? panel.urls : nil) }
    }

    // 음성 입력(마이크)
    @available(macOS 12.0, *)
    func webView(_ wv: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame f: WKFrameInfo, type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        let host = origin.host.lowercased()
        decisionHandler(internalDomains.contains { host == $0 || host.hasSuffix("." + $0) } ? .grant : .prompt)
    }

    // JS alert / confirm
    func webView(_ wv: WKWebView, runJavaScriptAlertPanelWithMessage m: String,
                 initiatedByFrame f: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let a = NSAlert(); a.messageText = m; a.addButton(withTitle: "확인")
        a.beginSheetModal(for: window) { _ in completionHandler() }
    }
    func webView(_ wv: WKWebView, runJavaScriptConfirmPanelWithMessage m: String,
                 initiatedByFrame f: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let a = NSAlert(); a.messageText = m
        a.addButton(withTitle: "확인"); a.addButton(withTitle: "취소")
        a.beginSheetModal(for: window) { completionHandler($0 == .alertFirstButtonReturn) }
    }

    // MARK: menu
    func buildMenu() {
        let main = NSMenu()
        func sub(_ title: String, _ items: [NSMenuItem]) {
            let host = NSMenuItem(); let m = NSMenu(title: title)
            items.forEach { m.addItem($0) }; host.submenu = m; main.addItem(host)
        }
        func item(_ t: String, _ a: Selector?, _ k: String, _ mods: NSEvent.ModifierFlags = .command,
                  mine: Bool = true, tag: Int = 0) -> NSMenuItem {
            let i = NSMenuItem(title: t, action: a, keyEquivalent: k)
            i.keyEquivalentModifierMask = mods; i.tag = tag
            if mine { i.target = self }
            return i
        }
        sub("Daum AI", [
            item("Daum AI 정보", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), "", mine: false),
            { let i = item("업데이트 확인…", #selector(Updater.checkNow(_:)), "", mine: false)
              i.target = Updater.shared; return i }(),
            .separator(),
            item("Daum AI 가리기", #selector(NSApplication.hide(_:)), "h", mine: false),
            item("기타 가리기", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option], mine: false),
            .separator(),
            item("Daum AI 종료", #selector(NSApplication.terminate(_:)), "q", mine: false),
        ])
        sub("대화", [
            item("새 대화", #selector(newChat(_:)), "n"),
            item("빠른 질문…", #selector(quickAsk(_:)), "k"),
            item("클립보드로 질문…", #selector(quickAsk(_:)), "k", [.command, .shift], tag: 1),
            .separator(),
            item("현재 대화 링크 복사", #selector(copyURL(_:)), "c", [.command, .shift]),
            item("브라우저에서 열기", #selector(openInBrowser(_:)), "o", [.command, .option]),
        ])
        sub("편집", [
            item("실행 취소", Selector(("undo:")), "z", mine: false),
            item("실행 복귀", Selector(("redo:")), "z", [.command, .shift], mine: false),
            .separator(),
            item("오려두기", #selector(NSText.cut(_:)), "x", mine: false),
            item("복사하기", #selector(NSText.copy(_:)), "c", mine: false),
            item("붙여넣기", #selector(NSText.paste(_:)), "v", mine: false),
            item("전체 선택", #selector(NSText.selectAll(_:)), "a", mine: false),
        ])
        sub("보기", [
            item("새로고침", #selector(reload(_:)), "r"),
            item("홈", #selector(goHome(_:)), "h", [.command, .shift]),
            item("뒤로", #selector(goBack(_:)), "["),
            item("앞으로", #selector(goForward(_:)), "]"),
            .separator(),
            item("확대", #selector(zoomIn(_:)), "="),
            item("축소", #selector(zoomOut(_:)), "-"),
            item("실제 크기", #selector(zoomReset(_:)), "0"),
            .separator(),
            item("전체 화면", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control], mine: false),
            .separator(),
            item("이음둥둥이 보이기", #selector(toggleDung(_:)), "d", [.command, .shift]),
        ])
        dungMenuItem = main.items.last?.submenu?.items.last
        let winItems = [
            item("최소화", #selector(NSWindow.performMiniaturize(_:)), "m", mine: false),
            item("닫기", #selector(NSWindow.performClose(_:)), "w", mine: false),
        ]
        sub("윈도우", winItems)
        NSApp.mainMenu = main
        NSApp.windowsMenu = main.items.last?.submenu
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()

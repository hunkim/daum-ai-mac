// Daum AI — ai.daum.net/moai 를 감싸는 가벼운 macOS 앱
import Cocoa
import WebKit
import Carbon.HIToolbox
import QuartzCore
import ServiceManagement

let homeURL = URL(string: "https://ai.daum.net/moai")!
let internalDomains = ["daum.net", "kakao.com", "daumcdn.net", "kakaocdn.net", "kakao.co.kr"]
// 웹 페이지가 열 수 있는 외부 앱 스킴 — 그 밖의 스킴(file: 등)은 막음
let externalSchemes: Set<String> = ["mailto", "tel", "sms", "kakaotalk", "kakaolink", "kakaoplus"]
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

    // 앱이 활성화되지 않은 채로 키 입력을 받는 패널이라 ⌘V 같은 편집 단축키가 메뉴를 거치면
    // 엉뚱하게 동작할 수 있다 — 여기서 입력창에 직접 처리한다. (키 코드로 판별: 한글 입력 상태에서도 동작)
    override func performKeyEquivalent(with e: NSEvent) -> Bool {
        if e.type == .keyDown, let tv = firstResponder as? NSTextView,
           e.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
            switch Int(e.keyCode) {
            case kVK_ANSI_V:
                // 붙여넣은 글은 한 줄로 펴서 보여 주고 커서를 끝에 둔다 — 바로 보내지 않으므로
                // 이어서 쓰거나 ↵ 로 질문할 수 있다
                if let s = NSPasteboard.general.string(forType: .string) {
                    let flat = s.components(separatedBy: .newlines)
                        .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                        .joined(separator: " ")
                    tv.insertText(flat, replacementRange: tv.selectedRange())
                    tv.scrollRangeToVisible(tv.selectedRange())
                }
                return true
            case kVK_ANSI_C: tv.copy(nil); return true
            case kVK_ANSI_X: tv.cut(nil); return true
            case kVK_ANSI_A: tv.selectAll(nil); return true
            case kVK_ANSI_Z: tv.undoManager?.undo(); return true
            default: break
            }
        }
        return super.performKeyEquivalent(with: e)
    }
}

final class TrackView: NSView {
    var onExit: (() -> Void)?
    var onEnter: (() -> Void)?
    override func mouseEntered(with e: NSEvent) { onEnter?() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseExited(with e: NSEvent) { onExit?() }
}

/// 마우스를 올렸을 때 둥둥이 오른쪽 위에 나오는 작은 X (클릭은 DungView가 처리)
final class DungBadge: NSView {
    override func draw(_ r: NSRect) {
        NSColor(white: 0.2, alpha: 0.9).setFill()
        NSBezierPath(ovalIn: bounds.insetBy(dx: 0.5, dy: 0.5)).fill()
        let b = bounds.insetBy(dx: 5, dy: 5), x = NSBezierPath()
        x.move(to: NSPoint(x: b.minX, y: b.minY)); x.line(to: NSPoint(x: b.maxX, y: b.maxY))
        x.move(to: NSPoint(x: b.minX, y: b.maxY)); x.line(to: NSPoint(x: b.maxX, y: b.minY))
        x.lineWidth = 1.5; x.lineCapStyle = .round
        NSColor.white.setStroke(); x.stroke()
    }
}

final class DungView: NSView {
    // 캐릭터 그림·애니메이션은 web/ieum.html(SVG) — 앱 번들 Resources/ieum.html 로 들어감
    var lookLeft = true { didSet { js("setFacing(\(lookLeft))") } }
    var happy = false { didSet { if happy != oldValue { js("setHappy(\(happy))"); badge.isHidden = !happy } } }
    var onHover: (() -> Void)?
    var onClick: (() -> Void)?
    var onMenu: (() -> Void)?
    var onMoved: (() -> Void)?
    private let web: WKWebView
    private let badge: DungBadge
    private var downOnBadge = false
    private var downMouse = NSPoint.zero
    private var downOrigin = NSPoint.zero
    private var dragged = false

    override init(frame: NSRect) {
        web = WKWebView(frame: NSRect(origin: .zero, size: frame.size), configuration: WKWebViewConfiguration())
        badge = DungBadge(frame: NSRect(x: frame.width - 16, y: frame.height - 16, width: 16, height: 16))
        badge.isHidden = true
        super.init(frame: frame)
        web.autoresizingMask = [.width, .height]
        web.setValue(false, forKey: "drawsBackground")
        if #available(macOS 12.0, *) { web.underPageBackgroundColor = .clear }
        addSubview(web)
        addSubview(badge)
        if let url = Bundle.main.url(forResource: "ieum", withExtension: "html") {
            web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    private func js(_ code: String) { web.evaluateJavaScript(code, completionHandler: nil) }

    // 마우스는 웹뷰가 아니라 이 뷰가 받음
    override func hitTest(_ p: NSPoint) -> NSView? { frame.contains(p) ? self : nil }
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with e: NSEvent) { onHover?() }
    override func rightMouseDown(with e: NSEvent) {}
    override func mouseDown(with e: NSEvent) {
        downMouse = NSEvent.mouseLocation
        downOrigin = window?.frame.origin ?? .zero
        dragged = false
        downOnBadge = onBadge(e)
    }
    private func onBadge(_ e: NSEvent) -> Bool {
        !badge.isHidden && badge.frame.insetBy(dx: -2, dy: -2).contains(convert(e.locationInWindow, from: nil))
    }
    override func mouseDragged(with e: NSEvent) {
        let p = NSEvent.mouseLocation
        let dx = p.x - downMouse.x, dy = p.y - downMouse.y
        if abs(dx) + abs(dy) > 3 { dragged = true }
        window?.setFrameOrigin(NSPoint(x: downOrigin.x + dx, y: downOrigin.y + dy))
    }
    override func mouseUp(with e: NSEvent) {
        if dragged { onMoved?() }
        else if downOnBadge { if onBadge(e) { onMenu?() } }
        else if e.modifierFlags.contains(.control) { onMenu?() }   // ⌃클릭 = 오른쪽 클릭
        else { onClick?() }
    }
    override func rightMouseUp(with e: NSEvent) { onMenu?() }
}

final class AppDelegate: NSObject, NSApplicationDelegate, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate, NSTextFieldDelegate, NSWindowDelegate {
    var window: NSWindow!
    var webView: WKWebView!
    var hotKeyRef: EventHotKeyRef?
    var titleObs: NSKeyValueObservation?
    var pendingURL: URL?
    var popups: [NSWindow] = []
    // 둥둥이
    var dungPanel: DungPanel!
    var dung: DungView!
    var bubble: NSVisualEffectView!
    var dungField: NSTextField!
    var dungOnLeft = false
    var dungExpanded = false
    var dungSnooze: DispatchWorkItem?
    var dungAutoHidden = false   // 전체 화면이라 잠시 숨긴 상태 (사용자가 끈 것과 구분)
    var pendingCollapse: DispatchWorkItem?
    var dungMenuItem: NSMenuItem?
    var loginMenuItem: NSMenuItem?
    let dungW: CGFloat = 344, dungH: CGFloat = 58, dungM: CGFloat = 52   // 둥둥이 52pt (처음 88pt)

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
        // 웹 인스펙터는 개발할 때만:  defaults write com.hunkim.daumai developerExtras -bool true
        if UserDefaults.standard.bool(forKey: "developerExtras") {
            config.preferences.setValue(true, forKey: "developerExtrasEnabled")
        }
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
        CrashReporter.start()
        setupLoginItem()
        // 로그인할 때 자동으로 뜬 경우에는 창을 띄우지 않고 이음둥둥이만 — 창은 둥둥이 클릭이나 ⌥⇧Space 로
        let ev = NSAppleEventManager.shared().currentAppleEvent
        let atLogin = ev?.eventID == kAEOpenApplication
            && ev?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if !atLogin { showWindow() }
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

    // MARK: 로그인 시 자동 실행 (macOS 13+, 기본 켜짐)
    var canBeLoginItem: Bool {
        let p = Bundle.main.bundlePath   // 임시 위치(DMG·translocation)에서 등록하면 사라질 경로가 등록됨
        return !p.contains("AppTranslocation") && !p.hasPrefix("/Volumes/")
    }

    func setupLoginItem() {
        guard #available(macOS 13.0, *) else { loginMenuItem?.isHidden = true; return }
        let d = UserDefaults.standard
        if !d.bool(forKey: "loginItemInitialized"), canBeLoginItem {
            d.set(true, forKey: "loginItemInitialized")   // 처음 한 번만 켬 — 이후에는 사용자가 끈 상태를 존중
            try? SMAppService.mainApp.register()
        }
        loginMenuItem?.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc func toggleLoginItem(_ s: Any?) {
        guard #available(macOS 13.0, *) else { return }
        let svc = SMAppService.mainApp
        do {
            if svc.status == .enabled { try svc.unregister() }
            else if canBeLoginItem { try svc.register() }
            else { throw NSError(domain: NSCocoaErrorDomain, code: 0, userInfo: [NSLocalizedDescriptionKey:
                "Daum AI를 응용 프로그램(Applications) 폴더로 옮긴 뒤 다시 시도해 주세요."]) }
            UserDefaults.standard.set(true, forKey: "loginItemInitialized")
        } catch {
            let a = NSAlert(); a.messageText = "로그인 시 자동 실행을 바꾸지 못했습니다"
            a.informativeText = error.localizedDescription; a.runModal()
        }
        loginMenuItem?.state = svc.status == .enabled ? .on : .off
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
        root.onExit = { [weak self] in self?.scheduleCollapse() }
        root.onEnter = { [weak self] in self?.pendingCollapse?.cancel() }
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
        dung.onMenu = { [weak self] in self?.popUpDungMenu() }
        dung.onMoved = { [weak self] in self?.saveDungPosition() }
        root.addSubview(dung)
        dungPanel = p

        let d = UserDefaults.standard
        if d.object(forKey: "dungX") != nil {
            p.setFrameOrigin(NSPoint(x: d.double(forKey: "dungX"), y: d.double(forKey: "dungY")))
        }
        if d.object(forKey: "dungX") == nil || !dungOnScreen() { resetDungPosition() }
        if d.object(forKey: "dungVisible") == nil || d.bool(forKey: "dungVisible") { showDung() }
        else if let until = d.object(forKey: "dungSnoozeUntil") as? Date { scheduleDungWake(at: until) }

        // 유튜브·슬라이드쇼 등 전체 화면에서는 숨김 — 공간/앱이 바뀔 때만 검사 (폴링 없음)
        for n in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(fullScreenMayHaveChanged), name: n, object: nil)
        }
        fullScreenMayHaveChanged()
    }

    /// 둥둥이(캐릭터 부분)가 지금 연결된 화면 어딘가에 보이는지 — 모니터를 뺀 뒤에는 저장된 위치가 화면 밖일 수 있음
    func dungOnScreen() -> Bool {
        let r = dung.convert(dung.bounds, to: nil).offsetBy(dx: dungPanel.frame.minX, dy: dungPanel.frame.minY)
        return NSScreen.screens.contains { $0.visibleFrame.intersection(r).width >= r.width / 2
                                           && $0.visibleFrame.intersection(r).height >= r.height / 2 }
    }

    func resetDungPosition() {
        guard let vf = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else { return }
        layoutDung(left: false)
        dungPanel.setFrameOrigin(NSPoint(x: vf.maxX - dungW - 16, y: vf.minY + 40))
    }

    @objc func fullScreenMayHaveChanged() {
        updateDungForFullScreen()
        // 전환 애니메이션이 끝난 뒤 한 번 더 확인
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(updateDungForFullScreen), object: nil)
        perform(#selector(updateDungForFullScreen), with: nil, afterDelay: 0.7)
    }

    @objc func updateDungForFullScreen() {
        guard dungPanel.isVisible || dungAutoHidden else { return }   // 사용자가 꺼 둔 상태
        let full = dungScreenIsFullScreen()
        if full, dungPanel.isVisible {
            collapseDung()
            dungPanel.orderOut(nil)
            dungAutoHidden = true
        } else if !full, dungAutoHidden {
            showDung()
        }
    }

    /// 둥둥이가 있는 화면에 메뉴 막대가 없고, 화면을 꽉 채운 창이 있으면 전체 화면으로 본다.
    /// 창 위치·레벨만 읽으므로 화면 기록 권한이 필요 없다.
    func dungScreenIsFullScreen() -> Bool {
        let r = dung.convert(dung.bounds, to: nil).offsetBy(dx: dungPanel.frame.minX, dy: dungPanel.frame.minY)
        guard let primary = NSScreen.screens.first,
              let screen = NSScreen.screens.first(where: { $0.frame.contains(NSPoint(x: r.midX, y: r.midY)) }),
              let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] else { return false }
        var f = screen.frame
        f.origin.y = primary.frame.maxY - f.maxY   // CG 좌표(왼쪽 위 원점)로 변환
        var notch: CGFloat = 0
        if #available(macOS 12.0, *) { notch = screen.safeAreaInsets.top }
        let menuLevel = Int(CGWindowLevelForKey(.mainMenuWindow)), maxLevel = Int(CGWindowLevelForKey(.floatingWindow))
        var covered = false
        for w in list {
            guard let level = w[kCGWindowLayer as String] as? Int, level == menuLevel || (0...maxLevel).contains(level),
                  let bd = w[kCGWindowBounds as String] as? NSDictionary, let b = CGRect(dictionaryRepresentation: bd),
                  b.minX <= f.minX, b.maxX >= f.maxX else { continue }
            if level == menuLevel {
                if b.minY == f.minY { return false }
            } else if b.minY <= f.minY + notch, b.maxY >= f.maxY {
                covered = true
            }
        }
        return covered
    }

    func popUpDungMenu() {
        let m = NSMenu()
        func add(_ title: String, _ action: Selector, hours: Int = 0) {
            let i = m.addItem(withTitle: title, action: action, keyEquivalent: "")
            i.target = self; i.tag = hours
        }
        add("1시간 스누즈", #selector(snoozeDung(_:)), hours: 1)
        add("3시간 스누즈", #selector(snoozeDung(_:)), hours: 3)
        add("1일 스누즈", #selector(snoozeDung(_:)), hours: 24)
        m.addItem(.separator())
        add("숨기기 (⌘⇧D로 다시 보기)", #selector(hideFromDung))
        m.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    @objc func hideFromDung() { hideDung() }

    @objc func snoozeDung(_ i: NSMenuItem) {
        hideDung()
        let until = Date().addingTimeInterval(Double(i.tag) * 3600)
        UserDefaults.standard.set(until, forKey: "dungSnoozeUntil")   // 앱을 다시 켜도 이어짐
        scheduleDungWake(at: until)
    }

    /// 실제 시각 기준이라 Mac이 잠들어 있던 시간도 포함된다. 이미 지난 시각이면 바로 나타난다.
    func scheduleDungWake(at until: Date) {
        let w = DispatchWorkItem { [weak self] in self?.showDung(); self?.updateDungForFullScreen() }
        dungSnooze = w
        DispatchQueue.main.asyncAfter(wallDeadline: .now() + until.timeIntervalSinceNow, execute: w)
    }

    func cancelDungSnooze() {
        dungSnooze?.cancel(); dungSnooze = nil
        UserDefaults.standard.removeObject(forKey: "dungSnoozeUntil")
    }

    func showDung() {
        cancelDungSnooze()
        dungAutoHidden = false
        if !dungOnScreen() { resetDungPosition() }
        dungPanel.orderFrontRegardless()
        dungMenuItem?.state = .on
        UserDefaults.standard.set(true, forKey: "dungVisible")
    }

    func hideDung() {
        cancelDungSnooze()
        dungAutoHidden = false
        collapseDung()
        dungPanel.orderOut(nil)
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
        pendingCollapse?.cancel()
        guard !dungExpanded else { return }
        dungExpanded = true
        let screen = dungPanel.screen ?? NSScreen.main
        let mascotX = dungPanel.frame.minX + dung.frame.minX
        if let vf = screen?.visibleFrame { layoutDung(left: mascotX - (dungW - dungM) < vf.minX) }
        dung.happy = true
        // 둥둥이 쪽에서 미끄러져 나오기
        let home = dungOnLeft ? dungM + 4 : 4
        bubble.frame.origin.x = home + (dungOnLeft ? -14 : 14)
        bubble.alphaValue = 0
        bubble.isHidden = false
        dungPanel.makeKey()
        dungPanel.makeFirstResponder(dungField)
        if let ed = dungField.currentEditor() { ed.selectedRange = NSRange(location: dungField.stringValue.utf16.count, length: 0) }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            bubble.animator().alphaValue = 1
            bubble.animator().setFrameOrigin(NSPoint(x: home, y: bubble.frame.origin.y))
        }
    }

    func scheduleCollapse() {
        pendingCollapse?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.collapseDung() }
        pendingCollapse = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: w)   // 경계에서 깜빡임 방지
    }

    /// 마우스가 떠나면 닫힘. 쓰던 글은 남겨 두고(clear: false), 전송·esc 때만 지움.
    func collapseDung(clear: Bool = false) {
        pendingCollapse?.cancel()
        guard dungExpanded else { return }
        dungExpanded = false
        dung.happy = false
        if clear { dungField.stringValue = "" }
        dungPanel.makeFirstResponder(nil)
        if dungPanel.isKeyWindow && !NSApp.isActive {   // 키보드 포커스를 원래 앱으로 돌려줌
            dungPanel.orderOut(nil); dungPanel.orderFrontRegardless()
        }
        let home = dungOnLeft ? dungM + 4 : 4
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.12
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            bubble.animator().alphaValue = 0
            bubble.animator().setFrameOrigin(NSPoint(x: home + (dungOnLeft ? -10 : 10), y: bubble.frame.origin.y))
        }, completionHandler: { [weak self] in
            guard let self = self, !self.dungExpanded else { return }
            self.bubble.isHidden = true
        })
    }

    @objc func dungSubmit(_ s: Any?) {
        let q = dungField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        collapseDung(clear: true)
        guard !q.isEmpty else { return }
        load(askURL(q))
        showWindow()
    }

    func control(_ c: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        if c === dungField && sel == #selector(NSResponder.cancelOperation(_:)) { collapseDung(clear: true); return true }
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
                // mailto:, kakaotalk: 등 — 허용 목록의 스킴을, 사용자가 메인 프레임에서 직접 누른 링크일 때만 연다
                if externalSchemes.contains(scheme), action.navigationType == .linkActivated,
                   action.sourceFrame.isMainFrame {
                    NSWorkspace.shared.open(url)
                }
                decisionHandler(.cancel); return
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
        let url = action.request.url
        if let url = url, url.host != nil, !isInternal(url) { NSWorkspace.shared.open(url); return nil }
        // 일반 target=_blank 내부 링크는 지금 보던 웹뷰에서 연다
        let isPopup = windowFeatures.width != nil || windowFeatures.height != nil
        if let url = url, url.host != nil, !isPopup { wv.load(action.request); return nil }
        // window.open 팝업(로그인 등)·about:blank 는 별도 창 — 전달받은 config 로 만들어야 opener 연결이 유지되고
        // 메인 대화 화면이 덮이지 않는다
        let size = NSSize(width: CGFloat(windowFeatures.width?.doubleValue ?? 520),
                          height: CGFloat(windowFeatures.height?.doubleValue ?? 680))
        let pv = WKWebView(frame: NSRect(origin: .zero, size: size), configuration: config)
        pv.customUserAgent = safariUA
        pv.navigationDelegate = self
        pv.uiDelegate = self
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                         styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        w.title = "Daum AI"
        w.isReleasedWhenClosed = false
        w.contentView = pv
        w.delegate = self
        w.center()
        popups.append(w)
        w.makeKeyAndOrderFront(nil)
        return pv
    }

    // window.close()
    func webViewDidClose(_ wv: WKWebView) {
        if let w = wv.window, w !== window { w.close() }
    }
    func windowWillClose(_ n: Notification) {
        guard let w = n.object as? NSWindow else { return }
        popups.removeAll { $0 === w }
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
        // 음성 입력을 쓰는 ai.daum.net 의 마이크 요청만 바로 허용 — 카메라와 다른 호스트는 사용자에게 묻는다
        let host = origin.host.lowercased()
        decisionHandler(type == .microphone && host == (homeURL.host ?? "") ? .grant : .prompt)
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
            { let i = item("로그인 시 자동 실행", #selector(toggleLoginItem(_:)), ""); loginMenuItem = i; return i }(),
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

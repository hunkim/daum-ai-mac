// 가벼운 크래시 신고 — 지난 실행이 크래시로 끝났으면 물어보고, 동의하면 내용이 채워진 GitHub 이슈 페이지를 연다.
// 외부 SDK·서버 없음. 앱은 아무것도 보내지 않고, 사용자가 브라우저에서 내용을 보고 직접 제출한다.
import Cocoa

enum CrashReporter {
    static let lastSeenKey = "lastCrashSeen", offKey = "crashReportOff"

    static func start() {
        let d = UserDefaults.standard
        let since = d.object(forKey: lastSeenKey) as? Date
        d.set(Date(), forKey: lastSeenKey)
        // 첫 실행이면 기준 시각만 남김(예전 로그는 신고하지 않음)
        guard let since = since, !d.bool(forKey: offKey) else { return }
        DispatchQueue.global(qos: .utility).async {
            guard let log = latestCrash(since: since), let s = summary(of: log) else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { offer(s) }
        }
    }

    /// ~/Library/Logs/DiagnosticReports 에서 since 이후에 생긴 이 앱의 가장 최근 크래시 로그
    static func latestCrash(since: Date) -> URL? {
        let fm = FileManager.default
        let dir = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/DiagnosticReports")
        let exe = Bundle.main.executableURL?.lastPathComponent ?? "DaumAI"
        guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey]) else { return nil }
        return files
            .filter { $0.lastPathComponent.hasPrefix(exe + "-") && $0.pathExtension == "ips" }
            .compactMap { u -> (URL, Date)? in
                guard let m = (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
                      m > since else { return nil }
                return (u, m)
            }
            .max { $0.1 < $1.1 }?.0
    }

    /// .ips(첫 줄 헤더 JSON + 본문 JSON)에서 신고에 필요한 것만 뽑는다:
    /// 버전·OS·예외 종류·크래시한 스레드의 위쪽 프레임. 파일 경로나 사용자 데이터는 넣지 않는다.
    static func summary(of url: URL) -> String? {
        guard let text = try? String(contentsOf: url, encoding: .utf8), let nl = text.firstIndex(of: "\n") else { return nil }
        func obj(_ s: Substring) -> [String: Any]? {
            (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any]
        }
        guard let head = obj(text[..<nl]), let body = obj(text[text.index(after: nl)...]) else { return nil }

        var lines: [String] = []
        let ver = head["app_version"] as? String ?? "?", build = head["build_version"] as? String ?? "?"
        lines.append("- 앱: \(ver) (\(build))")
        lines.append("- macOS: \(head["os_version"] as? String ?? "?")")
        lines.append("- CPU: \(body["cpuType"] as? String ?? "?")")
        if let ex = body["exception"] as? [String: Any] {
            let parts = ["type", "signal", "subtype"].compactMap { ex[$0] as? String }
            lines.append("- 예외: \(parts.joined(separator: " / "))")
        }
        if let term = body["termination"] as? [String: Any], let ind = term["indicator"] as? String {
            lines.append("- 종료: \(ind)")
        }
        let images = (body["usedImages"] as? [[String: Any]]) ?? []
        if let threads = body["threads"] as? [[String: Any]] {
            let idx = body["faultingThread"] as? Int ?? threads.firstIndex { $0["triggered"] as? Bool == true } ?? 0
            if idx < threads.count, let frames = threads[idx]["frames"] as? [[String: Any]] {
                lines.append("")
                lines.append("크래시한 스레드 \(idx):")
                lines.append("```")
                for (i, f) in frames.prefix(14).enumerated() {
                    let ii = f["imageIndex"] as? Int ?? -1
                    let image = ii >= 0 && ii < images.count ? (images[ii]["name"] as? String ?? "?") : "?"
                    let sym = (f["symbol"] as? String).map { String($0.prefix(90)) }
                        ?? "+\(f["imageOffset"] as? Int ?? 0)"
                    lines.append("\(i) \(image) \(sym)")
                }
                lines.append("```")
            }
        }
        return lines.joined(separator: "\n")
    }

    static func offer(_ summary: String) {
        let a = NSAlert()
        a.messageText = "지난번에 Daum AI가 예기치 않게 종료되었습니다"
        a.informativeText = "신고하면 아래 내용이 채워진 GitHub 이슈 페이지가 브라우저에서 열립니다. "
            + "앱이 직접 보내는 것은 없고, 내용을 확인한 뒤 직접 제출하시면 됩니다.\n\n" + summary
        a.addButton(withTitle: "신고하기")
        a.addButton(withTitle: "닫기")
        a.addButton(withTitle: "다시 묻지 않기")
        NSApp.activate(ignoringOtherApps: true)
        switch a.runModal() {
        case .alertFirstButtonReturn:
            var c = URLComponents(string: "https://github.com/\(updateRepo)/issues/new")!
            c.queryItems = [
                URLQueryItem(name: "title", value: "크래시 신고"),
                URLQueryItem(name: "labels", value: "crash"),
                URLQueryItem(name: "body", value: summary + "\n\n무엇을 하던 중이었나요? (선택)\n"),
            ]
            if let u = c.url { NSWorkspace.shared.open(u) }
        case .alertThirdButtonReturn:
            UserDefaults.standard.set(true, forKey: offKey)
        default: break
        }
    }
}

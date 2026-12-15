// 자동 업데이트 — GitHub Releases 의 최신 DMG 를 받아 앱을 교체하고 다시 실행
import Cocoa
import CryptoKit

let updateRepo = "hunkim/daum-ai-mac"

struct GHRelease: Decodable {
    let tag_name: String
    let body: String?
    let html_url: String
    let assets: [Asset]
    struct Asset: Decodable {
        let name: String
        let browser_download_url: String
        let digest: String?
    }
}

func versionParts(_ s: String) -> [Int] {
    s.trimmingCharacters(in: CharacterSet(charactersIn: "vV")).split(separator: ".").map { Int($0) ?? 0 }
}

func isNewer(_ a: String, than b: String) -> Bool {
    let x = versionParts(a), y = versionParts(b)
    for i in 0..<max(x.count, y.count) {
        let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
        if p != q { return p > q }
    }
    return false
}

final class Updater: NSObject {
    static let shared = Updater()
    private var timer: Timer?
    private var busy = false

    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    func start() {
        reportLastFailure()
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { self.check(userInitiated: false) }
        timer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in
            self?.check(userInitiated: false)
        }
    }

    @objc func checkNow(_ s: Any?) { check(userInitiated: true) }

    /// 설치 스크립트가 실패하면 사유를 남기고 기존 앱을 다시 띄움 — 다시 뜬 앱이 그 사유를 알림.
    /// 실패한 버전은 스크립트가 skipVersion 에 넣어 두어 자동 확인이 같은 알림을 되풀이하지 않음.
    private func reportLastFailure() {
        let d = UserDefaults.standard
        guard let reason = d.string(forKey: "updateFailure") else { return }
        d.removeObject(forKey: "updateFailure")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            let a = NSAlert()
            a.messageText = "업데이트를 설치하지 못했습니다"
            a.informativeText = "사유: \(reason)\n지금 버전(\(self.currentVersion))을 그대로 사용합니다. "
                + "새 버전은 다운로드 페이지에서 직접 받을 수 있습니다.\n로그: ~/Library/Logs/DaumAI-update.log"
            a.addButton(withTitle: "다운로드 페이지 열기")
            a.addButton(withTitle: "닫기")
            NSApp.activate(ignoringOtherApps: true)
            if a.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.open(URL(string: "https://github.com/\(updateRepo)/releases/latest")!)
            }
        }
    }

    func check(userInitiated: Bool) {
        guard !busy else { return }
        let d = UserDefaults.standard
        if !userInitiated, let last = d.object(forKey: "lastUpdateCheck") as? Date,
           Date().timeIntervalSince(last) < 20 * 3600 { return }

        var req = URLRequest(url: URL(string: "https://api.github.com/repos/\(updateRepo)/releases/latest")!)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.timeoutInterval = 20
        URLSession.shared.dataTask(with: req) { data, _, err in
            DispatchQueue.main.async {
                guard let data = data, let rel = try? JSONDecoder().decode(GHRelease.self, from: data) else {
                    if userInitiated { self.info("업데이트를 확인하지 못했습니다", err?.localizedDescription ?? "잠시 뒤 다시 시도해 주세요.") }
                    return
                }
                d.set(Date(), forKey: "lastUpdateCheck")   // 확인에 성공했을 때만 기록 — 실패하면 다음 타이머에서 다시 시도
                if isNewer(rel.tag_name, than: self.currentVersion) {
                    if !userInitiated && d.string(forKey: "skipVersion") == rel.tag_name { return }
                    self.offer(rel)
                } else if userInitiated {
                    self.info("최신 버전입니다", "Daum AI \(self.currentVersion)을(를) 사용 중입니다.")
                }
            }
        }.resume()
    }

    private func info(_ title: String, _ text: String) {
        let a = NSAlert(); a.messageText = title; a.informativeText = text
        NSApp.activate(ignoringOtherApps: true); a.runModal()
    }

    private func offer(_ rel: GHRelease) {
        let a = NSAlert()
        a.messageText = "Daum AI \(rel.tag_name) 업데이트가 있습니다"
        var notes = (rel.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if notes.count > 500 { notes = String(notes.prefix(500)) + "…" }
        a.informativeText = "지금 사용 중인 버전은 \(currentVersion)입니다." + (notes.isEmpty ? "" : "\n\n" + notes)
        a.addButton(withTitle: "지금 업데이트")
        a.addButton(withTitle: "나중에")
        a.addButton(withTitle: "이 버전 건너뛰기")
        NSApp.activate(ignoringOtherApps: true)
        switch a.runModal() {
        case .alertFirstButtonReturn: install(rel)
        case .alertThirdButtonReturn: UserDefaults.standard.set(rel.tag_name, forKey: "skipVersion")
        default: break
        }
    }

    private func install(_ rel: GHRelease) {
        guard let asset = rel.assets.first(where: { $0.name.hasSuffix(".dmg") }),
              let url = URL(string: asset.browser_download_url) else {
            NSWorkspace.shared.open(URL(string: rel.html_url)!); return
        }
        let dest = Bundle.main.bundleURL
        let parent = dest.deletingLastPathComponent().path
        if dest.path.contains("AppTranslocation") || dest.path.hasPrefix("/Volumes/")
            || !FileManager.default.isWritableFile(atPath: parent) {
            info("자동 업데이트를 할 수 없는 위치입니다",
                 "Daum AI를 응용 프로그램(Applications) 폴더로 옮긴 뒤 다시 시도해 주세요. 새 버전 페이지를 엽니다.")
            NSWorkspace.shared.open(URL(string: rel.html_url)!)
            return
        }
        busy = true
        URLSession.shared.downloadTask(with: url) { tmp, resp, err in
            let fail: (String) -> Void = { msg in
                DispatchQueue.main.async { self.busy = false; self.info("업데이트에 실패했습니다", msg) }
            }
            guard let tmp = tmp, (resp as? HTTPURLResponse)?.statusCode == 200 else {
                fail(err?.localizedDescription ?? "다운로드하지 못했습니다."); return
            }
            let dmg = FileManager.default.temporaryDirectory
                .appendingPathComponent("DaumAI-update-\(UUID().uuidString).dmg")
            do { try FileManager.default.moveItem(at: tmp, to: dmg) } catch { fail(error.localizedDescription); return }
            if let digest = asset.digest, digest.hasPrefix("sha256:") {
                guard let data = try? Data(contentsOf: dmg) else { fail("파일을 읽지 못했습니다."); return }
                let h = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                guard h == digest.dropFirst(7).lowercased() else {
                    try? FileManager.default.removeItem(at: dmg)
                    fail("받은 파일의 무결성 확인(SHA-256)에 실패했습니다."); return
                }
            }
            DispatchQueue.main.async { self.runInstaller(dmg: dmg, dest: dest, tag: rel.tag_name) }
        }.resume()
    }

    private func runInstaller(dmg: URL, dest: URL, tag: String) {
        let script = #"""
#!/bin/bash
PID="$1"; DMG="$2"; DEST="$3"; TAG="$4"; BID="$5"
mkdir -p "$HOME/Library/Logs"
exec >>"$HOME/Library/Logs/DaumAI-update.log" 2>&1
echo "== $(date) update $DEST"
for i in $(seq 1 150); do kill -0 "$PID" 2>/dev/null || break; sleep 0.2; done
MNT="$(mktemp -d /tmp/daumai.XXXXXX)"
bail() {
  echo "FAIL: $1"; hdiutil detach "$MNT" -quiet 2>/dev/null; rm -f "$DMG"
  defaults write "$BID" updateFailure "$1"; defaults write "$BID" skipVersion "$TAG"
  open "$DEST"; exit 1
}
hdiutil attach -nobrowse -noautoopen -readonly -mountpoint "$MNT" "$DMG" || bail "attach"
SRC="$MNT/Daum AI.app"
[ -d "$SRC" ] || bail "no app in dmg"
codesign --verify --deep --strict "$SRC" || bail "signature invalid"
team() { codesign -dv "$1" 2>&1 | awk -F= '/^TeamIdentifier=/{print $2}'; }
OLD_TEAM="$(team "$DEST")"; NEW_TEAM="$(team "$SRC")"
if [ -n "$OLD_TEAM" ] && [ "$OLD_TEAM" != "not set" ] && [ "$OLD_TEAM" != "$NEW_TEAM" ]; then
  bail "team mismatch $OLD_TEAM vs $NEW_TEAM"
fi
rm -rf "$DEST.old"
mv "$DEST" "$DEST.old" || bail "move old"
if ! ditto "$SRC" "$DEST"; then
  rm -rf "$DEST"; mv "$DEST.old" "$DEST"; bail "copy"
fi
hdiutil detach "$MNT" -quiet
xattr -dr com.apple.quarantine "$DEST" 2>/dev/null
rm -rf "$DEST.old" "$DMG"; rmdir "$MNT" 2>/dev/null
echo "OK"
open "$DEST"
"""#
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("daumai-update.sh")
        do {
            try script.write(to: path, atomically: true, encoding: .utf8)
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/bash")
            p.arguments = [path.path, String(ProcessInfo.processInfo.processIdentifier), dmg.path, dest.path,
                           tag, Bundle.main.bundleIdentifier ?? "com.hunkim.daumai"]
            try p.run()
            NSApp.terminate(nil)
        } catch {
            busy = false
            info("업데이트에 실패했습니다", error.localizedDescription)
        }
    }
}

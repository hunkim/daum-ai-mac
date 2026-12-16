# Daum AI for Mac

[ai.daum.net](https://ai.daum.net/moai) (이음큐브)를 감싸는 가벼운 네이티브 macOS 앱입니다. Swift 파일 하나로 된 WKWebView 앱이고 외부 의존성이 없습니다.

## 설치
[Releases](https://github.com/hunkim/daum-ai-mac/releases/latest)에서 `Daum-AI.dmg`를 받아 열고, **Daum AI**를 Applications 폴더로 끌어다 놓습니다.

v1.0.4부터 Apple Developer ID로 서명·공증되어 있어 경고 없이 열립니다.

macOS 12 이상, Apple Silicon / Intel.

## 이음둥둥이
화면 위를 떠다니는 캐릭터입니다. 마우스를 올리면 입력창이 열리고, 질문을 쓰고 ↵를 누르면 Daum AI 창에서 답이 열립니다. 끌어서 옮기고, 클릭하면 앱 창을 엽니다. 마우스를 올리면 나오는 X나 오른쪽 클릭으로 스누즈(1시간/3시간/1일)하거나 숨길 수 있습니다. ⌘⇧D로 숨기기/보이기. 유튜브·슬라이드쇼 같은 전체 화면에서는 알아서 숨습니다.

## 단축키
| 키 | 동작 |
|---|---|
| ⌥⇧Space (어디서나) | 창 열기/숨기기 + 입력창 포커스 |
| ⌘N | 새 대화 |
| ⌘K | 빠른 질문 |
| ⌘⇧K | 클립보드 내용으로 질문 |
| ⌘⇧D | 이음둥둥이 보이기/숨기기 |
| ⌘⇧C | 현재 대화 링크 복사 |
| ⌥⌘O | 브라우저에서 열기 |
| ⌘R / ⌘[ / ⌘] | 새로고침 / 뒤로 / 앞으로 |
| ⌘= / ⌘- / ⌘0 | 확대 / 축소 / 실제 크기 |

## 기능
- Mac에 로그인할 때 자동 실행(기본 켜짐, macOS 13 이상) — 이때는 창 없이 이음둥둥이만 뜹니다. 메뉴 **Daum AI → 로그인 시 자동 실행**으로 끕니다
- 로그인 유지, 창 위치·크기·확대 비율 기억, 창을 닫아도 단축키로 다시 호출
- 파일 다운로드(`~/Downloads`에 저장 후 Finder에서 표시), 파일 첨부, 음성 입력
- daum.net / kakao.com 밖의 링크는 기본 브라우저로
- `daumai://ask?q=질문` URL 스킴 — Raycast·Alfred·단축어에서 호출

## 자동 업데이트
앱이 실행 후, 그리고 하루에 한 번 GitHub Releases의 최신 버전을 확인합니다. 새 버전이 있으면 알림을 띄우고, **지금 업데이트**를 누르면 DMG를 받아 SHA-256과 코드 서명을 확인한 뒤 앱을 교체하고 다시 실행합니다. 메뉴 **Daum AI → 업데이트 확인…**으로 직접 확인할 수도 있습니다. 로그: `~/Library/Logs/DaumAI-update.log`

앱이 Applications 폴더(쓰기 가능한 위치)에 있어야 자동으로 교체됩니다. Developer ID로 서명된 버전부터는 같은 Team ID로 서명된 업데이트만 설치합니다.

## 크래시 신고
앱이 예기치 않게 종료된 뒤 다시 실행하면 신고할지 묻습니다. **신고하기**를 누르면 버전·macOS·예외 종류·크래시한 스레드의 위쪽 프레임이 채워진 GitHub 이슈 페이지가 브라우저에서 열리고, 내용을 확인한 뒤 직접 제출합니다. 앱이 직접 보내는 것은 없습니다. **다시 묻지 않기**로 끌 수 있습니다.

## 서명·공증 (Developer ID)
저장소 **Settings → Secrets and variables → Actions**에 아래 값을 넣으면 다음 빌드부터 서명·공증된 DMG가 나옵니다. 없으면 ad-hoc 서명으로 빌드됩니다.

| Secret | 값 |
|---|---|
| `MACOS_CERT_P12` | "Developer ID Application" 인증서를 .p12로 내보낸 뒤 `base64 -i cert.p12 \| pbcopy` |
| `MACOS_CERT_PASSWORD` | .p12 내보낼 때 정한 암호 |
| `APPLE_ID` | 공증에 쓸 Apple ID 이메일 |
| `APPLE_APP_PASSWORD` | appleid.apple.com에서 만든 앱 암호 |
| `APPLE_TEAM_ID` | 10자리 Team ID |

## 소개 페이지 (GitHub Pages)
https://hunkim.github.io/daum-ai-mac/ — `web/` 폴더가 정적 소개 페이지입니다. `web/`이 바뀌어 main에 푸시되면 `.github/workflows/pages.yml`이 GitHub Pages로 배포합니다(빌드 없음).

## 직접 빌드
    ./build.sh            # build/Daum AI.app 생성 후 실행
    ./build.sh --install  # /Applications 에 설치
    ./build.sh --package  # build/Daum-AI.dmg 생성

Xcode Command Line Tools(`xcode-select --install`)가 필요합니다. `v*` 태그를 푸시하면 GitHub Actions가 DMG를 빌드해 Release에 올립니다.

---
Daum AI 웹 서비스를 감싸는 비공식 개인용 래퍼입니다. 서비스는 ai.daum.net에서 제공합니다.

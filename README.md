# Daum AI for Mac

[ai.daum.net](https://ai.daum.net/moai) (이음큐브)를 감싸는 가벼운 네이티브 macOS 앱입니다. Swift 파일 하나로 된 WKWebView 앱이고 외부 의존성이 없습니다.

## 설치
[Releases](https://github.com/hunkim/daum-ai-mac/releases/latest)에서 `Daum-AI.dmg`를 받아 열고, **Daum AI**를 Applications 폴더로 끌어다 놓습니다.

Apple 개발자 서명이 없는 앱이라 처음 실행할 때 경고가 뜨면 **시스템 설정 → 개인정보 보호 및 보안 → 그래도 열기**를 누르세요(한 번만).

macOS 12 이상, Apple Silicon / Intel.

## 이음둥둥이
화면 위를 떠다니는 캐릭터입니다. 마우스를 올리면 입력창이 열리고, 질문을 쓰고 ↵를 누르면 Daum AI 창에서 답이 열립니다. 끌어서 옮기고, 클릭하면 앱 창을 엽니다. ⌘⇧D로 숨기기/보이기.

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
- 로그인 유지, 창 위치·크기·확대 비율 기억, 창을 닫아도 단축키로 다시 호출
- 파일 다운로드(`~/Downloads`에 저장 후 Finder에서 표시), 파일 첨부, 음성 입력
- daum.net / kakao.com 밖의 링크는 기본 브라우저로
- `daumai://ask?q=질문` URL 스킴 — Raycast·Alfred·단축어에서 호출

## 소개 페이지 (Vercel)
`web/` 폴더가 정적 소개 페이지입니다. 저장소 루트의 `vercel.json`이 `web/`을 그대로 배포하도록 설정되어 있어, Vercel에서 이 저장소를 Import만 하면 됩니다(빌드 명령 없음).

## 직접 빌드
    ./build.sh            # build/Daum AI.app 생성 후 실행
    ./build.sh --install  # /Applications 에 설치
    ./build.sh --package  # build/Daum-AI.dmg 생성

Xcode Command Line Tools(`xcode-select --install`)가 필요합니다. `v*` 태그를 푸시하면 GitHub Actions가 DMG를 빌드해 Release에 올립니다.

---
Daum AI 웹 서비스를 감싸는 비공식 개인용 래퍼입니다. 서비스는 ai.daum.net에서 제공합니다.

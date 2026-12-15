#!/bin/bash
# 사용법: ./build.sh            → build/Daum AI.app 생성 후 실행
#         ./build.sh --install  → /Applications 에 설치 후 실행
#         ./build.sh --package  → build/Daum-AI.dmg 생성
# 환경변수(선택): VERSION, BUILD_NUMBER,
#   SIGN_IDENTITY ("Developer ID Application: ..."),
#   APPLE_ID, APPLE_APP_PASSWORD, APPLE_TEAM_ID  (공증)
set -euo pipefail
cd "$(dirname "$0")"
command -v swiftc >/dev/null || { echo "swiftc가 없습니다. 'xcode-select --install' 먼저 실행하세요."; exit 1; }

VERSION="${VERSION:-1.0.0}"
APP="build/Daum AI.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/AppIcon.iconset

echo "▸ 컴파일 (v$VERSION)"
# 유니버설(Apple Silicon + Intel), 최소 macOS 12 — -target 이 없으면 빌드한 Mac의 OS가 최소 버전이 됨
for arch in arm64 x86_64; do
  swiftc -O -target "$arch-apple-macos12.0" -o "build/DaumAI-$arch" Sources/main.swift Sources/Updater.swift Sources/CrashReporter.swift \
    -framework Cocoa -framework WebKit -framework Carbon
done
lipo -create build/DaumAI-arm64 build/DaumAI-x86_64 -output "$APP/Contents/MacOS/DaumAI"
rm -f build/DaumAI-arm64 build/DaumAI-x86_64
cp Info.plist "$APP/Contents/Info.plist"
cp web/ieum.html "$APP/Contents/Resources/ieum.html"   # 이음둥둥이 (SVG 애니메이션)
plutil -replace CFBundleShortVersionString -string "$VERSION" "$APP/Contents/Info.plist"
plutil -replace CFBundleVersion -string "${BUILD_NUMBER:-1}" "$APP/Contents/Info.plist"

echo "▸ 아이콘"
swiftc -o build/make_icon IconTool/main.swift IconTool/IeumDraw.swift -framework Cocoa
build/make_icon build/icon.png
for s in 16 32 128 256 512; do
  sips -z $s $s build/icon.png --out build/AppIcon.iconset/icon_${s}x${s}.png >/dev/null
  d=$((s*2)); sips -z $d $d build/icon.png --out build/AppIcon.iconset/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"

if [ -n "${SIGN_IDENTITY:-}" ]; then
  echo "▸ 서명 (Developer ID)"
  codesign --force --options runtime --timestamp --entitlements entitlements.plist --sign "$SIGN_IDENTITY" "$APP"
else
  echo "▸ 서명 (ad-hoc)"
  codesign --force --deep --sign - "$APP"
fi
codesign --verify --deep --strict "$APP"

if [ "${1:-}" = "--package" ]; then
  echo "▸ DMG"
  mkdir -p build/dmg && cp -R "$APP" build/dmg/ && ln -s /Applications build/dmg/Applications
  hdiutil create -volname "Daum AI $VERSION" -srcfolder build/dmg -ov -format UDZO "build/Daum-AI.dmg" >/dev/null
  rm -rf build/dmg
  if [ -n "${SIGN_IDENTITY:-}" ]; then
    codesign --force --timestamp --sign "$SIGN_IDENTITY" build/Daum-AI.dmg
  fi
  if [ -n "${SIGN_IDENTITY:-}" ] && [ -n "${APPLE_ID:-}" ] && [ -n "${APPLE_APP_PASSWORD:-}" ] && [ -n "${APPLE_TEAM_ID:-}" ]; then
    echo "▸ 공증 (notarytool)"
    xcrun notarytool submit build/Daum-AI.dmg --apple-id "$APPLE_ID" --password "$APPLE_APP_PASSWORD" \
      --team-id "$APPLE_TEAM_ID" --wait
    xcrun stapler staple build/Daum-AI.dmg
  fi
  echo "✓ build/Daum-AI.dmg 생성 완료"
elif [ "${1:-}" = "--install" ]; then
  rm -rf "/Applications/Daum AI.app"
  cp -R "$APP" /Applications/
  open "/Applications/Daum AI.app"
  echo "✓ /Applications/Daum AI.app 설치 완료"
else
  open "$APP"
  echo "✓ $APP 생성 완료"
fi

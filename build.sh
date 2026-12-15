#!/bin/bash
# 사용법: ./build.sh            → build/Daum AI.app 생성 후 실행
#         ./build.sh --install  → /Applications 에 설치 후 실행
set -euo pipefail
cd "$(dirname "$0")"
command -v swiftc >/dev/null || { echo "swiftc가 없습니다. 'xcode-select --install' 먼저 실행하세요."; exit 1; }

APP="build/Daum AI.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/AppIcon.iconset

echo "▸ 컴파일"
swiftc -O -o "$APP/Contents/MacOS/DaumAI" Sources/main.swift -framework Cocoa -framework WebKit -framework Carbon
cp Info.plist "$APP/Contents/Info.plist"

echo "▸ 아이콘"
swiftc -o build/make_icon Sources/make_icon.swift -framework Cocoa
build/make_icon build/icon.png
for s in 16 32 128 256 512; do
  sips -z $s $s build/icon.png --out build/AppIcon.iconset/icon_${s}x${s}.png >/dev/null
  d=$((s*2)); sips -z $d $d build/icon.png --out build/AppIcon.iconset/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"

echo "▸ 서명(ad-hoc)"
codesign --force --deep --sign - "$APP"

echo "▸ 배포용 dmg"
mkdir -p build/dmg && cp -R "$APP" build/dmg/ && ln -s /Applications build/dmg/Applications
hdiutil create -volname "Daum AI" -srcfolder build/dmg -ov -format UDZO "build/Daum-AI.dmg" >/dev/null
rm -rf build/dmg

if [ "${1:-}" = "--package" ]; then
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

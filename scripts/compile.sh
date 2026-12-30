#!/bin/sh
# 서명 없이 기기용과 시뮬레이터용을 함께 컴파일한다. 잘못과 경고만 보인다. 둘 다 "끝: 0" 이어야 한다
cd "$(dirname "$0")/.." || exit 1
PATH="$HOME/.local/bin:/opt/homebrew/bin:$PATH"
xcodegen generate -q || exit 1
mkdir -p build
one() {
  xcodebuild -project CloudMapVP.xcodeproj -scheme CloudMapVP -destination "$2" -derivedDataPath "build/$1" CODE_SIGNING_ALLOWED=NO ARCHS=arm64 build > "build/$1.log" 2>&1
  echo "$1 끝: $?"
  grep -E "(error|warning):" "build/$1.log" | grep -v appintentsmetadataprocessor | sort -u | head -40
}
one dev "generic/platform=visionOS" & one sim "generic/platform=visionOS Simulator" &
wait

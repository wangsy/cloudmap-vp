#!/bin/sh
# 시뮬레이터 cloudcraft-vp 에서 시험을 돌린다. 앱이 실제로 읽은 자료와 자세, 이름표의 셈을 본다
cd "$(dirname "$0")/.." || exit 1
PATH="$HOME/.local/bin:$PATH"
xcodegen generate -q || exit 1
mkdir -p build
xcodebuild -project CloudMapVP.xcodeproj -scheme CloudMapVP -destination "platform=visionOS Simulator,name=cloudcraft-vp" -derivedDataPath build/test CODE_SIGNING_ALLOWED=NO ARCHS=arm64 test > build/test.log 2>&1
r=$?
grep -E "error:|✘|Test run with|TEST (SUCCEEDED|FAILED)" build/test.log | sort -u | head -30
exit $r

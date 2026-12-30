#!/bin/sh
# 시뮬레이터에서 앱을 한 번 켜고 대본대로 하며 그림을 찍는다.  sh scripts/shots.sh "wait:3;shot:infra;lens:cost;wait:1;shot:cost"
# 그림은 build/shots/ 에 남는다. 이름이 cloudcraft-vp 인 시뮬레이터에서만 한다
cd "$(dirname "$0")/.." || exit 1
APP=build/sim/Build/Products/Debug-xrsimulator/CloudMapVP.app
U=$(xcrun simctl list devices available | grep -E "^ *cloudcraft-vp \(" | grep -oE '[0-9A-F]{8}-[0-9A-F-]{27}' | head -1)
[ -n "$U" ] || { echo "시뮬레이터 cloudcraft-vp 가 없다" >&2; exit 1; }
xcrun simctl bootstatus "$U" -b >/dev/null
B=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Info.plist")
mkdir -p build/shots
xcrun simctl install "$U" "$APP" || exit 1
xcrun simctl launch --console-pty --terminate-running-process "$U" "$B" -do "$1;end" 2>&1 | while IFS= read -r l; do
  case "$l" in
    "대본 shot:"*) n=${l#대본 shot:}; n=${n%% |*}; xcrun simctl io "$U" screenshot "build/shots/$n.png" >/dev/null 2>&1; echo "$l" ;;
    "대본 end"*) [ -n "$KEEP" ] || xcrun simctl terminate "$U" "$B"; break ;;
    "대본"*) echo "$l" ;;
    *rror*|*atal*) echo "$l" ;;
  esac
done

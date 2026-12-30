#!/bin/sh
# Vision Pro 에 깐다.
#   sh scripts/device.sh            서명해서 만들고, 깔고, 켠다
#   sh scripts/device.sh build      서명해서 만들기만 한다. 이 Mac 에 로그인한 세션에서 돌린다(ssh 로는 서명 열쇠를 열지 못한다)
#   sh scripts/device.sh install    만들어 둔 것을 깐다
#   sh scripts/device.sh wait [분]  헤드셋이 닿을 때까지 기다렸다가 깐다
#   sh scripts/device.sh open       켠다
# 기기는 짝지어 둔 진짜 Vision Pro 를 스스로 찾는다. 둘 이상이면 CLOUDMAP_DEVICE=<UDID> 로 정한다.
cd "$(dirname "$0")/.." || exit 1
PATH="$HOME/.local/bin:/opt/homebrew/bin:$PATH"
APP=build/device/Build/Products/Release-xros/CloudMapVP.app

# "UDID 상태" 한 줄. 상태가 unavailable 이면 자고 있거나 다른 망에 있다
device() {
  t=$(mktemp) && xcrun devicectl list devices --json-output "$t" --quiet >/dev/null 2>&1
  /usr/bin/jq -r --arg want "${CLOUDMAP_DEVICE:-}" '[.result.devices[] | select(.hardwareProperties.deviceType == "realityDevice" and .hardwareProperties.reality == "physical") | select($want == "" or .hardwareProperties.udid == $want)] | sort_by(.connectionProperties.tunnelState == "unavailable") | .[0] // empty | "\(.hardwareProperties.udid) \(.connectionProperties.tunnelState)"' "$t"
  rm -f "$t"
}
build() {
  xcodegen generate -q || exit 1
  xcodebuild -project CloudMapVP.xcodeproj -scheme CloudMapVP -configuration Release -destination "generic/platform=visionOS" -derivedDataPath build/device -allowProvisioningUpdates build -quiet || exit 1
  codesign --verify --deep --strict "$APP" && echo "서명해서 만들었다: $APP"
}
ready() {
  set -- $(device)
  [ -n "$1" ] || { echo "짝지은 Vision Pro 가 없다. 헤드셋의 설정 > 일반 > 원격 기기에서 이 Mac 과 짝짓는다" >&2; return 2; }
  [ "$2" != unavailable ] || { echo "Vision Pro 가 닿지 않는다. 쓰고 잠금을 푼 뒤 이 Mac 과 같은 Wi-Fi 에 있는지 본다" >&2; return 1; }
  UDID=$1
}
install() {
  [ -d "$APP" ] || { echo "먼저 만든다: sh scripts/device.sh build" >&2; exit 1; }
  ready || return 1
  xcrun devicectl device install app --device "$UDID" "$APP" --quiet && echo "깔았다"
}
open() {
  ready || return 1
  xcrun devicectl device process launch --device "$UDID" --terminate-existing "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Info.plist")" --quiet && echo "켰다"
}
case "${1:-all}" in
  all) build && install && open ;;
  build) build ;;
  install) install ;;
  open) open ;;
  wait)
    [ -d "$APP" ] || { echo "먼저 만든다: sh scripts/device.sh build" >&2; exit 1; }
    # 기다리는 동안 Mac 이 잠들지 않게 한다. 기다리기가 끝나면 함께 끝난다
    caffeinate -i -w $$ &
    end=$(($(date +%s) + ${2:-60} * 60)) was=
    while said=$(install 2>&1); [ $? -ne 0 ]; do
      # 까닭이 바뀔 때만 적는다
      [ "$said" = "$was" ] || echo "$(date '+%m.%d %H:%M:%S') $said"
      was=$said
      [ "$(date +%s)" -lt "$end" ] || { echo "기다렸지만 깔지 못했다. 마지막 까닭: $said" >&2; exit 1; }
      sleep 15
    done
    echo "$(date '+%m.%d %H:%M:%S') $said" ;;
  *) sed -n 2,8p "$0"; exit 1 ;;
esac

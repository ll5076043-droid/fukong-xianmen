#!/bin/bash
# 任务5-5：模拟器冒烟测试（API 24 与 API 34/35）。
# 构建机缺 emulator / 系统镜像 / KVM 时：打印 NOT_RUN 原因并以退出码2 结束（如实「未运行」）。
# 用法：tools/smoke_emulator.sh [apk路径]   （默认取 output/ 下最新 APK）
set -u
cd "$(dirname "$0")/.."
SDK="${ANDROID_HOME:-$HOME/android-sdk}"
EMU="$SDK/emulator/emulator"
ADB="$SDK/platform-tools/adb"
SDKM="$SDK/cmdline-tools/latest/bin/sdkmanager"
AVDM="$SDK/cmdline-tools/latest/bin/avdmanager"
APK="${1:-$(ls -t output/fukong-xianmen-v*.apk 2>/dev/null | head -1)}"

[ -n "$APK" ] && [ -f "$APK" ] || { echo "NOT_RUN: APK missing (run ./build.sh first)"; exit 2; }
[ -x "$EMU" ] || { echo "NOT_RUN: emulator binary missing ($EMU) —— 本机构建环境未安装 emulator"; exit 2; }
[ -e /dev/kvm ] || { echo "NOT_RUN: /dev/kvm missing"; exit 2; }

# 目标镜像（API24 + API34；35 不可用时回退34）
IMGS=("system-images;android-24;default;x86_64" "system-images;android-34;google_apis;x86_64")
AVDS=("smoke_api24" "smoke_api34")

# 缺镜像则安装（需要网络；磁盘不足会失败——同样如实 NOT_RUN）
for img in "${IMGS[@]}"; do
  if [ ! -d "$SDK/$img" ]; then
    echo "installing $img ..."
    yes | "$SDKM" --sdk_root="$SDK" "$img" >/dev/null 2>&1 || { echo "NOT_RUN: cannot install $img (network/disk)"; exit 2; }
  fi
done

FAIL=0
for i in 0 1; do
  avd="${AVDS[$i]}"; img="${IMGS[$i]}"; tag="${avd#smoke_}"
  echo "== smoke $avd =="
  echo no | "$AVDM" create avd -n "$avd" -k "$img" --force >/dev/null 2>&1
  "$EMU" -avd "$avd" -no-window -no-audio -no-boot-anim -gpu swiftshader_indirect >/dev/null 2>&1 &
  EPID=$!
  "$ADB" wait-for-device
  boot=""; for n in $(seq 1 120); do
    boot=$("$ADB" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')
    [ "$boot" = "1" ] && break; sleep 2
  done
  if [ "$boot" != "1" ]; then echo "SMOKE_${tag}_FAIL boot timeout"; "$ADB" emu kill >/dev/null 2>&1; kill $EPID >/dev/null 2>&1; FAIL=1; continue; fi
  "$ADB" install -r "$APK" >/dev/null 2>&1 || { echo "SMOKE_${tag}_FAIL install"; "$ADB" emu kill >/dev/null 2>&1; FAIL=1; continue; }
  "$ADB" shell am start -n com.fukong.xianmen/com.godot.game.GodotApp >/dev/null 2>&1 \
    || "$ADB" shell monkey -p com.fukong.xianmen -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
  sleep 12
  CRASH=$("$ADB" logcat -d -t 400 2>/dev/null | grep -cE "FATAL EXCEPTION|AndroidRuntime.*Process: com.fukong.xianmen|ANR in com.fukong.xianmen")
  ALIVE=$("$ADB" shell pidof com.fukong.xianmen 2>/dev/null | tr -d '\r')
  if [ "$CRASH" = "0" ] && [ -n "$ALIVE" ]; then echo "SMOKE_${tag}_OK pid=$ALIVE"; else echo "SMOKE_${tag}_FAIL crash=$CRASH alive=${ALIVE:-none}"; FAIL=1; fi
  "$ADB" emu kill >/dev/null 2>&1; wait $EPID 2>/dev/null
done

if [ $FAIL -eq 0 ]; then echo "SMOKE_ALL_PASS"; exit 0; else echo "SMOKE_FAIL"; exit 1; fi

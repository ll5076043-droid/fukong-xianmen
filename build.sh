#!/bin/bash
# 任务5-1：Gradle/AGP 构建入口（保留 build.sh）。
# 内部走 tools/export.sh：Godot 导出 → Gradle 打包 → zipalign → 签名 → 全部 APK 断言
# （包名 / versionCode≥21 / targetSdk35 / 仅 INTERNET+VIBRATE / 证书 SHA-256 / ≤640MB，v98 起放宽）。
# 产物：output/fukong-xianmen-v<versionCode>.apk
set -e
cd "$(dirname "$0")"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/android-sdk}"
export PATH="$ANDROID_HOME/build-tools/35.0.0:$ANDROID_HOME/platform-tools:$PATH"
bash tools/export.sh
SRC=build/fukong-godot-proto-signed.apk
[ -f "$SRC" ] || { echo "BUILD_SH_FAIL: signed apk missing"; exit 1; }
AAPT="$HOME/android-sdk/build-tools/35.0.0/aapt2"
CODE=$("$AAPT" dump badging "$SRC" | sed -n "s/.*versionCode='\([0-9]*\)'.*/\1/p" | head -1)
[ -n "$CODE" ] || { echo "BUILD_SH_FAIL: cannot read versionCode"; exit 1; }
mkdir -p output
OUT="output/fukong-xianmen-v${CODE}.apk"
cp -f "$SRC" "$OUT"
echo "BUILD_SH_OK $OUT $(stat -c %s "$OUT") bytes"

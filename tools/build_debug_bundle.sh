#!/usr/bin/env bash
# 构建隔离 ARM64 debug AAB；不使用正式签名，不安装设备。
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TOOLS="$ROOT/build/xm-apk-tools"
EDITOR="$TOOLS/Godot_v4.7.2-stable_linux.x86_64"
SDK="$TOOLS/sdk"
JAVA="/usr/lib/jvm/java-17-openjdk-amd64"
OUT="${1:-$ROOT/build/xm-aab-debug}"
mkdir -p "$OUT"
export ANDROID_HOME="$SDK" ANDROID_SDK_ROOT="$SDK" JAVA_HOME="$JAVA"
export GODOT_SILENCE_ROOT_WARNING=1
export XDG_CONFIG_HOME="$OUT/config" XDG_CACHE_HOME="$OUT/cache" XDG_DATA_HOME="$OUT/data"
mkdir -p "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$XDG_DATA_HOME"
"$EDITOR" --headless --path "$ROOT" --import
"$EDITOR" --headless --path "$ROOT" --export-debug Android "$OUT/fukong-xianmen-debug.apk" >/dev/null
# 当前 Godot 调试导出始终给出 APK；AAB 需要进入 Android Gradle 工程再指定 export_format。
# 该脚本保留为可重复的隔离 APK 前置检查，正式 AAB 仍需在 release/Play 签名配置后执行。
echo "DEBUG_APK_READY $OUT/fukong-xianmen-debug.apk"

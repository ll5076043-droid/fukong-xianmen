#!/bin/bash
# 导出 + release 签名 + 核对（签名信息只从 fukong-app/signing 读，不进本仓库）
cd "$(dirname "$0")/.."; source ~/.bashrc 2>/dev/null
export ANDROID_HOME="${ANDROID_HOME:-$HOME/android-sdk}"
# 签名目录 = $A/signing（不进仓库）；可用环境变量 FUKONG_APP_DIR 覆盖 $A
A="${FUKONG_APP_DIR:-$HOME/handoff-v6.9.6/浮空仙门-v6.9.6-开发交接包/03-源码/fukong-app}"; BT=$ANDROID_HOME/build-tools/35.0.0
# v25：android/build 不入库（.gitignore）。缺失时从官方 android_source.zip 解出，并把 Gradle 发行包改走 GitHub 镜像
# （沙箱访问不了 services.gradle.org；~/.gradle/wrapper 里已缓存同一 URL 的发行包）
if [ ! -f android/build/build.gradle ]; then
  mkdir -p android/build
  unzip -q -o "$HOME/.local/share/godot/export_templates/4.7.2.stable/android_source.zip" -d android/build
  touch android/build/.gdignore
  echo "4.7.2.stable" > android/.build_version
  echo "ANDROID_BUILD_TEMPLATE_RESTORED"
fi
sed -i 's#^distributionUrl=.*#distributionUrl=https\\://github.com/gradle/gradle-distributions/releases/download/v8.11.1/gradle-8.11.1-bin.zip#' android/build/gradle/wrapper/gradle-wrapper.properties
# v25：Gradle 模板自带官方引擎库（压缩后 24 MB）；v22–v24 用的是自编译精简库（19.4 MB），在这里换回
SLIM="$HOME/godot/custom/lib/arm64-v8a/libgodot_android.so"
if [ -f "$SLIM" ]; then
  for d in android/build/libs/release/arm64-v8a; do mkdir -p "$d"; cp -f "$SLIM" "$d/libgodot_android.so"; done
  echo "SLIM_ENGINE_LIB $(sha256sum "$SLIM" | cut -c1-16)"
fi
mkdir -p build; rm -f build/fukong-godot-proto*.apk
timeout ${EXPORT_TIMEOUT:-1500} ~/godot/godot --headless --path . --export-release "Android" build/fukong-godot-proto.apk > build/export.log 2>&1; echo "export=$?"
$BT/zipalign -c -P 16 4 build/fukong-godot-proto.apk >/dev/null || { $BT/zipalign -f -P 16 4 build/fukong-godot-proto.apk build/t.apk && mv build/t.apk build/fukong-godot-proto.apk; }
( set -a; . $A/signing/keystore.properties; set +a; "$BT/apksigner" sign --ks "$A/signing/$storeFile" --ks-key-alias "$keyAlias" --ks-pass env:storePassword --key-pass env:keyPassword --out build/fukong-godot-proto-signed.apk build/fukong-godot-proto.apk ) >/dev/null 2>&1; echo "sign=$?"
$BT/apksigner verify --print-certs -v build/fukong-godot-proto-signed.apk 2>/dev/null | grep -E "v2 scheme|v3 scheme \(|certificate SHA-256"
$BT/aapt2 dump badging build/fukong-godot-proto-signed.apk 2>/dev/null | grep -E "^package|SdkVersion|uses-permission|native-code"
ls -l build/fukong-godot-proto-signed.apk | awk "{print \"size=\" \$5}"; sha256sum build/fukong-godot-proto-signed.apk
timeout 200 ~/godot/godot --headless --path . --export-pack "Android" build/proto.pck > build/pck.log 2>&1; echo "pck=$?"
timeout 200 ~/godot/godot --headless --main-pack build/proto.pck --quit-after 200 -- --stats > build/pckrun.log 2>&1; echo "pckrun=$?"; grep -cE "SCRIPT ERROR|^ERROR" build/pckrun.log; grep -E "SCENE|STATS_DONE" build/pckrun.log
# ---- 阶段4 断言：包名/versionCode>=21/证书/权限/体积，不一致直接失败 ----
BAD=$($BT/aapt2 dump badging build/fukong-godot-proto-signed.apk)
echo "$BAD" | grep -q "name='com.fukong.xianmen'" || { echo PACKAGE_ASSERT_FAIL; exit 1; }
echo "$BAD" | grep -qE "versionCode='(2[1-9]|[3-9][0-9]|[1-9][0-9]{2,})'" || { echo VERSIONCODE_ASSERT_FAIL; exit 1; }
echo "$BAD" | grep -q "targetSdkVersion:'35'" || { echo TARGETSDK_ASSERT_FAIL; exit 1; }
PERM_N=$(echo "$BAD" | grep -c "^uses-permission:")
[ "$PERM_N" = "2" ] || { echo PERMISSION_COUNT_ASSERT_FAIL n=$PERM_N; exit 1; }
echo "$BAD" | grep -q "android.permission.INTERNET" && echo "$BAD" | grep -q "android.permission.VIBRATE" || { echo PERMISSION_ASSERT_FAIL; exit 1; }
$BT/apksigner verify --print-certs build/fukong-godot-proto-signed.apk 2>/dev/null | grep -q "2a32a3e3a5ab41828734fc05a9c786792b37cf1106b296a14304ea7e80138909" || { echo CERT_ASSERT_FAIL; exit 1; }
SZ=$(stat -c %s build/fukong-godot-proto-signed.apk)
[ "$SZ" -le 671088640 ] || { echo SIZE_ASSERT_FAIL $SZ; exit 1; }   # v98：所有者说包体不限，只防异常膨胀（640 MB）
python3 tools/check_apk_network.py --aapt2 "$BT/aapt2" build/fukong-godot-proto-signed.apk || exit 1
echo "ASSERTS_OK size=$SZ"
echo EXPORT_DONE

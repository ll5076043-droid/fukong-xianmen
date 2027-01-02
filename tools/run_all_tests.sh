#!/bin/bash
# 任务5 收口：tools/run_all_tests.sh —— 全量测试，任何一步失败立即计败并以非零退出。
# ai_live_test.gd 按所有者决定不跑（live 测试已取消）。
# 覆盖：编辑导入、3a/2e 门禁、任务4 五测、ai_controller、9 个 world 校验、渲染测量（xvfb）。
cd "$(dirname "$0")/.."
G="${GODOT_EXE:-$HOME/godot/godot}"
if [ ! -x "$G" ]; then
  G=$(command -v godot || true)
fi
FAIL=0
NOTRUN=0
mkdir -p build "$HOME/mcp_out"
# v23：three.js v6.9.6 对照源码（JS oracle）在包外；缺失时这些对照步骤记 STEP_NOT_RUN（不算通过），
# 原生侧由 tools/regression_native.py 照常覆盖。
JS_SRC=$(ls -d "$HOME"/handoff-v6.9.6/*/03-源码/fukong-app/web/js 2>/dev/null | head -1)
notrun() { echo "STEP_NOT_RUN $1 (缺少 three.js v6.9.6 对照源码 ~/handoff-v6.9.6/*/03-源码/fukong-app/web/js)"; NOTRUN=$((NOTRUN+1)); }
ok()   { echo "STEP_OK $1"; }
bad()  { echo "STEP_FAIL $1"; FAIL=1; }

# godot 脚本测试：exit=0 且日志含 marker 才算过
gtest() {
  local name="$1" script="$2" marker="$3" log="build/rat_$1.log"
  echo "== $name =="
  timeout 300 "$G" --headless --path . --script "$script" > "$log" 2>&1
  local ec=$?
  if [ $ec -eq 0 ] && grep -q "$marker" "$log"; then ok "$name"; else bad "$name (ec=$ec)"; tail -6 "$log"; fi
}

# python 检查器：exit=0 且 marker
pcheck() {
  local name="$1" script="$2" marker="$3" log="build/rat_$1.log"
  echo "== $name =="
  timeout 1150 python3 "$script" > "$log" 2>&1
  local ec=$?
  if [ $ec -eq 0 ] && grep -q "$marker" "$log"; then ok "$name"; else bad "$name (ec=$ec)"; tail -6 "$log"; fi
}

echo "== import (no script errors) =="
timeout 180 "$G" --headless --path . --import > build/rat_import.log 2>&1
if [ $? -eq 0 ] && ! grep -q "SCRIPT ERROR" build/rat_import.log; then ok import; else bad import; grep "SCRIPT ERROR" build/rat_import.log | head -5; fi

pcheck regression_native tools/regression_native.py REGRESSION_NATIVE_ALL_PASS
if [ -n "$JS_SRC" ]; then
  pcheck regression_3a tools/regression_3a.py REGRESSION_3A_ALL_PASS
  pcheck regression_2e tools/regression_2e.py REGRESSION_2E_ALL_PASS
else
  notrun regression_3a; notrun regression_2e
fi

gtest offline_settle tests/offline_settle_test.gd OFFLINE_SETTLE_ALL_PASS
gtest codex          tests/codex_test.gd          CODEX_TEST_ALL_PASS
gtest slot           tests/slot_test.gd           SLOT_TEST_ALL_PASS
gtest settings       tests/settings_test.gd       SETTINGS_TEST_ALL_PASS
gtest audio          tests/audio_test.gd          AUDIO_TEST_ALL_PASS
gtest ai_controller  tests/ai_controller_test.gd  AI_CONTROLLER_ALL_PASS
gtest ai_network_policy tests/ai_network_policy_test.gd AI_NETWORK_POLICY_ALL_PASS
gtest r1_interact    tests/r1_interact_test.gd    R1_INTERACT_ALL_PASS
gtest r2_terrain     tests/r2_terrain_test.gd     R2_TERRAIN_ALL_PASS
gtest r2_arch        tests/r2_arch_test.gd        R2_ARCH_ALL_PASS
gtest r2_glb         tests/r2_glb_test.gd         R2_GLB_ALL_PASS
gtest r3_chars       tests/r3_chars_test.gd       R3_CHARS_ALL_PASS
gtest mobile_lod     tests/mobile_lod_test.gd     MOBILE_LOD_ALL_PASS
gtest r4_defense     tests/r4_defense_test.gd     R4_DEFENSE_ALL_PASS
gtest r47_diag       tests/r47_diag_test.gd       R47_DIAG_ALL_PASS
gtest r6_ui          tests/r6_ui_test.gd          R6_UI_ALL_PASS
gtest r5_play        tests/r5_play_test.gd        R5_PLAY_ALL_PASS
gtest r5_life        tests/r5_life_test.gd        R5_LIFE_ALL_PASS
gtest r8_landing     tests/r8_landing_test.gd     R8_LANDING_ALL_PASS
gtest r9_idle        tests/r9_idle_test.gd        R9_IDLE_ALL_PASS
gtest r10_gait        tests/r10_gait_test.gd        R10_GAIT_ALL_PASS
gtest r11_sit         tests/r11_sit_test.gd         R11_SIT_ALL_PASS
gtest r12_social      tests/r12_social_test.gd      R12_SOCIAL_ALL_PASS
gtest r13_alchemy     tests/r13_alchemy_test.gd     R13_ALCHEMY_ALL_PASS
gtest r14_cloth       tests/r14_cloth_test.gd       R14_CLOTH_ALL_PASS
gtest r15_crowd       tests/r15_crowd_test.gd       R15_CROWD_ALL_PASS
gtest r16_sky_ui      tests/r16_sky_ui_test.gd      R16_SKY_UI_ALL_PASS
gtest r18_day         tests/r18_day_test.gd         R18_DAY_ALL_PASS
gtest r19_world       tests/r19_world_test.gd       R19_WORLD_ALL_PASS
gtest r20_land        tests/r20_land_test.gd        R20_LAND_ALL_PASS
gtest r21_props       tests/r21_props_test.gd       R21_PROPS_ALL_PASS
gtest r22_dress       tests/r22_dress_test.gd       R22_DRESS_ALL_PASS
gtest r23_peaks       tests/r23_peaks_test.gd       R23_PEAKS_ALL_PASS
gtest r24_branch      tests/r24_branch_test.gd      R24_BRANCH_ALL_PASS
gtest r33_life        tests/r33_life_test.gd        R33_LIFE_ALL_PASS
gtest r34_realms      tests/r34_realms_test.gd      R34_REALMS_ALL_PASS
gtest r37_late        tests/r37_late_test.gd        R37_LATE_ALL_PASS
gtest r38_npc_follow  tests/r38_npc_follow_test.gd  R38_NPC_ALL_PASS
gtest r39_light  tests/r39_light_test.gd  R39_LIGHT_ALL_PASS
gtest r40_ui_fix  tests/r40_ui_fix_test.gd  R40_UI_FIX_ALL_PASS
gtest r42_art     tests/r42_art_test.gd     R42_ART_ALL_PASS
gtest r43_save    tests/r43_save_test.gd    R43_SAVE_ALL_PASS
gtest r44_touch   tests/r44_touch_settings_test.gd   R44_TOUCH_SETTINGS_ALL_PASS
gtest r45_steward tests/r45_steward_test.gd R45_STEWARD_ALL_PASS
gtest r46_save_note tests/r46_save_note_test.gd R46_SAVE_NOTE_ALL_PASS
gtest r48_island_geo tests/r48_island_geo_test.gd R48_ISLAND_GEO_ALL_PASS
gtest r49_remaster tests/r49_remaster_test.gd R49_REMASTER_ALL_PASS
gtest r50_fauna   tests/r50_fauna_test.gd   R50_FAUNA_ALL_PASS
gtest r51_perf_lod tests/r51_perf_lod_test.gd R51_PERF_LOD_ALL_PASS
gtest r32_isles       tests/r32_isles_test.gd       R32_ISLES_ALL_PASS
gtest r25_mount       tests/r25_mount_test.gd       R25_MOUNT_ALL_PASS
gtest r27_hd          tests/r27_hd_test.gd          R27_HD_ALL_PASS
gtest r17_scene       tests/r17_scene_test.gd       R17_SCENE_ALL_PASS
gtest r5b_fx         tests/r5b_fx_test.gd         R5B_FX_ALL_PASS
gtest v56_perf       tests/v56_perf_test.gd       V56_PERF_ALL_PASS
gtest r6c_ui         tests/r6c_ui_test.gd         R6C_UI_ALL_PASS
gtest v59_pray       tests/v59_pray_test.gd       V59_PRAY_ALL_PASS
gtest v60_beast      tests/v60_beast_test.gd      V60_BEAST_ALL_PASS
gtest v61_elders     tests/v61_elders_test.gd     V61_ELDERS_ALL_PASS
gtest v62_leaders    tests/v62_leaders_test.gd    V62_LEADERS_ALL_PASS
gtest v63_card       tests/v63_card_test.gd       V63_CARD_ALL_PASS
gtest v64_unify      tests/v64_unify_test.gd      V64_UNIFY_ALL_PASS
# R6：真引擎编译检查全部 .gd（EL4CTEO/godot-skills 的 gd_check，MIT）（弃用接口另由 r47_diag 检查）
echo "== gd_check =="
# 检查器脚本放在项目里跑会卡住（runner 被当成项目脚本），先拷到 /tmp 再对本项目检查
rm -rf /tmp/fk_gdc && cp -r tools/gd_check /tmp/fk_gdc
if GODOT_EXE="$G" timeout 600 python3 /tmp/fk_gdc/gd_check.py --project . core scenes main.gd tests tools --no-import > build/rat_gd_check.log 2>&1 && grep -q '"error_count": *0' build/rat_gd_check.log; then ok gd_check; else bad gd_check; tail -8 build/rat_gd_check.log; fi
# v23 新增测试（任务9/8）
for t in tests/v23_*_test.gd tests/v25_*_test.gd tests/v26_*_test.gd tests/v27_*_test.gd tests/v29_*_test.gd tests/v30_*_test.gd tests/v31_*_test.gd tests/v32_*_test.gd tests/v33_*_test.gd tests/v34_*_test.gd tests/v35_*_test.gd tests/v36_*_test.gd tests/v37_*_test.gd tests/v38_*_test.gd tests/v39_*_test.gd tests/v40_*_test.gd; do
  [ -f "$t" ] || continue
  n=$(basename "$t" .gd); m=$(echo "$n" | tr a-z A-Z | sed 's/_TEST$//')_ALL_PASS
  gtest "$n" "$t" "$m"
done

if [ -n "$JS_SRC" ]; then
  pcheck world_daily     tools/world_daily_check.py     WORLD_DAILY_ALL_PASS
  pcheck world_core      tools/world_core_check.py      WORLD_CORE_ALL_PASS
  pcheck world_events    tools/world_events_check.py    WORLD_EVENTS_ALL_PASS
  pcheck world_expedition tools/world_expedition_check.py WORLD_EXPEDITION_ALL_PASS
  pcheck world_extended  tools/world_extended_check.py  WORLD_EXTENDED_ALL_PASS
  pcheck world_missions  tools/world_missions_check.py  WORLD_MISSIONS_ALL_PASS
  pcheck world_runtime   tools/world_runtime_check.py   WORLD_RUNTIME_ALL_PASS
  pcheck world_scripts   tools/world_scripts_check.py   WORLD_SCRIPTS_ALL_PASS
  pcheck world_state     tools/world_state_check.py     WORLD_STATE_ALL_PASS
  pcheck world_system    tools/world_system_check.py    WORLD_SYSTEM_ALL_PASS
  pcheck world_tourney   tools/world_tourney_check.py   WORLD_TOURNEY_ALL_PASS
  pcheck world_visits    tools/world_visits_check.py    WORLD_VISITS_ALL_PASS
else
  for w in daily core events expedition extended missions runtime scripts state system tourney visits; do notrun world_$w; done
fi

# 渲染测量+截图（需要 xvfb + lavapipe；无头下 frame_post_draw 永不触发）
echo "== ui_render (xvfb) =="
if command -v xvfb-run >/dev/null 2>&1; then
  VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json timeout 300 \
    xvfb-run -a -s "-screen 0 1280x1280x24" \
    "$G" --path . --rendering-driver vulkan --rendering-method mobile \
    --script tests/ui_render_test.gd > build/rat_ui_render.log 2>&1
  UR=$?
  # v31：沙箱里的 lavapipe（Vulkan 软渲染）在 aarch64 上会 SIGILL（环境问题，退出码 132）；此时改用 OpenGL 兼容渲染做同一测量，并在日志里注明
  # v46：lavapipe 有时不崩而是卡死到超时（退出码 124，退回 Q 版角色也一样卡，属环境问题），同样改用 OpenGL 兼容渲染
  if [ $UR -eq 132 ] || [ $UR -eq 124 ]; then
    echo "UI_RENDER_VULKAN_SIGILL_OR_HANG_FALLBACK_GL (ec=$UR)" >> build/rat_ui_render.log
    timeout 300 xvfb-run -a -s "-screen 0 1280x1280x24" "$G" --path . --rendering-driver opengl3 --rendering-method gl_compatibility \
      --script tests/ui_render_test.gd >> build/rat_ui_render.log 2>&1
    UR=$?
  fi
  if [ $UR -eq 0 ] && grep -q "UI_RENDER_ALL_PASS" build/rat_ui_render.log; then ok ui_render; else bad ui_render; tail -6 build/rat_ui_render.log; fi
else
  # 沙盒常见只有 Xvnc 没有 xvfb-run；用固定空闲显示号跑同一套 OpenGL 兼容测量。
  XVNC=""
  for d in 99 100 101 102; do
    if [ ! -S "/tmp/.X11-unix/X$d" ]; then XVNC=":$d"; break; fi
  done
  if [ -n "$XVNC" ] && command -v Xvnc >/dev/null 2>&1; then
    Xvnc "$XVNC" -geometry 1280x1280 -depth 24 -localhost -rfbport -1 -nolisten tcp -noreset > build/rat_xvnc.log 2>&1 &
    XPID=$!
    trap 'kill "$XPID" 2>/dev/null || true' EXIT
    sleep 1
    DISPLAY="$XVNC" timeout 300 "$G" --path . --rendering-driver opengl3 --rendering-method gl_compatibility \
      --script tests/ui_render_test.gd > build/rat_ui_render.log 2>&1
    UR=$?
    if [ $UR -eq 0 ] && grep -q "UI_RENDER_ALL_PASS" build/rat_ui_render.log; then ok ui_render; else bad ui_render; tail -6 build/rat_ui_render.log; fi
  else
    notrun ui_render "xvfb-run/Xvnc unavailable"
  fi
fi

echo "=================================="
if [ $FAIL -eq 0 ] && [ $NOTRUN -gt 0 ]; then
  echo "RUN_ALL_TESTS_PASS_EXCEPT_NOT_RUN $NOTRUN"
  exit 3
elif [ $FAIL -eq 0 ]; then
  echo "RUN_ALL_TESTS_PASS"
  exit 0
else
  echo "RUN_ALL_TESTS_FAIL"
  exit 1
fi

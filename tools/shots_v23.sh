#!/bin/bash
# v23 截图：竖屏 720x1280 + 横屏 1280x720（xvfb + lavapipe）。用法：tools/shots_v23.sh [场景列表] [输出目录]
cd "$(dirname "$0")/.."
export SHOT_DIR="${2:-$HOME/mcp_out/v23}"; mkdir -p "$SHOT_DIR"
for res in 720x1280 1280x720; do
  VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json timeout 300 xvfb-run -a -s "-screen 0 1280x1280x24" \
    "$HOME/godot/godot" --path . --rendering-driver vulkan --rendering-method mobile --resolution $res \
    --script tests/v23_shots.gd -- "${1:-all}" > build/shots_$res.log 2>&1
  grep -E "SHOT|DONE|SCRIPT ERROR" build/shots_$res.log
done

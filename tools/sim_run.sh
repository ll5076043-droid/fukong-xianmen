#!/bin/bash
# 用法：tools/sim_run.sh <场景名> <种子> <tick 数>   结果写 build/cmp_<场景>_<种子>.log
cd "$(dirname "$0")/.."
A=~/handoff-v6.9.6/浮空仙门-v6.9.6-开发交接包/03-源码/fukong-app
s=$1; seed=$2; n=$3; L=build/cmp_${s}_${seed}.log
{ timeout 400 ~/pwenv/bin/python tools/sim_js.py tests/scen/$s.json $seed $n $A /tmp/js_${s}_$seed.json 2>&1 | tail -2
  timeout 200 ~/godot/godot --headless --path . --script res://tests/sim_gd.gd -- tests/scen/$s.json $seed $n /tmp/gd_${s}_$seed.json 2>&1 | grep -E "GD_DONE|SCRIPT ERROR|^ERROR" -A1 | head -8
  python3 tools/sim_cmp.py /tmp/js_${s}_$seed.json /tmp/gd_${s}_$seed.json; echo SIM_DONE; } > $L 2>&1

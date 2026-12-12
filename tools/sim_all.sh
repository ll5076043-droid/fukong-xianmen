#!/bin/bash
# 全部对照场景 × 3 个种子；汇总写 build/sim_all.log
cd "$(dirname "$0")/.."
rm -f build/sim_all.log
for s in s1_v3:1500 s2_full:1500 s3_early:1500 s4_caps:1500; do n=${s#*:}; s=${s%%:*}
  for seed in 7 2024 99991; do tools/sim_run.sh $s $seed $n; echo "== $s seed=$seed n=$n" >> build/sim_all.log; grep -E "CMP|FIRST_DIFF|JS=|GD=|LAST|errs [1-9]" build/cmp_${s}_${seed}.log >> build/sim_all.log; done; done
echo ALL_DONE >> build/sim_all.log

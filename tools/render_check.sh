#!/bin/bash
# 软件渲染（Xvfb + lavapipe Vulkan，Mobile 渲染器）下统计 draw call 并截图
cd "$(dirname "$0")/.."
export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json
G="$HOME/godot/godot --path . --rendering-driver vulkan --rendering-method mobile"
rm -rf shots override.cfg; mkdir -p shots; touch shots/.gdignore
run(){ timeout 300 xvfb-run -a -s "-screen 0 1280x1280x24" $G "$@"; }
run -- --stats > build/render.log 2>&1; echo "stats=$?"
run --write-movie shots/sect.png --quit-after 6 > build/shot_sect.log 2>&1; echo "sect=$?"
run --write-movie shots/map.png --quit-after 6 -- --scene=map > build/shot_map.log 2>&1; echo "map=$?"
printf '[display]\nwindow/size/viewport_width=1280\nwindow/size/viewport_height=720\n' > override.cfg
run -- --stats > build/render_land.log 2>&1; echo "statsL=$?"
run --write-movie shots/sectL.png --quit-after 6 > build/shot_sectL.log 2>&1; echo "sectL=$?"
run --write-movie shots/mapL.png --quit-after 6 -- --scene=map > build/shot_mapL.log 2>&1; echo "mapL=$?"
rm -f override.cfg
echo RENDER_DONE

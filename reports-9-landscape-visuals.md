# reports-9：任务9 横屏与画面遗留（v23 / 7.1.1 / versionCode 23）

## 改动
1. 弹窗统一规则（core/game_ui.gd）：`_popup()` 统一入口，最大尺寸 = 设计分辨率 − 安全区（DisplayServer.get_display_safe_area 换算）− 24px 边距；`你不在时`（离线摘要/来访战报类长文）改为 ScrollContainer 内容区独立滚动；ConfirmationDialog 同样走 `_popup` 限高。
2. 事件/来访选项：`choice_grid()`，横屏两列，竖屏一列。
3. 横屏布局：面板占右半屏（anchor_left=0.5），左半屏露出场景（营造时可点场景落点）；15 个分页按钮改为单行、横向滚动（NavScroll）；状态栏、面板边距计入安全区。
4. 战报：历史默认只显示每场战争最近 3 条，「展开全部战报」切换。
5. 人物五官（core/face.gd，Prefab.get_mesh 对弟子/长老/掌门/首领统一应用）：发髻黑带抬离脸部；加眼睛、眉毛、嘴（长胡须者无嘴）。顶点色，无新贴图，draw call 不变。
6. 大地图首领（scenes/map.gd）：原先 rot=180 背对镜头，改为 0；高度 20→34（LEADER_SIZE），名牌高度随之调整。

## 测试
- tests/v23_ui_test.gd（新增，14 项）：V23_UI_ALL_PASS。
- tools/run_all_tests.sh：import、regression_native、offline_settle、codex、slot、settings、audio、ai_controller、v23_ui_test、ui_render 全部 STEP_OK；14 项依赖 three.js v6.9.6 对照源码的步骤（regression_3a/2e + 12 个 world_*）STEP_NOT_RUN（源码不在开发包内）。结论 RUN_ALL_TESTS_PASS_EXCEPT_NOT_RUN。
- 构建：build.sh → ASSERTS_OK；aapt2：com.fukong.xianmen versionCode 23 / 7.1.1 / targetSdk 35 / INTERNET+VIBRATE / arm64；apksigner v2+v3 通过；证书 SHA-256 2a32a3e3…0138909。
- 截图（xvfb+lavapipe，已 file_read 检查）：竖屏 4 + 横屏 2。

## 未验证
真机 / 模拟器上的安全区（刘海屏）表现；安全区换算在桌面环境恒为 0，只验证了无安全区路径。

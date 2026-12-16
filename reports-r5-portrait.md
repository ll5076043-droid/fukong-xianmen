# reports-r5：人物近景表现优化（2026-12-16）

## 本轮目标

以第四轮烘焙角色为基线，继续优化近景表现：降低布料直射高光与背光过曝、保留布纹层次，并让角色预览与游戏运行时对打坐鞋面规则一致。

## 改动

- `models/chars/robe.gdshader`
  - 布纹亮度改为 `clamp(d / 0.72, 0.90, 1.02)`，保留纹理细节但限制纯白剪裁。
  - 法线深度从 0.70 调至 0.58；粗糙度与高光参数收敛；背光从 0.20 降至 0.08。
  - 不改变袍色、滚边、腰封和发饰的色相参数。
- `models/chars/mat_skin_m.tres`、`mat_skin_f.tres`
  - 降低皮肤金属高光和轮廓光，避免近景脸部高光过硬。
- `core/disciple_anim.gd`
  - 增加 `_hides_shoes()`，目前只对已确认完整盘腿的 `Meditate_Loop` 隐藏独立鞋面；劳动、跪作、蹲作和战斗动作保留鞋面。
- `tools/chars/preview.gd`
  - 使用与运行时相同的鞋面规则；输出路径使用 `path_join`；记录每个角色的鞋面显隐状态；预览灯光仅用于截图对照，不改变游戏运行时环境。
- `tests/r3_chars_test.gd`
  - 增加鞋面节点和“仅打坐隐藏鞋面”断言。

## 验证

- `tests/r3_chars_test.gd`：`R3: 49 checks, 0 fails`，`R3_CHARS_ALL_PASS`。
- `tests/mobile_lod_test.gd`：骨骼采样 `60 / 30 / 0`，`MOBILE_LOD_ALL_PASS`。
- `tests/v27_font_test.gd`：`V27_FONT_SUMMARY 14 / 14`，`V27_FONT_ALL_PASS`。
- Godot 导入检查：完成项目初始化与全局类注册，无脚本错误；仅提示本机 Android build-tools 目录未由默认编辑器路径配置。
- 图形环境复拍：正面、侧面、近景截图已保存到 `shots/r5-portrait-20261216/`；日志输出 `SHOES_STATE 0 true ... 4 false 5 false ...`，其中两个 `Meditate_Loop` 角色的鞋面隐藏，其余动作显示。
- 截图统计：使用 Xvnc + OpenGL 兼容渲染；仅为软件环境对照，不代表真机亮度或帧率。
- 原生回归：`REGRESSION_NATIVE_ALL_PASS`；作用域 GDScript 检查 `checked=155, error_count=0`。
- 完整测试收口：`RUN_ALL_TESTS_PASS_EXCEPT_NOT_RUN 14`；其余执行项（含 UI Xvnc fallback）通过，14 个 three.js v6.9.6 对照步骤因源码不在本机而明确 NOT_RUN。

## 当前结论

第 4 轮及本轮下一阶段角色表现优化已完成代码与隔离图形验收。白袍在软件直射光下仍接近高亮区域，因此不能据此宣称真机显示安全；需要后续在真实移动渲染或设备上复测。骨骼、动作、LOD 和场景逻辑没有回归失败。

## 未验证与阻塞

- 本机没有真机、模拟器 KVM；未进行 Android 设备帧率、触控、屏幕亮度或音频听感验证。
- 当前 APK 构建是 ARM64 调试包，不是正式 AAB，也没有覆盖正式签名；正式 Play App Signing 需要所有者提供签名/Play 资料。
- 旧测试仍会报告部分退出期 `ObjectDB` / `resources still in use` 清理诊断；本轮未混入资源生命周期重构。

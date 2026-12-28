# 批次4d · 设置与错误日志 —— 交付报告

> 交付时间：2026-12-10（Asia/Shanghai）｜commit 以 git log 首行 `4d:` 为准
> 状态：**逻辑全绿；振动/部分画质效果未实机验证**（无设备）

## 1. 需求对照（交付书四-1 第4、6项）

| 要求 | 实现 | 验证 |
|---|---|---|
| **独立设置文件，绝不碰存档** | `core/app_settings.gd` → `user://settings.json`（与存档同目录不同文件）；读写只经 `AppSettings`，**SAVE_KEY/serialize/格式零关联** | 测试：导出存档 JSON **不含** volume/quality/vibrate/font_scale/colorblind 任一键；`SAVE_KEY` 常量原值 |
| 音量 | 滑杆 0–100%，写入即存 | 测试：写0.35→重读一致；越界5.0→钳制1.0 |
| 画质 | 三档（流畅/均衡/精致）= **MSAA 关/2×/4×**，即时应用到 viewport | 测试：非法值 `bogus`→回退 medium；应用代码 import 零错误（引擎枚举名按4.7 实测：`MSAA_DISABLED/2X/4X`） |
| 振动 | 开关持久化；**成就解锁时 `Input.vibrate_handheld(60)`**（引擎实测 API 在 Input 类，非 OS） | 测试：开关写读一致；**触发效果未实机验证** |
| 字体大小 | 滑杆 0.85–1.3×，应用到主题 `default_font_size` 与标题字号（22/26 基准均缩放） | 测试：1.2→重读一致；越界99→钳制1.3 |
| 色弱友好 | 开关持久化；开启=**高对比白字 + 状态色改蓝/橙**（成功 `8ecbff`/失败 `ffb26b`，替代绿/红） | 测试：写读一致；配对色由 `_ok_color/_bad_color` 统一出参 |
| **本地错误日志** | `core/error_log.gd`：**环形缓冲200条**（时间+来源+消息）。挂钩：①`execute()` 所有失败动作 ②HTTP 失败（status<0 或 ≥300）③`save_game` 写入失败 ④导入解析失败 | 测试：推210条→容量恰200、最旧被挤出、`tail(2)` 顺序、clear；坏导入→日志+1 |
| **一键复制** | 设置页「一键复制日志」（剪贴板）+「清空日志」；页面显示最近30条 | 测试/UI 集成渲染（57页遍历含设置页） |

**存档格式：零改动**（设置与存档物理隔离，双断言锁死）。

## 2. 实现

- **新 `core/app_settings.gd`**（AppSettings 静态单件）：默认值/加载（损坏文件→兜底默认）/写入即钳制即落盘。
- **新 `core/error_log.gd`**（ErrorLog 静态 ring）：`push/size/tail/text/clear`。
- **新页面 `settings`**：加入 `PAGES`（侧栏自动出「设置」按钮；页内滚动容器容纳第15个标签，无布局风险）；`open_page` 分发 + `settings_page()` 渲染全部控件与日志区。
- **`apply_settings()`**：字号/主题色/MSAA 统一应用（启动时+控件变更时调用）。
- **挂钩点**：`game_ui.execute`（失败入日志+成就振动）、`ai_transport` 完成点（HTTP 失败入日志）、`game_runtime.save_game/import_game`（失败入日志）。
- **`tools/regression_2e.py`**：集成测试期望 56→**57**（新增设置页各+1 检查——历史54→56同类标记同步）。

## 3. 测试与回归

- `tests/settings_test.gd`：**33 PASS / 0 FAIL → `SETTINGS_TEST_ALL_PASS`**（默认值/写读/钳制/落盘重读/损坏兜底/存档零关联/环形200/tail/导入失败挂钩）
- `regression_3a.py` → 全绿；`regression_2e.py` → **UI_INTEGRATION_SUMMARY 57 PASS 0 FAIL** 等全绿
- 启动 import：`SCRIPT ERROR=0`（过程中实测纠正两处4.7 API 名，见下）

## 4. 边界与未验证（如实）

- **错误日志覆盖范围**：游戏动作失败 / HTTP 失败 / 存档与导入失败——**引擎底层 GDScript 运行时错误走 stderr/logcat，无法被脚本层截获**，不在此日志内（无设备也未做 logcat 采集）。
- **振动**：`Input.vibrate_handheld` 为安卓触觉路径，**未实机验证**；非安卓平台该方法存在性由 `has_method` 运行时兜底。
- **画质**仅映射 2D MSAA 三档（本作为2D 场景）；更细的渲染分级未做。
- 字体缩放对带**固定字号覆盖**的控件（现仅标题26基准）已同步缩放；历史遗留的个别硬编码字号如有遗漏属外观问题，不影响功能。
- 设置文件随应用卸载清除；多设备间不共享（无云端，符合本任务范围）。

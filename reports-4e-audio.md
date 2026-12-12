# 批次4e · 音频框架 —— 交付报告（任务4 收尾）

> 交付时间：2026-12-10（Asia/Shanghai）｜commit 以 git log 首行 `4e:` 为准
> 状态：**框架逻辑全绿；无声可听验证（无素材、无设备）**

## 1. 需求对照（交付书四-1 第5项）

| 要求 | 实现 | 验证 |
|---|---|---|
| **BGM 加载** | `AudioKit` 启动时按序探测 `res://audio/bgm.{ogg,mp3,wav}`，存在即加载、循环播放（`loop` 属性自动置位） | 测试：**缺失路径 → `play_bgm()` 返回 false、不崩**（静默降级） |
| **SFX 加载** | 注册表 `sfx_click / sfx_ach`（各 .ogg/.wav 双路径），2 路播放池轮转 | 测试：缺素材/未知名 → false 不崩；池索引轮转正确 |
| **静音** | 设置页新增「静音（BGM+提示音）」开关 → `settings.json` 新键 `muted`；静音或音量0 → 全部播放器 **-80 dB** | 测试：muted→≤-80dB、volume0→≤-80dB、volume0.5→**-6.02dB**（linear_to_db 精确匹配）、volume1→0dB |
| **音量联动** | 4d 的音量滑杆现在**真实驱动**音频增益（滑杆回调 → `AudioKit.refresh()`） | 同上 dB 断言 |
| **前台/后台切换** | 监听 `NOTIFICATION_APPLICATION_PAUSED/RESUMED`（移动端）与 `FOCUS_OUT/IN`（桌面）：后台暂停 BGM，回前台恢复；**静音时恢复保持无声** | 测试：注入 `AudioStreamGenerator` 流逐项断言 `stream_paused` 与恢复标志（8项）+ 静音恢复不发声 |
| **风格未定 → 框架先行** | **不内置任何音频文件**；路径约定写进代码注释与设置页「试听」按钮提示 | 如实报告（见下「素材与许可」） |

**存档格式：零改动**（测试断言存档 JSON 无 `muted`/`volume` 键）。

## 2. 实现

- **新 `core/audio_kit.gd`**（class AudioKit，Node 单例）：`ensure(tree)` 挂树、`setup()` 幂等建 1×BGM + 2×SFX 播放器、`apply_audio()` 统一增益、`play_bgm/play_sfx`、`_notification` 前后台处理；静态 `refresh()/sfx()` 供全局调用。
- **`app_settings.gd`**：新增 `muted` 键（默认 false，读写钳制）。
- **`game_ui.gd`**：`_ready` 挂载 AudioKit；设置页加静音开关 +「试听提示音」按钮（素材未就绪时给出预期路径文案）；**成就解锁**处追加 `sfx("ach")`（与振动同点）。
- 前后台常量按引擎实测（探针）：`PAUSED=2015 / RESUMED=2014 / FOCUS_IN=2016 / FOCUS_OUT=2017`。

## 3. 测试与回归

- `tests/audio_test.gd`：**26 PASS / 0 FAIL → `AUDIO_TEST_ALL_PASS`**。注：主体跑在首个 `_process`——`SceneTree._init` 阶段树未初始化，`add_child` 不置入树标记（首轮4个 FAIL 的根因，已修正）。
- `regression_3a.py` → 全绿；`regression_2e.py` → 全绿（57页集成含设置页新控件）。
- 启动 import：`SCRIPT ERROR=0`。

## 4. 素材与许可（如实）

- **未引入任何音频素材**——音乐风格未定（任务书原话），框架按「文件在即播、不在则静默」交付；预期路径：`res://audio/bgm.{ogg,mp3,wav}`、`res://audio/sfx_{click,ach}.{ogg,wav}`。
- **许可事项当前为空**；后续引入时按任务要求选用可商用免费素材并在交付报告记录许可。

## 5. 边界与未验证（如实）

- **无听感验证**：headless 无音频输出、无素材、无设备——播放行为仅以 `playing/stream_paused/音量dB` 属性断言。
- SFX 为瞬态音，**后台不暂停**（仅 BGM 挂起），符合框架范围。
- 素材放入后需 Godot 导入生成 `*.import` 资源；`ResourceLoader.exists` 探测的是导入后资源。
- 未做音频总线分级（BGM/SFX 独立总线）——当前单一增益已覆盖需求；后续需要时可扩展。

## 6. 任务4 总览

批次 4a–4e 全部交付：离线结算摘要 / 图鉴与宗门志 / 多存档位与分享 / 设置与错误日志 / 音频框架。各批 commit、报告（`reports-4*.md`）与 `~/mcp_out` 拷贝齐全，HANDOFF 已逐项标记。**遗留：真机验收（含 4c 分享、4d 振动画质、4e 听感）与正式 APK 打包（随任务5）。**

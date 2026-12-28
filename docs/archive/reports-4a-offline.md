# 批次4a · 离线结算与「你不在时」摘要 —— 交付报告

> 交付时间：2026-12-10（Asia/Shanghai）｜commit 以 git log 首行 `4a:` 为准
> 状态：**代码全绿；真机未验证**（本批无设备交互项，逻辑全部可 headless 验证）

## 1. 需求对照（交付书四-1 第1项）

| 要求 | 实现 | 验证 |
|---|---|---|
| 离线期间继续发展（宗门+世界） | `OfflineSettle.settle()`：在 `GameRuntime.start()` 加载存档后、进游戏前，用**线上同款 `step()`/`frame()` 推进循环**跑完离线天数 | 测试：宗门日+3、九州日+3、资源/事件变化真实发生 |
| 封顶：≤3天或按时间衰减 | `away_hours = clamp((now-savedAt)/1e6, 0, 72)`，`days = floor(away_hours)`，**1离线小时=1游戏日，最多3天** | 100小时→3天；30分钟→0；恰好1小时→1天 |
| 离线不调用云端 | settle 在本地 GDScript 内完成，无任何 HTTP；`ensure_ai()` 在 settle **之后**才启动（联网） | 代码路径审查 |
| 事件：生成但留待玩家处理 | 离线期间事件照常进入 `state["events"]`（未决事件数组），不被自动裁决；新事件全部列进摘要「九州见闻」 | 测试：chron 新增条目逐条核对 |
| **摘要必须等于真实变化** | 摘要的 res_delta/rep_delta 由 settle 前后快照差值生成，`chron_new` 从 `W.chron` 切片——**与真实状态逐项一致** | 测试：res_delta == 实际差值（逐资源）、rep_delta==实际、chron 条目均存在于 W.chron |
| 修复「离线收益超过封顶」 | 原 three.js 存档**没有 savedAt，加载时按0处理→离线结算为0**（不会超顶）；本批 `load_game` 返回 savedAt 后，封顶逻辑由上面的 clamp 保证 | 测试：savedAt 缺失→不结算；100h→恰好3天不超 |

**结算即落盘**：settle 结束立即 `save_game()` 刷新 `savedAt` → 同一存档**只会结算一次**（测试：二次启动摘要为空）。

## 2. 实现细节

- **新文件 `core/offline_settle.gd`**（class OfflineSettle）：唯一入口 `settle(rt, saved_at_msec) -> Dictionary`；不满足条件（savedAt≤0 / 离开<1h / 新档）返回空字典。
- **`core/save_data.gd`**：`load_game()` 返回值新增 `savedAt` 字段（正常/备份恢复路径带值，损坏/新档=0）。**存档格式未变**（serialize 本就写 savedAt）。
- **`core/game_runtime.gd`**：`start()` 记录 `saved_at`，初始化完毕后调 settle，结果存 `runtime.offline_summary`。
- **`core/game_ui.gd`**：`_ready()` 末尾若摘要非空 → 弹 `AcceptDialog`「你不在时」：离开小时数、推进天数、宗门/九州日变更、逐项资源与声望 delta、弟子任务数变化、最多6条九州见闻（更多→指引去九州页）、说明封顶。

## 3. 测试

`tests/offline_settle_test.gd`：**15 PASS / 0 FAIL → `OFFLINE_SETTLE_ALL_PASS`**
场景：100h离档（封顶3天+四重一致性核对+落盘+不重复结算）｜30分钟（不结算）｜savedAt缺失（不结算）｜新档（不弹）｜恰好1小时（恰1天）。

**回归（本批改动触及 save/runtime/UI）**：
- `regression_3a.py`：`REGRESSION_3A_ALL_PASS`（74+32+9+9+7+编译）
- `regression_2e.py`：`REGRESSION_2E_ALL_PASS`（逻辑+UI规则570/4101+集成56+pick4）
- 启动 import：`SCRIPT ERROR=0`

## 4. 已知边界

- 离线期间**不结算**「按天触发的收益事件之外」的东西——凡线上 step() 会发生的都会发生（含天劫等），摘要只**展示**资源/声望/见闻/任务数变化；逐事件流水不逐条列出（见闻条目可溯）。
- 旧 three.js 存档无 savedAt → 首次进入**不结算**（之后每次保存都有 savedAt，离线生效）。
- 设置页/音频/图鉴/多存档为后续批次（4b–4e）。

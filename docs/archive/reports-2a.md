# 浮空仙门 · Godot 迁移 2a（存档结构与读写）报告

## 改动
- `core/save_data.gd`：移植 game.js 的 newState / migrateSave / applyData / save / loadData（去掉网格部分）。
  - 存档 key 仍为 `xianxia-floating-sect-v1`，版本 v4；字段名、结构与 three.js 版一致，`world` 原样保留。
  - v1→v2→v3→v4 逐级迁移；版本不在 1..4、缺 `buildings` 或 `res` 的存档拒绝，不静默覆盖。
  - 主档 + `.bak1` / `.bak2` 备份；主档损坏时原数据另存为 `.broken-<时间>`，再从备份恢复。写入先写临时文件再改名。
  - 存档暂存在 Godot 的 `user://`；手机上读取旧 WebView 存档留到阶段 4。
- **有意差异（已与所有者确认）**：读档时恢复建筑等级，钳制在 1..5。three.js 版 `applyData` 用 `place()` 重建建筑，等级全部回到 1 级（已在 v6.9.6 原版实测确认）；正式版暂不修。
- `core/mulberry.gd`：和 game.js `mulberry32` 逐位一致的随机数，供 2b 以后做 JS/GDScript 数值对照。
- `tests/save_test.gd` + `tests/fixtures/v1~v3save.json`（复制自 fukong-app）；`tools/crosscheck_js.py`：把 Godot 写的存档交给 three.js v6.9.6 读取。

## 测试
| 项 | 结果 |
|---|---|
| save_test（无头） | **30 / 30** |
| ├ v1/v2/v3 迁移到 v4，建筑/弟子数、宗门等级、天数、灵石、world 不丢 | 12/12 |
| ├ 建筑等级恢复 + 越界钳制 | 2/2 |
| ├ 弟子名字、资质与 JS 一致 | 2/2 |
| ├ 拒绝非法存档（v0、v5、缺 res、坏 JSON） | 4/4 |
| ├ 存-读往返，存档字段名与 JS 完全一致，v=4 | 5/5 |
| ├ 主档损坏 → 从备份恢复，原数据另存 | 2/2 |
| └ mulberry32 三个种子各 1000 个数与 node 输出一致 | 3/3 |
| 反向：Godot 写的存档 → three.js v6.9.6 读取 | 建筑 12、弟子 6、宗门 3 级全对，6 个弟子名字一致，页面 0 报错 |

## 未做 / 已知
- 只移植了存档结构和宗门部分的读档；`world` 只做原样保存，内容校验（JS 的 `sanitize`）放到 2d。
- 弟子缺 `seed` 时，JS 用 `Math.random()`，这里用 `randf()`，两边结果本来就不确定，不影响对照。
- 读档时建筑 id 和 JS 一样重新分配，`nextId` 行为一致。
- 本批没改画面，没出新 APK。

## 补丁（2a.1）
- 建筑类型从 21 种补到 32 种（漏了 SC 扩展模块的 corridor、crystal、shanmen、bell、lingguan、arena、merit、chuangong、law、ancestor、cave）；旧列表会在读档时丢弃这些建筑。
- 新增 5 项测试：32 种建筑各一座的存档读档、存档往返、等级保持，未知类型丢弃。save_test 35/35。

# 批次4c · 多存档位与导出分享 —— 交付报告

> 交付时间：2026-12-10（Asia/Shanghai）｜commit 以 git log 首行 `4c:` 为准
> 状态：**逻辑全绿；分享/MediaStore 为设备路径 —— 未实机验证**（无设备）

## 1. 需求对照（交付书四-1 第3项）

| 要求 | 实现 | 验证 |
|---|---|---|
| **多存档位** | `SaveData` 新增槽位函数：**3 个槽、纯新文件**——槽1 的 key 就是原 `SAVE_KEY`（一字不变），槽2/3 = `xianxia-floating-sect-v1-slot2/3`；**每个槽与主存档完全同格式**（`export_game()` 直出 JSON），无任何存档格式改动 | 测试：`slot_key(1)==SAVE_KEY`；槽文件过 `SaveData.parse()` 全链路（migrate/apply）day=66 往返一致；`slot_info` 元数据正确 |
| 槽位操作 | 存入 / 读取（**读取走既有 import 确认流**，确认时先自动保存槽1 再载入）/ 导出到文本框（接通既有复制·分享链）/ 删除（**槽1 拒删**，主存档保护） | 测试：写读往返、空槽/损坏槽标记、`slot_clear(1)==false` 且主档完好、槽2 删除、槽3 腐坏可删、槽→`import_game` 全链路 |
| **导出/分享不加存储权限** | 安卓双通道：①系统分享 `ACTION_SEND` chooser（**零权限**）②保存到「下载」走 **MediaStore.Downloads（API29+，零权限）**——manifest 仍只有 INTERNET+VIBRATE | Java 编译过（3a `java_compile`，classpath=Godot API+Android 35）；**运行时行为未实机验证** |
| 桌面降级 | 无插件环境：分享→**剪贴板**；「保存到下载」→报错并指引；「导出到文件…」→**FileDialog 落盘**（仅桌面显示该按钮） | 测试：headless 下 `share→clipboard`、`save_downloads→拒绝+原因`、`save_file` 内容一致 |
| 设备项如实标注 | 报告与 UI 文案均标 API29+/未实机验证 | 本报告 |

## 2. 实现

- **新 `core/share_kit.gd`**（class ShareKit）：`share()` / `save_downloads()` / `save_file()`，全部返回 `{ok, how|err}`，永不抛错、自动降级。
- **`android_ai/.../FukongAI.java`** 追加 `@UsedByGodot shareText(title,text)`（Intent chooser）与 `saveDownloads(filename,text)`；**新 `MediaStoreWriter.java`** 隔离 API29 调用（pre-29 设备不触发类加载，返回 `needs-api-29` 由 UI 提示改用分享）。插件注册/manifest **零改动**。
- **`SaveData`**：`SLOT_N=3` + `slot_key/slot_write/slot_read/slot_clear/slot_info`（元数据用原始 JSON 直读，不经 migrate；损坏标 `corrupt`）。
- **`save_page`**：新增「多存档位」区（3 槽状态行 + 每槽 3–4 按钮，按钮 key=`slot_saveN/slot_loadN/slot_exportN/slot_delN`）与「导出与分享」区（`share_save`/`save_dl`/`export_file`）。

## 3. 测试与回归

- `tests/slot_test.gd`：**24 PASS / 0 FAIL → `SLOT_TEST_ALL_PASS`**
- `regression_3a.py`：**含 `java_compile`（glob 全部插件 Java，覆盖新增两文件）**+ 策略/安全/HTTP → 全绿
- `regression_2e.py`：逻辑 + UI 规则 570/4101 + **集成 56 页（含改版存档页渲染）** + pick → 全绿
- 启动 import：`SCRIPT ERROR=0`

## 4. 边界与未验证（如实）

- **未实机验证**：系统分享弹窗、MediaStore 落盘、FileDialog 选路径——均无设备；`shareText/saveDownloads` 仅编译验证。
- **本批未重打包 APK**：插件改动已通过 javac（Godot API + Android 35 classpath），正式打包与 APK 约束复核（≤30MB、双权限、SHA-256）随**任务5 发布准备**统一执行。
- API<29 设备「保存到下载」返回 `needs-api-29`，UI 提示改用系统分享（仍零权限）。
- 槽位为独立文件：删除应用数据会一并清除（与主存档同生命周期）；未做云端。

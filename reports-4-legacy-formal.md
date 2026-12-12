# 阶段 4：旧档迁移与正式包 — 交付报告

日期：2026-12-11　仓库：`~/fukong-godot`　前置：阶段 3b `f7cfb63`

## 1. 范围与验收对照（HANDOFF 阶段 4）

| 要求 | 状态 |
| --- | --- |
| 手机上读 WebView 旧存档（localStorage/LevelDB，隐藏 WebView 思路，参考 `LegacyReader.java`） | ✅ 双源隐藏 WebView 实现，桌面逻辑测试 16/16；**覆盖安装实读未实机验证** |
| 改回正式包名 `com.fukong.xianmen` | ✅ badging 实测 |
| versionCode ≥ 21（v6.9.6 = 20，覆盖安装需更大） | ✅ versionCode **21**，versionName `7.0.0`（可调） |
| release 签名 | ✅ 正式证书 SHA256 `2a32a3e3…138909`，与 v6.9.6 APK 同证书（apksigner 实测比对） |
| 覆盖安装 v6.9.6 后能读到存档 | ⚠️ 链路各环节已验证，**无设备，未实机验证** |
| 体积 ≤30MB、权限仅 INTERNET+VIBRATE、arm64、targetSdk35 | ✅ `tools/export.sh` 断言全过 |

## 2. 旧档迁移实现

### Java（插件内，随 AAR 打包）
- `LegacyReader.java`：隐藏 WebView 分两源读取 `xianxia-*` 键（localStorage 按源隔离）：
  - **A. `file:///android_asset/legacy.html`** —— 6.2.1 及更早（file:// 源）；
  - **B. `https://appassets.androidplatform.net/legacy.html`** —— 6.2.2~6.9.6：拦截请求吐同一份 HTML，让脚本在 appassets 源下执行（6.9.6 的存档所在源）。
  - 每源 4s 超时兜底；同名键以 B（较新版本）为准；合并为 `{key: rawJson}` 一次性交回。
- `FukongAI.legacyRead()`：一次性调用，UI 线程执行，单飞防重入，`legacy_read(json)` 信号回传。
- `assets/legacy.html`（414B，AAR→APK 实测已合并）。

### GDScript
- `core/legacy_import.gd`（`LegacyImport.ensure()`）：
  - 标记文件 `user://legacy_import.done` 保证**至多尝试一次**；
  - **已有 Godot 存档绝不覆盖**（只记标记跳过）；
  - 载荷依次尝试主档 → `.bak1` → `.bak2`，**`SaveData.parse` 验证通过才落盘**（坏档不写）；
  - 无插件（桌面）立即记标记；插件信号 + 12s 超时轮询。
- `main.gd` 启动挂载：`await LegacyImport.ensure()` 后再 `runtime.start()`（仅首次启动可能等待，典型 <1s）。
- 存档格式**未改**：v6.9.6 已是 SAVE_VER=4，`SaveData.parse` 直接兼容（含建筑等级恢复的既有修复）；旧 localStorage 不删，作兜底。

## 3. 正式包与导出

- `export_presets.cfg`：preset.0「Android」转正（`com.fukong.xianmen`、浮空仙门、code 21、7.0.0）；probe 配置完整保留为 preset.1「AndroidProbe」（`.probe` 包名，供后续调试）。
- `tools/export.sh`：新增硬断言（包名 / versionCode≥21 / targetSdk35 / 权限恰 2 项 / 正式证书 / ≤30MB），不一致直接 `exit 1`。

### `tools/export.sh` 端到端结果（`ASSERTS_OK` + `EXPORT_DONE`）
| 项 | 值 |
| --- | --- |
| 包名/版本 | `com.fukong.xianmen` / versionCode **21** / versionName **7.0.0** / 标签 浮空仙门 |
| SDK | minSdk 24 / **targetSdk 35** / compileSdk 35 |
| 权限 | 仅 INTERNET、VIBRATE |
| 原生 | 仅 arm64-v8a |
| 签名 | v2+v3 验证通过；证书 SHA256 `2a32a3e3a5ab41828734fc05a9c786792b37cf1106b296a14304ea7e80138909`（= v6.9.6 同证书） |
| 体积 | 23,345,016 B（22.3MB ≤ 30MB） |
| 插件 | dex 含 `LegacyReader/FukongAI/AiHttp/KeyVault/KeyPolicy`；manifest 含 `org.godotengine.plugin.v2.FukongAI` |
| 旧档资产 | APK 内 `assets/legacy.html` ✓ |
| 冒烟 | `pck=0`、`pckrun=0`、场景渲染 `STATS_DONE`、0 SCRIPT ERROR |

## 4. 测试结果

| 套件 | 结果 |
| --- | --- |
| `tests/legacy_import_test.gd`（新增） | **16/16 `LEGACY_IMPORT_ALL_PASS`**：导入、建筑等级 [3,2] 保留、弟子/天数/资源保留、bak1 回退、已有存档不覆盖、坏档不落盘、标记防重入、无载荷只记标记 |
| `tools/regression_3a.py` | **`REGRESSION_3A_ALL_PASS`**（启动挂载改动后重跑） |
| `tools/regression_2e.py` | **`REGRESSION_2E_ALL_PASS`**（570/4101、56/0、4） |
| `tools/export.sh` | **`ASSERTS_OK` + `EXPORT_DONE`** |

## 5. 未验证项（诚实边界）

1. **未实机验证**：无 Android 设备。特别地——「同签名覆盖安装 v6.9.6 → 隐藏 WebView 读出 localStorage → 首启自动导入」这条真机链路未跑；桌面测试覆盖了除 WebView/LevelDB 实读之外的全部逻辑。风险点：WebView 源隔离行为、覆盖安装数据保留，均按 Android 文档与旧版源码（MainActivity 无 `setDataDirectorySuffix`，同走默认 `app_webview/`）实现，需真机确认。
2. 首次启动迁移期间有最长 12s 的等待窗口（信号超时兜底；正常路径 <1s）。
3. `versionName 7.0.0` 为本阶段拟定（交接只要求 versionCode≥21），如需其他命名可一行修改。
4. 旧版偏好键（`xianxia-style/vib/q`）未迁移：新版本不读取这些键。
5. 阶段 3b 遗留：真实 API 冒烟（`tests/ai_live_test.gd`）等 Cloudflare 解封，watcher 仍在跑。

## 6. 交付物

- 代码：本仓库阶段 4 提交（见 git log）。
- APK：`build/fukong-godot-proto-signed.apk`（正式包名、正式证书签名）→ `mcp_out/fukong-xianmen-godot-v21-signed.apk`。
- 本报告：仓库 + `/home/user` + `mcp_out`。

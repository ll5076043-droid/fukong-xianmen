# 阶段 3b：AI 控制器、AI 界面与 Gradle 插件集成 — 交付报告

日期：2026-12-10　仓库：`~/fukong-godot`　提交：`f7cfb63`（基于 3a 的 `fed0d33`/`13cba2f`）

## 1. 范围与验收对照

| 要求 | 状态 |
| --- | --- |
| AI 控制器（TD 调度/历史、NPC/聊天、史观、schema/适配、安全文本上报、离线回退） | ✅ `core/ai_controller.gd`，端到端测试 60/60 |
| AI 设置与 NPC 界面（服务地址/模型/掩码密钥状态、取消、TD/NPC 流程） | ✅ 原生 14 页导航新增 `ai_page`、`talk_page`（5/7 底部导航），流式 `_on_ai_partial` |
| 连接原生传输与流式解析 | ✅ 桌面 HTTP + 插件桥接；`ai_sse.gd` 支持 OpenAI/Anthropic/Gemini 方言 |
| 构建 AAR 并接入 Android Gradle 导出 | ✅ 导出验证通过（见 §4），APK 含插件类与 manifest 注册 |
| 保留自定义小模板 / arm64 / probe 包 / target35 / ≤30MB | ✅ 逐项见 §4 验证表 |
| 端到端 mock/对抗/陈旧世界/离线测试 | ✅ 60 项控制器测试 + 3a 全套 + 2e 回归 |
| 重跑 2e 回归 | ✅ `REGRESSION_2E_ALL_PASS` |
| 真实 API 凭证不进代码/存档/报告/Git | ✅ 凭证仅环境变量注入；配置与导出均无密钥 |
| 未实机验证 | 无设备，所有结论为桌面构建/静态验证 |

## 2. AI 控制器（`core/ai_controller.gd`）

- **天道（TD）**：离线规则报告（原始规则口径）与云端报告两路；云端产出动作/征兆/反制经 schema 校验 + 白名单（`AiPolicy` 17 名模型）+ 钳制后落库；非法 JSON 拒收重试，超预算离线回退。
- **NPC/交谈**：关键词分支对齐原版 `ai.js`（结盟→`faction.ally`、指点/拜会/便宜/引荐等）；提案时两笔交易上限；取消与过期世界（`ai_gen` 代际）丢弃结果。
- **注入防护**：注入文本整体作废（`imp≤-2`、零正收益、拒绝清单上报），只以安全文本进入界面。
- **史观**：固定离线篇目 + 云端生成走同一安全管道。
- **密钥**：仅内存/Keystore（桌面内存），界面只显示掩码状态；无密钥时全部离线可玩。

## 3. 测试结果

| 套件 | 结果 |
| --- | --- |
| `tests/ai_controller_test.gd` | **60/60 `AI_CONTROLLER_ALL_PASS`**（log `build/3b_controller.log`） |
| `tools/regression_3a.py`（最终重跑） | **`REGRESSION_3A_ALL_PASS`**（策略 74/134、安全 32、KeyPolicy 9、原生 HTTP 9、Godot HTTP 7、javac） |
| `tools/regression_2e.py`（最终重跑） | **`REGRESSION_2E_ALL_PASS`**（2d + UI 规则 570/4101 + 集成 56/0 + 拾取 4；新增 AI/交谈 2 页） |
| `tests/ai_live_test.gd`（真实 API） | 见 §5 |

控制器测试覆盖：离线 TD/NPC 规则、无密钥配置与导出、提示词白名单与 schema 标签、mock 云 TD（动作/征兆/反制）、非法拒收、溢出钳制、乱码→离线、解析重试、预算离线、NPC 结盟（世界文案含“同盟”）、注入全作废、取消回滚、回合上限、陈旧世界丢弃、史观离线规则、3 笔交易 + 提案时两笔上限、排程 TD tick、无密钥持久化。

**回归中修复的缺陷**：`clip()` 的 PCRE2 非法 `\u` 字符类（曾致 `sub` 静默返回空串）；`ai_sse` 坏 JSON 走引擎会打 ERROR 的解析路径（回归门禁误报）；`regression_2e` 对 UI 集成页数的硬编码 54→56。

## 4. Gradle 导出集成（桌面构建验证）

### 配置
- `export_presets.cfg`：`gradle_build/use_gradle_build=true`、`gradle_build/compress_native_libraries=true`、`gradle_build/min_sdk="24"`、`gradle_build/target_sdk="35"`、`plugins/FukongAI=true`；包名 `com.fukong.xianmen.probe`、arm64、仅 INTERNET+VIBRATE、`package/signed=false`（导出后另行签名）不变。
- `android/build` 由 `android_source.zip` materialize（**不入库**，`.gitignore` 排除；重装走模板或 Project 菜单）；`android/.build_version=4.7.2.stable`。
- 模板补丁：`config.gradle` compileSdk/targetSdk=35、buildTools 35.0.0；wrapper 指向 GitHub `gradle-8.11.1-bin.zip` + 官方 SHA256（`services.gradle.org` 在沙箱被重置）；`packagingOptions` 对 `libgodot_android.so` 加 `pickFirst`。
- 插件接入：`android/plugins/FukongAI.gdap` + `FukongAI-release.aar`（裸 AAR 扫描在本版 Godot 是空实现，必须 gdap + preset 开关）。
- 自定义小模板：godot-lib AAR 内 arm64 `.so` 替换为 `fukong_release.apk` 的 `.so`（SHA 一致），`compress_native_libraries=true` 走 legacy 压缩。

### 验证（`build/fukong-godot-gradle-signed.apk`）
| 项 | 值 |
| --- | --- |
| 大小 | **23,332,342 B（22.3MB ≤ 30MB）** |
| 签名 | apksigner verify OK，v3；证书 SHA256 `2a32a3e3a5ab41828734fc05a9c786792b37cf1106b296a14304ea7e80138909`（正式签名证书） |
| 包名 | `com.fukong.xianmen.probe` / versionCode 1 / 0.1.0 |
| SDK | minSdk **24** / targetSdk **35** / compileSdk **35** |
| 权限 | 仅 `INTERNET`、`VIBRATE` |
| 原生 | 仅 `arm64-v8a`；`libgodot_android.so` 与自定义模板 SHA 一致 |
| 插件 | dex 含 `com/fukong/xianmen/{FukongAI,AiHttp,KeyVault,KeyPolicy}`；manifest 含 `org.godotengine.plugin.v2.FukongAI → com.fukong.xianmen.FukongAI` |

**未实机验证**：无 Android 设备，未做安装/启动/运行时验收；不宣称设备侧通过。

## 5. 真实 API 冒烟（`tests/ai_live_test.gd`）

- 凭证仅从环境变量 `FUKONG_AI_KEY/BASE/MODEL` 读取，不写入代码、配置、存档、导出或报告；测试断言配置文件与导出 JSON 均无密钥。
- 会话早期：`GET https://api.megaseek.dev/v1/models` → **200**（模型 `deepseek-v4.1-flash`），连通性与密钥有效性已证实。
- 之后 megaseek/Cloudflare 对沙箱 IP 开始 TLS 握手重置（`Connection reset by peer`；同期 `api.github.com` 正常），`ai_live_test.gd` 的三个联网检查未能完成；注入钳制、无密钥持久化等 6 项本地检查通过（`6 passed, 3 failed` 均为“连不上服务商”）。
- **待解封后重跑**：`FUKONG_AI_KEY=… FUKONG_AI_BASE=https://api.megaseek.dev/v1 FUKONG_AI_MODEL=deepseek-v4.1-flash godot --headless --path . --script tests/ai_live_test.gd`，期望 `AI_LIVE_ALL_PASS`。
- 测试密钥为会话临时凭证，**建议用后轮换**。

## 6. 已知问题与后续

1. megaseek 解封后补跑 live 测试（§5）。
2. Gradle 导出首跑需网络拉依赖；wrapper 已固定 GitHub+SHA。
3. 阶段 4：正式包名 `com.fukong.xianmen` 与签名迁移、旧 WebView 清理、`.probe` 转正。
4. 交接文档已更新（`HANDOFF-godot-迁移交接任务书.md` 阶段 3b 节）。

## 7. 交付物

- 报告：本文件（仓库 `reports-3b-ai-android.md` 与本地 `/home/user`）。
- 代码：提交 `f7cfb63`（23 文件，+2311/−17）。
- APK：`build/fukong-godot-gradle-signed.apk`（probe，正式证书签名）→ `mcp_out/`。
- 插件 AAR：`android_ai/build/outputs/aar/FukongAI-release.aar`（3a 起已交付，未变）。


# 浮空仙门 · Godot 迁移 交接任务书（2026-12-10，截至 2c）

> 写给接手的开发 Agent。请按顺序阅读：
> 1. `~/handoff-v6.9.6/浮空仙门-v6.9.6-开发交接包/01-提示词/浮空仙门-交接开发提示词.md` 的「一、通用上下文」——硬性约束全部继续有效（包名、签名、存档兼容、Key 不进存档、AI 只走白名单、离线可玩、手机优先、只有两项权限）。
> 2. 同目录《浮空仙门-v6.9.6-后续任务交付书.md》——three.js 版现状、代码地图、环境上的坑。
> 3. 本文件——Godot 迁移做到哪了、所有者做过哪些决定、剩下怎么做。
> 4. `~/fukong-godot/reports-proto-v0.1.0.md`、`reports-2a.md`、`reports-2b.md`。
>
> 本文件与 v6.9.6 任务书冲突时，以本文件为准（例如 APK 体积上限、引擎）。

---

## 一、所有者已经做过的决定（不要再问）
1. **正式迁移到 Godot 4.7.2**（推翻 v6.9.6 任务书「三-5 继续用 three.js」）。
2. **APK 体积上限放宽到 30 MB**（原 15 MB）。实测 Godot 空项目 arm64 官方模板 26.4 MB、精简模板 21.8 MB。
3. **任务 4（留存与系统）暂停**，专心迁移。three.js 版只修 bug，不加功能。
4. **读档恢复建筑等级**：three.js v6.9.6 的 `applyData` 用 `place()` 重建建筑，等级全部回到 1 级（已实测确认）。Godot 版修复；**three.js 正式版暂不修**。
5. 暂不做真机测试（所有者暂时没有设备）。所有性能、触控、启动结论都要写「未实机验证」。

## 2d.1 接手更新

- 已开始 2d：世界静态数据、初始化与旧档校验完成，见 reports-2d1.md。
- 新对照30场景通过；存档35项、2c单测38项、2c对照73场景2444快照回归通过。
- 未接入真实读档入口，禁止以校验失败的 null 覆盖旧档。
- 下一批2d.2：基础查询、经济关系与核心动作白名单；整个2d尚未完成。

## 2c 接手更新

- 2c 指定逻辑已完成：招募晋升、峰主任免、建造拆除升级、宗门升级、云游结算、大比与委托。
- 详见 `reports-2c.md`；入口 `core/sect_actions.gd`，通过 `bind_simulator(sim)` 绑定同一状态。
- 新增原版操作/逐秒对照 73 场景 2444 快照，以及 38 项边界单测；完整回归入口 `python3 tools/regression_2c.py`。
- 原 2b 全量 12 组、每组 1500 秒回归通过。
- 仍未接入界面，未出新 APK，未真机/模拟器验证；下一步 2d 世界逻辑。
- 下表原 2b Git 提交/工作区描述是历史记录，当前提交请以 `git log` 为准。

## 二、当前状态

### 仓库与产物
| 项 | 位置 / 值 |
|---|---|
| Godot 项目 | `~/fukong-godot`，Git 分支 `main`，最新提交 `391598c`，工作区干净 |
| 引擎 | `~/godot/godot`（4.7.2.stable.official，SHA-512 已核对），Android 官方模板已装在 `~/.local/share/godot/export_templates/4.7.2.stable/` |
| 精简 release 模板 | `~/godot/custom/fukong_release.apk`（自编译 arm64，关了 2D 物理、Jolt、导航、联机、XR、glTF 运行时、SVG、视频、MP3、复杂排版、可视化着色器等；**没做 LTO**，见四-1） |
| 自编译源码 | `~/godot-src/godot-4.7.2-stable`，配置 `custom_fukong.py`，NDK 29.0.14206865 在 `~/android-sdk/ndk/` |
| 最新样机 APK | `~/mcp_out/fukong-godot-proto-v0.1.3.apk`，22.9 MB，包名 `com.fukong.xianmen.probe`（**不会覆盖正式版**），release 证书 `2a32a3e3…0138909`，权限 INTERNET + VIBRATE，minSdk 24 / targetSdk 36，仅 arm64-v8a |
| three.js 正式版 | `~/handoff-v6.9.6/…/03-源码/fukong-app`，分支 `v6.9.x`，`a29dae8`，**未改动** |
| 签名 | 已解压到 `fukong-app/signing/`（在 .gitignore 里）。Godot 项目里**没有**签名文件，`tools/export.sh` 从那里读，密码走环境变量，不打印 |
| 其他 | `~/fukong-godot-probe`（阶段 0 探针，可删）、`~/skills-ref`（游戏开发 skill 仓库副本，Apache-2.0） |

### 已完成
| 阶段 | 内容 | 验证 |
|---|---|---|
| 0 | Godot 能出包、签名、守住权限；自编译精简模板 | 证书、包名、权限核对通过 |
| 1 | 宗门 + 大地图静态样机（按材质合批、MultiMesh 军队/旗/云、势力名 2D 标签、中文字体） | 软件渲染 draw call：宗门 1、大地图 5；截图自查 |
| 2a | 存档结构与读写 `core/save_data.gd`：key `xianxia-floating-sect-v1`、v1→v4 迁移、主档 + 两个备份、损坏另存、32 种建筑、读档恢复等级 | `tests/save_test.gd` **35/35**；Godot 写的存档 three.js v6.9.6 能读（`tools/crosscheck_js.py`） |
| 2b | 宗门每秒循环 `core/sect_sim.gd`：产出/消耗/坊市/仓储、修炼突破、峰脉/峰主/中轴、灵潮、律令、成就、天气、事件倒计时、传送阵；`core/mulberry.gd` 与 JS 逐位一致 | 与真实 v6.9.6 simTick **逐 tick 对照 12/12 通过**（4 场景 × 3 种子 × 1,500 秒） |

### 项目结构（`~/fukong-godot`）
```
core/   prefab.gd composer.gd（合批） look.gd orbit.gd hud.gd
        save_data.gd（2a） mulberry.gd sect_sim.gd（2b）
scenes/ sect.gd map.gd           main.gd/main.tscn（入口，-- --scene=map / --stats）
data/   sect_data.json（v6.9.6 运行时导出：32 种建筑定义 + 5 岛 516 地块）
models/ 34 个 GLB（由 tools/decompress_glb.cjs 从 ~/art-assets/models 解压 meshopt 得到）
fonts/  wenkai.ttf + OFL.txt
tests/  save_test.gd  sim_gd.gd  fixtures/v1~v3save.json  scen/s1~s4*.json
tools/  export.sh（导出+签名+核对） render_check.sh（软件渲染统计+截图）
        sim_js.py sim_cmp.py sim_run.sh sim_all.sh（数值对照） crosscheck_js.py decompress_glb.cjs
```

## 三、剩下的任务

### 2c 弟子（已完成，以下保留原验收范围）
- 招收（费用、上限 capOf、山门 -20%）、弟子身份晋升（杂役→外门→内门→真传，传功殿、真传洞府席位）、任命/卸任峰主
- 云游探索 `S.exp`（EXP_T=60，expDone 结算、12% 受伤；**2b 的 sim_tick 里有 assert 拦着 exp 非空，做 2c 时去掉**）
- 宗门大比（bigComp，180 秒冷却）、宗门委托（genComm 用 mulberry32((day*977+level*31)|0)）
- 验收：沿用 2b 的对照工具，玩家操作在 JS 和 Godot 同一 tick 执行，逐 tick 比较。
- 同时补 2b 留下的：建造（place：解锁、浮岛已购、占地、费用、唯一）、拆除（返还 50%）、升级、宗门升级的对照。

### 2d 九州世界（下一个）
- `world-core.js / world-ext.js / world-war.js`：地区、势力、关系、战争、条约、事件、分舵（`x.br`）、战报（`x.ww.wr`）、恩怨与叛离（每 20 天最多 1 次、每 60 天最多 2 次、弟子 ≥4 才触发、最强弟子不叛离）、支援任务、规则天道攻势。
- `world.sanitize` 的校验要一起移植（2a 只是原样保存 world）。
- 对照方法同 2b；world 里还有 `Math.random`（world-core 3 处、world-ext 3、world-map 5、world-ui 2、world-war 1），先排查哪些是逻辑、哪些是渲染。

### 2e 接界面
- 状态栏真实数值、点建筑弹面板（升级/拆除/丹方/律令）、弟子列表、随机事件弹窗（2b 只做了抽事件）、灵光拾取。
- 可点选的建筑要从合并网格里拆成单独节点，draw call 会增加——如实报告，大地图仍要保持合批。

### 阶段 3：AI 与 Android 插件
- KeyVault、AiHttp（流式、取消、`urlCheck()` 拦公网明文）、白名单 `act()` / `TD_POLICY` / `schemaLines`。需要 Gradle 构建（Godot Android 插件），这时 targetSdk 才能改回 35。
- 真实 API Key 要向所有者申请，**不进代码、存档、报告、Git**。

### 阶段 4：旧档迁移与出正式包
- 手机上读 WebView 里的旧存档（localStorage 在 app 数据目录下的 LevelDB；思路：插件里开一个不可见 WebView 读出 JSON → 交给 `SaveData.parse`；已有 `LegacyReader.java` 可参考）。（❌ 2026-12-10 owner 决定旧档游戏数据可弃 → 迁移链已整体移除，此条作废）
- 改回正式包名 `com.fukong.xianmen`，versionCode ≥ 21，release 签名，覆盖安装 v6.9.6 后能读到存档。

## 四、环境上的坑（重要）
1. **沙箱实际只有 8 GB 内存、4 核 CPU**（cgroup 限制；`free` / `nproc` 看到的 188 GB / 48 核是宿主机）。Full LTO 链接会卡在内存上限，曾把沙箱连接服务挤崩，**不要再开 lto=full**；并行编译用 `-j6` 以内。Thin LTO 可能再省 1–3 MB，未试。
2. **磁盘只剩约 1.4 GB**（10 GB 根分区）。可清理：`~/godot/Godot_v4.7.2-stable_export_templates.tpz`（1.2 GB，模板已解压）、`~/godot/Godot_v4.7.2-stable_linux.x86_64.zip`、`~/godot-src/godot-4.7.2-stable.tar.xz`、`~/fukong-godot-probe`、`~/godot-src/.../bin/obj`。**删除前要征得所有者同意。**
3. **单次命令超过约 60 秒会超时**：导出、渲染、对照都用 `setsid nohup … &` 放后台，写日志，再轮询（`tools/*.sh` 都是这样写的）。
4. 通过连接器传带中文括号「（）」的 heredoc 会被外层 `/bin/sh` 当语法错误；改用 base64 传脚本。
5. Godot 不支持 `EXT_meshopt_compression`：新模型先跑 `NODE_PATH=~/art-assets/node_modules node tools/decompress_glb.cjs <源> <目标>`；导入后要打开 `vertex_color_use_as_albedo`（`Prefab.shared` 已处理）。
6. 精简模板关了 brotli：字体用 ttf，不要用 woff2。
7. 截图目录、build 目录有 `.gdignore`，不然会被打进 APK（v0.1.0 曾因此从 22.9 MB 涨到 27.4 MB）。
8. 软件渲染：`VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json xvfb-run … --rendering-driver vulkan --rendering-method mobile`；无头模式统计 draw call 恒为 0，必须走 Xvfb。软件渲染的画面（近景发糊）和帧率**不代表真机**。
9. Playwright 在 `~/pwenv`（`~/pwenv/bin/python`），Chromium 已装。对照时 three.js 建渲染对象会消耗 `Math.random`（UUID），`tools/sim_js.py` 已按调用栈分流，新增对照时保留这个处理。
10. JS 读档会把建筑等级重置为 1，`sim_js.py` 读档后补回等级，保证两边起点一致。
11. GDScript 4.7 对 `:=` 推断很严格：从 Dictionary 取值的变量要写明类型（`var c: float = …`）。

## 五、交付要求（每批都适用）
- 一次只做一个批次，结束时：Git 提交、写 `reports-<批次>.md`（改动、逐项测试结果、未验证项）、复制到 `~/mcp_out`。
- 逻辑批次必须和 three.js v6.9.6 逐 tick 对照通过；对不上要定位第一处差异，不能放宽误差了事。
- 出 APK 时：用 `tools/export.sh`，核对证书 SHA-256 = `2a32a3e3a5ab41828734fc05a9c786792b37cf1106b296a14304ea7e80138909`、包名、权限只有 INTERNET + VIBRATE、体积 ≤ 30 MB；不一致就停下来报告。
- 签名文件、密码、API Key 不进聊天、日志、截图、Git。
- 删除文件、覆盖签名、改存档格式、强推 Git 之前先征得所有者同意。
- 每份报告都写清楚：没在真机或模拟器上运行过。

## 六、需要所有者参与
1. 真机测试设备（样机启动、帧率、触控、近景发糊是否只是软件渲染问题）。
2. 清理磁盘的许可（见四-2）。
3. 阶段 3 的真实 API Key。
4. 音乐风格（任务 4-5，已暂停）。


## 2d 完整逻辑迁移验收（本次接续）

2d 不再停留于动作子集：WorldSystem / GameRuntime 已组合核心循环、事件、任务、战争、扩展日结、来访、剧本、远征及存档入口。最终原版对照 529 场景 / 3960 快照通过；运行时存档 15 项通过；既有 2c 全回归通过。详见 reports-2d-complete.md。主入口已运行真实逻辑，视觉场景仍属样机；2e 交互面板、新 APK、云端 AI 与真机验证未做，不能混同为本轮结果。


## 2e 原生交互验收

2e 接界面条目已接入：真实状态栏、独立建筑节点点选与管理、弟子、随机事件、灵光拾取，并接通世界玩法面板。UI 流程 54 项、屏幕点选 4 项通过；含玩家外交和宗门事件的原版对照 570 场景 / 4101 快照通过；既有 2d 与 2c 整套回归通过。见 reports-2e-complete.md 与 tools/regression_2e.py。软件渲染当前视角：12 建筑存档宗门 draw 13，32 建筑存档 draw 17，大地图 draw 12（不含 UI、非手机帧率）。阶段 3 AI/Android 插件、阶段 4 正式包迁移/真机，以及实时守山战斗重制不在本轮。


## 阶段 3a 基础组件接续

新增 AiPolicy、AiTransport、AiSse 与 Godot v2 Android 插件 FukongAI。原版策略对照 74 场景 / 134 检查，Godot 安全 32 项，KeyPolicy JVM 9 项，原生 HTTP JVM 9 项，Godot 实际 HTTPRequest 7 项通过；AAR release Gradle 构建通过。详情 reports-3a-foundation.md；复测 python3 tools/regression_3a.py。

阶段 3 尚未全部完成：现有 main/UI 没有启用云端调用；AI 设置、推演编排、NPC/史官、完整 schemaLines 提示词与宿主 Gradle 集成仍待接续。没有新 APK、真实 Key 调用、Android 插件实机加载或 Keystore 实机验收；不能把 AAR 构建通过等同于 Android 验收。3a 未改动存档或游戏规则基线。

用户已授权并执行清理两份已解压 Godot 安装压缩包与 Godot bin/obj 编译中间目录。原引擎与精简模板保留，当前可用空间约 2.3 GB。Gradle 8.11.1 已放在 ~/work/gradle-8.11.1；系统配置未改。

## 阶段3b：AI 控制器、AI 界面与 Gradle 插件集成（2026-12-10）

### 已交付（本仓库）
- `core/ai_controller.gd`：统一 AI 控制器：TD 调度/历史、NPC/聊天流程、史观、schema 与 provider 适配、安全文本上报、离线回退、取消与过期世界丢弃、注入整体作废、溢出钳制、解析重试与预算。
- `core/game_ui.gd`：14 页原生导航（新增 AI 页 `ai_page`、交谈页 `talk_page`，底部导航 5/7），`_on_ai_partial` 流式刷新。
- `core/ai_sse.gd`：OpenAI/Anthropic/Gemini 流式方言解析；坏 JSON 走非记录式解析（不刷引擎 ERROR）。
- `core/ai_transport.gd`、`core/game_runtime.gd`、`core/game_commands.gd`：桌面 HTTP、`ai_gen` 代际、`ai_deal` 提案时两笔上限。
- 测试：`tests/ai_controller_test.gd` **60/60 `AI_CONTROLLER_ALL_PASS`**（离线规则、mock 云、注入、取消、陈旧世界、史观、交易、排程）；`tests/ai_live_test.gd` 真实 API 冒烟（凭证仅环境变量，不落盘）。
- `tools/mock_llm.py`：仓库内 mock；`sse()` 改为 Content-Length 预分帧（Godot HTTPRequest 读不到连接关闭响应体）。

### Gradle 导出集成（桌面构建验证通过，未实机）
- `export_presets.cfg`：`use_gradle_build=true`、`compress_native_libraries=true`、`min_sdk="24"`、`target_sdk="35"`、`plugins/FukongAI=true`；probe 包名/arm64/仅 INTERNET+VIBRATE 不变。
- `android/build` 由模板 materialize（**不入库**，`.gitignore` 已排除）；`android/.build_version=4.7.2.stable`；`config.gradle`→compileSdk35/targetSdk35/buildTools35.0.0；wrapper 指向 GitHub v8.11.1+官方 SHA。
- `android/plugins/FukongAI.gdap` + `FukongAI-release.aar`（15KB）。
- godot-lib AAR 内 arm64 `.so` 替换为自定义小模板（与 `fukong_release.apk` SHA 一致），legacy 压缩打包。
- 构建产物 `build/fukong-godot-gradle.apk` = **23,332,342 B（≤30MB）**；zipalign + apksigner 正式证书 SHA256 `2a32a3e3…138909`；badging：`com.fukong.xianmen.probe` / minSdk24 / **targetSdk35** / compileSdk35 / 仅 INTERNET+VIBRATE / native `arm64-v8a`；dex 含 `com/fukong/xianmen/{FukongAI,AiHttp,KeyVault,KeyPolicy}`；manifest 含 `org.godotengine.plugin.v2.FukongAI`。
- **未实机验证**（无设备）；不宣称设备/运行时验收。

### 回归
- `REGRESSION_3A_ALL_PASS`、`REGRESSION_2E_ALL_PASS`（ui_integration 56/0，新增 AI/交谈2页）。

### 待办
- 真实 API 冒烟：megaseek/CF 对沙箱 IP 重置 TLS（会话早期 `/v1/models` 曾 200），解封后跑 `tests/ai_live_test.gd`（期望 `AI_LIVE_ALL_PASS`）。
- 阶段4：正式包名/签名迁移、旧 WebView 清理。

## 阶段4：旧档迁移与出正式包（2026-12-11）

- `LegacyReader.java`（插件内）：双源隐藏 WebView 读 6.x localStorage 的 `xianxia-*`（file:// 源 + appassets 源拦截吐同一 HTML），`FukongAI.legacyRead()` 单飞 + `legacy_read(json)` 信号；`assets/legacy.html` 随 AAR 进包。
- `core/legacy_import.gd` + `main.gd` 挂载：仅无 Godot 存档时导入、`SaveData.parse` 通过才落盘、标记文件至多一次；存档格式未改（6.9.6 已是 v4，直接兼容）；旧 localStorage 不删。
- 正式包：preset.0 = `com.fukong.xianmen` / 浮空仙门 / versionCode **21** / versionName 7.0.0（可调）；probe 保留为 preset.1「AndroidProbe」；`tools/export.sh` 新增硬断言（包名、versionCode≥21、targetSdk35、权限恰2项、正式证书、≤30MB）。
- `tools/export.sh` 端到端 **ASSERTS_OK + EXPORT_DONE**：23,345,016 B，证书 `2a32a3e3…138909`（= v6.9.6 同证书），v2+v3，dex 含 LegacyReader，APK 含 `assets/legacy.html`，pck 冒烟 0 错。
- 测试：`tests/legacy_import_test.gd` **16/16**；`REGRESSION_3A_ALL_PASS`、`REGRESSION_2E_ALL_PASS`。
  - ❌ **已整体移除（2026-12-10，owner 决定旧档游戏数据可弃）**：`assets/legacy.html`、`LegacyReader.java`、`FukongAI.legacyRead/legacy_read`、`core/legacy_import.gd`、`tests/legacy_import_test.gd`、`main.gd` 首启调用全部删除——新 APK 首启不再有隐藏 WebView，老玩家旧进度不再导入（旧 localStorage 留在原处、不读不删）。历史记录见 `reports-4-legacy-formal.md`。
- **未实机验证**：覆盖安装 → 隐藏 WebView 实读 localStorage 链路需真机；首启迁移最长等待 12s（正常 <1s）；旧偏好键（xianxia-style/vib/q）不迁移（新版本不读）。
- 真实 API 冒烟：所有者 2026-12-11 决定**不跑**（Cloudflare 对沙箱 IP 持续重置，watcher 已停、临时凭证已删；`tests/ai_live_test.gd` 留存，设备/网络具备时可自行运行）。

### 任务 4 批次计划（2026-12-11 所有者解除暂停，目标代码库 = Godot 版）
- **4a 离线结算与摘要**：离线推进宗门+九州（封顶 ≤3 天或按时长折算；事件只生成不结算；摘要必须与实际变化一致；全程规则判定不调云端）。含「离线收益不超封顶」的正确实现（Godot 版此前无离线结算，属新建）。
  - ✅ **DONE 2026-12-10**（commit 99bedaa）：`core/offline_settle.gd` 封顶3天、1离线小时=1游戏日、线上同款推进循环、摘要=前后快照差值、结算即落盘不重复；`load_game` 带回 savedAt；UI「你不在时」弹窗；测试15/15 `OFFLINE_SETTLE_ALL_PASS` + 3a/2e 回归全绿。旧档无 savedAt → 首进不结算（存档格式未变）。
- **4b 图鉴与宗门志**：建筑/弟子/法宝/事件图鉴；弟子图鉴含陨落与出走；宗门志按年份汇总编年史。成就已有 15 项（sect_sim.check_ach），补展示归档。
  - ✅ **DONE 2026-12-10**（commit 见本批 `4b:`）：`core/codex.gd` 数据层 + 典籍页渲染——建筑32种全量、弟子含陨落/出走（prof 留痕）、九州事件25+宗门5、宗门志按360日/年分组、15项成就原版中文名与 `_ach_tests` 键对齐；法宝栏诚实占位（原版亦无此系统）。测试170/170 `CODEX_TEST_ALL_PASS` + 3a/2e 回归全绿。存档格式零改动。
- **4c 多存档位与导出分享**：多槽位；导出走分享 Intent/MediaStore（插件方法，**不新增存储权限**），桌面走文件/剪贴板回退；真机项如实写「未验证」。
  - ✅ **DONE 2026-12-10**（commit 见本批 `4c:`）：3 槽独立文件（槽1=key 原样=主存档，格式零改动），存/读(走既有 import 确认流)/导出/删(槽1拒删)；分享=系统 ACTION_SEND + MediaStore 下载（**零存储权限**，新 MediaStoreWriter 隔离 API29），桌面降级剪贴板/FileDialog；`share_kit.gd`。测试24/24 `SLOT_TEST_ALL_PASS` + 3a(java_compile 含新文件)/2e 全绿。**分享与 MediaStore 未实机验证；APK 未重打包（随任务5）**。
- **4d 设置与错误日志**：设置页（音量、画质、振动、字体大小、色弱友好）+ 独立设置文件（不动存档格式）；本地错误日志 ring buffer + 一键复制。
  - ✅ **DONE 2026-12-10**（commit 见本批 `4d:`）：新「设置」页（PAGES+1，页内滚动无布局风险）——音量/画质(MSAA三档)/振动(Input.vibrate_handheld)/字体(22·26基准缩放)/色弱(高对比+蓝橙状态色)，全部落 `user://settings.json` 独立文件、钳制+损坏兜底；`error_log.gd` 环形200条，挂钩动作失败/HTTP失败/存档失败/导入失败，设置页一键复制。测试33/33 `SETTINGS_TEST_ALL_PASS` + 3a/2e(57标记) 全绿；**存档格式零改动（双断言锁死）**。振动与画质效果未实机验证；引擎stderr不进此日志（报告注明）。
- **4e 音频框架**：BGM/SFX 播放框架、静音、前后台切换；音乐风格未定 → 素材留空/合成占位，报告写明（交付书 4-5）。
  - ✅ **DONE 2026-12-10**（commit 见本批 `4e:`，任务4 收尾）：`audio_kit.gd` 单例——BGM/SFX 可选加载（素材缺失静默降级）、设置页静音开关(settings.json 新键 muted)+音量滑杆真实驱动增益(-80dB…0dB)、前后台 PAUSED/RESUMED+FOCUS 通知自动挂起/恢复（静音恢复保持无声）、成就解锁 sfx 挂点。**风格未定→零素材**（预期路径注释+试听按钮提示，许可事项为空）。测试26/26 `AUDIO_TEST_ALL_PASS` + 3a/2e 全绿；存档格式零改动。听感与真机未验证。
- 每批：提交 + `reports-4<x>.md` + mcp_out；涉及真机的项标「未验证」；存档格式不变（新槽位=新文件）。

## 2026-12-11 · 任务5 发布准备完成（commit `5:` 开头）
- build.sh（调 tools/export.sh 全断言）→ output/fukong-xianmen-v22.apk（22.31MB，versionCode 22/7.1.0，SHA ba926cb9…）
- tools/run_all_tests.sh：22 步失败即闭，RUN_ALL_TESTS_PASS
- tools/smoke_emulator.sh：脚本就绪；本机无 emulator/镜像/磁盘 → 未运行（NOT_RUN，如实）
- 截图：竖4+横1（+横屏地图备用），mcp_out/task5_*.png，已核验；draw 宗门13/17、地图12/12 ≤ v6.5基线×1.3
- **修真 bug**：AudioKit 启动挂 Window 遭 ERR_BUSY → 改挂 game_ui.root（ensure(parent)），复验全绿
- 5-3/5-4 不做；真机/模拟器冒烟/隐私政策开发者信息 待设备与所有者
- 更新（同日）：owner 决定不在本机模拟 → 模拟器环境已全部拆除（emulator 853M + API24 镜像 3.1G 删除，磁盘回 5.4G）；冒烟维持「未运行」，tools/smoke_emulator.sh 保留

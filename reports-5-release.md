# 任务5 · 发布准备 —— 交付报告

> 交付时间：2026-12-11（Asia/Shanghai）｜commit `5: 发布准备（任务书四-2）…`（见 git log 首行）
> 版本：**versionCode 22 / versionName 7.1.0**（v21→v22 递增 ✓）
> 状态：**构建与全量测试绿；模拟器冒烟未运行（如实）；真机未验证**

## 1. 5-1 Gradle / AGP 构建（保留 build.sh）✅

- 新增仓库根 **`build.sh`**：调用既有 `tools/export.sh`（Godot `--export-release Android` → Gradle/AGP 打包 → zipalign → apksigner 签名 → 断言链），成功后复制为 `output/fukong-xianmen-v<code>.apk`。
- `export.sh` 断言链全部通过：包名 `com.fukong.xianmen`、**versionCode≥21（本次22）**、targetSdk35、**恰好2权限**（INTERNET+VIBRATE）、证书 SHA-256 `2a32a3e3a5ab41828734fc05a9c786792b37cf1106b296a14304ea7e80138909` ✓、体积 ≤30MB → `ASSERTS_OK` + `EXPORT_DONE`。
- 环境加固：`build.sh`/`export.sh` 补 `ANDROID_HOME` 缺省值（非交互 shell 下 `.bashrc` 不导出导致首跑失败，已修复复验）。
- 签名材料仍只从交接包 `fukong-app/signing` 读取，**不进本仓库**。

**产物**：`output/fukong-xianmen-v22.apk`
- 大小 **23,387,472 B（22.31 MB ≤30MB）**；SHA-256 `ba926cb907ab3f1cd665d79f8bdc40747fd5cc66643d1c09d29efa9b8df7155a`
- badging：`versionCode='22' versionName='7.1.0' minSdk24 targetSdk35 arm64-v8a`
- pck 回放冒烟：`pckrun=0`、场景构建正常、**控制台无 SCRIPT ERROR**

## 2. `tools/run_all_tests.sh`（交付要求：全量通过、控制台无报错）✅

新增**失败即闭**脚本：任一步失败 → `RUN_ALL_TESTS_FAIL` + 非零退出；`ai_live_test` 按所有者决定不跑。覆盖 22 步：

| 组 | 步骤 |
|---|---|
| 导入 | headless `--import`，`SCRIPT ERROR=0` |
| 门禁 | regression_3a、regression_2e（2d/2c 链、UI 规则570/4101、集成57、pick4） |
| 任务4 | offline_settle / codex / slot / settings / audio |
| AI | ai_controller |
| 世界 | world_{daily,core,events,expedition,extended,missions,runtime,scripts,state,system,tourney,visits} ×12 |
| 渲染 | ui_render（xvfb + lavapipe，内置正确跑法；裸 headless 会因 `frame_post_draw` 永不触发而挂起） |

**结果**：`22×STEP_OK` → **`RUN_ALL_TESTS_PASS`**（日志 `build/run_all_tests_final.result`，任一步失败会中断计败）。

## 3. 5-5 模拟器冒烟（API 24 与 34/35）——脚本已备，**未运行** ⚠️

新增 **`tools/smoke_emulator.sh`**：缺镜像自动 `sdkmanager` 安装 → 建 AVD → 无窗口启动 → 等 boot → 安装 APK → 拉起进程 → logcat 抓 `FATAL/ANR` → 校验进程存活 → `SMOKE_API24_OK`/`SMOKE_API34_OK`/`SMOKE_ALL_PASS`；任何前置缺失打印 `NOT_RUN:原因` 并以退出码2 结束。

**执行情况（如实）**：
1. 首测本机无 emulator / 无镜像 / 磁盘仅1.9G → 脚本输出 `NOT_RUN`（exit2），**诚实失败路径验证通过**；
2. 曾按任务书尝试补齐环境：清理后临时安装 emulator（853M）+ API24 镜像（3.1G），KVM、网络均可用；
3. **所有者决定不在本机模拟（「删除模拟器，不用在这模拟了」）→ 环境已全部拆除**（emulator、系统镜像、AVD 残留、安装日志全删，磁盘释放至 5.4G）。

→ **模拟器冒烟 = 未运行**；脚本保留在仓库，具备条件的机器（磁盘≥7G + KVM）一条命令可跑。

## 4. 截图与 draw call ✅

**截图（竖屏4张 + 横屏1张，另备横屏地图1张）**，xvfb+软渲染实拍，已逐张核验（尺寸/方向/天空-地形像素分类 + 人工目视）：

| 文件 | 内容 |
|---|---|
| `task5_portrait_s2_full_sect.png` | 竖屏 · 宗门（全建筑32/弟子12） |
| `task5_portrait_s2_full_map.png` | 竖屏 · 大地图 |
| `task5_portrait_s1_v3_sect.png` | 竖屏 · 宗门（初始1大殿+4小建筑） |
| `task5_portrait_s1_v3_map.png` | 竖屏 · 大地图 |
| `task5_landscape_s2_full_sect.png` | **横屏 · 宗门** |
| `task5_landscape_s2_full_map.png` | 横屏 · 大地图（备用） |

（图中州名旁的「⚔」为 `map.gd:273` 的**战争状态标记**，非错误字符。）

**draw call**（`ui_render_test` 实测，3D 绘制不含 UI）：

| 场景 | 建筑/弟子 | 宗门 | 大地图 |
|---|---|---|---|
| s1_v3 | 12 / 6 | **13** | **12** |
| s2_full | 32 / 12 | **17** | **12** |

对照 three.js 版 v6.5 基线（宗门76–110、大地图38–46；reports-proto 记载，口径不同仅参考）：**全部 ≤ 基线×1.3**（宗门上限≈100–143、大地图≈49–60）✓。

## 5. 任务5 期间发现并修复的真 bug（重要）✅

**AudioKit 挂载被拒（ERR_BUSY）**：4e 的 `AudioKit.ensure(get_tree())` 在启动场景挂载期间向 Window `add_child`，被引擎拒绝（`Parent node is busy setting up children`）→ **真机上音频框架根本没挂上**（既有测试手动挂节点，未能覆盖）。
- 定位：二分复现（摘除 ensure → busy 错误消失）；根因 = 启动时 `root.add_child(场景)` 级联中 Window 忙。
- 修复：`ensure(parent: Node)` 改挂到 `game_ui.root`（与 top/sheet 同层，已证明安全）；`audio_test` 同步适配。
- 复验：启动 `busy=0`、`SCRIPT ERROR=0`、audio ALL_PASS、全量 `RUN_ALL_TESTS_PASS`。

## 6. 边界（如实）

- **模拟器冒烟未运行**（§3）；**真机未验证**（签名安装、45fps、分享/MediaStore、振动/MSAA、听感全部待设备）。
- 5-3、5-4 按任务书「三」不做。
- 开发者名称/邮箱（隐私政策用）仍待所有者提供（上架时需要）。
- 本批交付物：`output/fukong-xianmen-v22.apk`、`build.sh`、`tools/run_all_tests.sh`、`tools/smoke_emulator.sh`、`tests/shot_task5.gd`、本报告、6张截图（mcp_out）。

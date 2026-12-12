# 阶段 3a：AI 安全策略与 Android 原生通道基础

## 状态

**本批完成的是阶段 3 的基础组件，不是阶段 3 全部完成。**

2e 基线提交为 `cf234e1`。本批不改现有游戏入口、不打开任何自动云端调用、不改存档版本、不改正式包名／签名，也不生成正式 APK。

## 实现

### AI 策略边界

- 新增 `core/ai_policy.gd`，移植原版 `ai.js` 的 17 类 `TD_POLICY` 动作边界、每期总额 5 次、战争／领土／灾害／资源／事件分项配额。
- 涉及玩家的关系变化更小；不能代替玩家宣战、结盟、解盟、同意朝贡；资源不含灵丹；系统与链式事件不可由模型生成。
- 动作先过 AI 策略，再通过原有 `WorldSystem.act()` 的通用白名单、参数检查与当前局势检查。没有给模型开放任意函数调用、代码执行或直接写状态的路径。
- `schema_lines()` 从真实动作参数表生成描述；后续编排层仍需补齐完整原版提示词与专用上限说明。
- 模型输出不受信任；普通文字中的动作名称不会被执行。

### Android 插件

- 新增 `android_ai/`，Godot v2 插件 `FukongAI`，使用 Gradle 8.11.1、AGP 8.6.1、Android API 35 编译；库的 minSdk 24、targetSdk 35。
- 从已安装 Godot 4.7.2 官方 Android 源模板提取真实引擎 Java API 作为 `compileOnly` 依赖，没有使用伪造的引擎桩类。
- 沿用原版 `AiHttp.java`、`KeyVault.java`、`KeyPolicy.java`：Android Keystore AES-GCM、本地域名绑定、原生请求头 Key 替换、流式分段、按请求 ID 取消、超时、两路并发、响应大小上限、禁重定向、公网 HTTP 拦截。
- Godot 桥接只返回掩码状态，不提供读取原始 Key 的接口；请求错误不向上转发服务商错误体或底层异常详情。
- 产物 `FukongAI-release.aar` 约 15 KB。**这是库，不是 APK；库的 targetSdk 35 不代表现有宿主 APK 已改为 35。**

### Godot 侧

- `core/ai_transport.gd`：Android 原生 singleton 适配；桌面端 HTTPRequest 回退；取消与错误状态；主机绑定。
- 桌面 Key 仅存在内存，不写磁盘，明确返回非安全持久化状态。桌面请求缓冲完成后返回，**不声称桌面端已经实时流式显示**。
- `core/ai_sse.gd`：OpenAI SSE 的跨分段解析、usage 计数、DONE、JSON 代码块／think 包裹处理。当前不声称已覆盖 Anthropic/Gemini 流式方言。
- `android_ai/.gdignore` 防止开发用 Gradle 工程作为游戏资源被扫入包内；编译 API jar、SDK 路径、构建缓存不入 Git。

## 测试

| 项目 | 结果 | 边界 |
|---|---|---|
| 原版 AI 策略对照 | 74 场景／134 检查通过 | 提取原版 `ai.js` 策略，与 Godot 返回逐项比较，非真实模型测试 |
| Godot 安全／解析 | 32 项通过 | 地址、Key 掩码／清除、SSE 1/2/5/17/1000 字符切分、无效 JSON、危险动作／文字注入 |
| 原版 KeyPolicy JVM 单测 | 9/9 通过 | 域名绑定、禁止重定向 Key 目的地；不是 Android Keystore 实机测试 |
| 原生 HTTP JVM 测试 | 9/9 通过 | 实际本地 mock 请求、401、超时、取消、公网明文拦截、两路并发、流式分段与中途取消 |
| Godot HTTP 端到端 | 7 项通过 | 真实 HTTPRequest 访问本地 mock，验证正常响应、错误体屏蔽、域名不匹配、取消、超时、无 Key |
| 原生插件 Java 编译 | 通过 | 使用真实 Godot API 与 Android API 35 |
| AAR Gradle release 构建 | BUILD SUCCESSFUL | 25 个任务执行通过；尚未证明插件已在 Android 宿主加载 |

统一复测入口：

```sh
python3 tools/prepare_ai_android.py
python3 tools/regression_3a.py
cd android_ai && ./gradlew assembleRelease --no-daemon
```

既有完整回归 `python3 tools/regression_2e.py` 本次再次通过：`REGRESSION_2E_ALL_PASS`，包括 2d／2c 基线、570 场景／4101 快照、54 项界面流程与 4 项屏幕点选。本批统一门禁 `REGRESSION_3A_ALL_PASS`。最终编辑器导入无脚本错误，`git diff --check` 通过。具体汇总日志随增量包提供。

## 环境与凭证

经用户逐次授权，清理两份已经解压的 Godot 安装压缩包，以及 `godot-src/.../bin/obj` 编译中间对象。最终可用空间约 2.3 GB。已安装引擎、精简模板、SDK、原始交付目录、签名与 MCP 服务保持不动。

Gradle 服务域名初次下载被连接重置，改从官方 Gradle GitHub release 下载同版本，并验证官方 SHA-256：`f397b287023acdba1e9f6fc5ea72d22dd63669d59ed4a289a29b1a76eee151c6`。没有改系统网络或系统安全配置。

**未使用真实 API Key。** 所有请求测试只用原版 mock 服务和公开测试占位符。API Key、签名材料与密码不进入交付内容。

## 阶段 3 尚待完成

1. 游戏内 AI 设置、明确告知发送到玩家自选服务商、连接测试、保存／清除 Key 的界面。
2. 按原版接通天道推演编排、完整 `schemaLines` 提示、世界摘要、存档切换／旧请求结果防护、失败规则回退。
3. 原版 NPC 对话、意图到动作转换、记忆、史官及现有服务商兼容路径的迁移和对照测试。
4. AAR 注入宿主 Gradle 导出工程、宿主 targetSdk 35、权限与包体检查；不将本批库构建冒充 APK 验收。
5. Android 运行时 Keystore、重启后读取、插件信号／取消、后台恢复及设备行为验证。
6. 真实 API 联通与服务商行为验证，需要所有者另行提供凭证或在设备自行输入。

**未在真机或模拟器上运行过。没有完成阶段 4 的正式包覆盖升级／WebView 旧档迁移。**

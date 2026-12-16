# 浮空仙门 · 创作与测试工坊 1.0.0

在 `/home/ubuntu/projects/fukong-xianmen` 根目录、DSH 完全访问模式下输入 `/xmstudio`。本地安装的 `@local/xianmen-studio` 提供斜杠命令和 `xianmen_studio` 代理工具。运行时只写独立输出和临时目录，不替换游戏文件，不安装到设备。不要把此插件移到不受信任的项目运行。

## 快速使用

| 命令 | 用途 | 结果（相对本次目录） |
|---|---|---|
| `/xmstudio all` | 按下表顺序运行六项；有失败仍继续，通常 10–20 分钟 | `summary.txt` 和各项日志 |
| `/xmstudio sound 2026` | 原创循环配乐及祈天、确认、奖励等八款音效 | `sound/` 内 OGG、说明及校验数据 |
| `/xmstudio optimize 1024` | 统计模型与贴图，长边可选 512、1024、2048 | `optimize/candidates/` 和 `report.md`、`report.json` |
| `/xmstudio model` | 听澜仙亭 | `model/` 内 Blender 工程、GLB 主版和 LOD、预览及统计 |
| `/xmstudio disciple` | 云岫弟子 | `disciple/`，与仙亭相同的文件类型 |
| `/xmstudio art landscape 81145` | 本地文生图；风格另可选 `portrait`、`icon`、`tile` | `art/` 内 PNG、`recipe.json` 和推理日志 |
| `/xmstudio test` | Godot 导入及 43 项离线脚本 | `test/report.md` 和 `test/logs/` |

音频和绘图种子为 0–999999，省略时分别用 2026 和 81145。绘图可在种子后加简短英文主题（限 200 字符），例如 `/xmstudio art icon 82 glowing jade lotus`。主题替换预设的第一个短语，保留风格和构图提示。默认山水为 576×384，人物为 384×512，图标与贴图为 448×448。贴图开启循环填充，仍需手动检查拼接；概念图不是游戏截图。绘图提示词会写入本地配方和会话记录。

- `/xmstudio status`：查看当前阶段、已用时间和输出目录。一次只运行一个任务；同一配置下符合权限的会话可查最近结果。重载后从 `build/xm-studio-*/summary.txt` 找回最近完成或中止的记录，不代表当前代码已测试。
- `/xmstudio stop`：仅发起会话可中止。停用插件也会停止运行；已生成的文件保留，进行中的目录可能不完整。失败、已取消、未运行分别列出，并附单项重试命令。重试会新建目录。
- `all` 不会自动把新资产替换进游戏。`test` 运行的是到达该阶段时项目工作区的副本，不是此前生成的候选资源。检查退出码、完成标记和引擎错误；未通过时查看分项日志，已完成的其他产物仍可用。特效 v33 用固定 60 帧步长；不是实机性能测量。未覆盖网络、Android、外部 JS 对照或图形渲染测试。
- 在 Godot 中为 `Breeze-loop` 动画和背景配乐开启循环，配乐偏移为 0；短音效不循环。弟子为分件动画而非可重定向骨骼。贴图压缩可能有损，先看资源对应表，尤其核对法线、透明边缘和内嵌贴图。贴图估算不等于显存或 APK 节省量。

## 本地工具链与恢复

项目工具位于被 Git 忽略的 `build/`。清理该目录、迁移机器或换工作区时须重备依赖；安装插件本身不会下载模型。插件使用固定项目路径，工作区迁移也要更新 `index.js` 并重新部署。仅恢复缺失依赖，不覆盖已有安装。

- Linux x86-64，系统 `/usr/bin/python3` 3.12、NumPy 1.26.4、FFmpeg/ffprobe、libseccomp.so.2。贴图另需在空目录下运行 `python3 -m pip install --target build/xm-opt-tools --only-binary=:all: --no-deps Pillow==13.0.0 opencv-python-headless==4.11.0.86`。
- Blender 4.5.3 LTS 的本地安装及校验见 [MODEL.md](MODEL.md)。Godot 用 APK 工具链的 `build/xm-apk-tools/Godot_v4.7.2-stable_linux.x86_64`，不依赖系统默认引擎或 Android SDK。回归会禁用出站连接并隔离 HOME、XDG、临时目录及存档。
- AI：将 [stable-diffusion.cpp bb5af6a Linux CPU 版](https://github.com/leejet/stable-diffusion.cpp/releases/download/master-1247-bb5af6a/sd-master-bb5af6a-bin-Linux-Ubuntu-24.04-x86_64.zip) 解压至 `build/xm-art-tools/runtime/`，确保 `sd-cli` 可执行。压缩包 SHA-256：`4324c505189a32cffefe0317af798e6f03a172d2ae577b7bf573b9c1bde2d690`。
- 将 [Second State SD 1.5 Q4_0](https://huggingface.co/second-state/stable-diffusion-v1-5-GGUF) 的 `stable-diffusion-v1-5-pruned-emaonly-Q4_0.gguf` 存为 `build/xm-art-tools/sd15.gguf`，将 [LCM-LoRA](https://huggingface.co/latent-consistency/lcm-lora-sdv1-5) 的 `pytorch_lora_weights.safetensors` 存为 `build/xm-art-tools/lora/lcm.safetensors`。`art.py` 每次核对两份 SHA-256，使用 CPU 四步采样。权重不随工坊分发，使用时遵守相应模型许可（SD 1.5 为 CreativeML Open RAIL-M）。

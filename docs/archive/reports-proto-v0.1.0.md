# 浮空仙门 · Godot 样机 v0.1.0（阶段 1）报告

## 改动
- 新仓库 ~/fukong-godot（Godot 4.7.2，Mobile 渲染器），与 fukong-app 完全独立。
- 宗门场景（scenes/sect.gd）：浮岛 + 26 件布局物 + 环岛树木/石灯/仙鹤/云，全部用 core/composer.gd 按材质合批。
- 大地图（scenes/map.gd）：程序生成 110×110 低多边形地形（九州分区着色、边界山脊、河流），8 个势力首领与城池、70 棵树合批；24 支军队（120 人）和 24 面旗用 MultiMesh。
- 界面（core/hud.gd）：顶部状态栏 + 切换按钮（高 52px），霞鹜文楷子集字体（OFL）由 woff2 转 ttf（精简模板关了 brotli）。
- 镜头（core/orbit.gd）：宗门单指旋转、大地图单指平移，双指/滚轮缩放；横屏自动拉近。
- 模型：tools/decompress_glb.cjs 把 meshopt + 量化 GLB 还原为普通 GLB（Godot 不支持 EXT_meshopt_compression）。源素材未改动。

## 测试
| 项 | 结果 |
|---|---|
| 无头运行两场景（--stats） | 无 SCRIPT ERROR |
| 导出 pck 并 --main-pack 运行 | 0 错误 |
| 软件渲染统计（Xvfb + lavapipe，Mobile） | 宗门 draw 1 / 阴影 1，三角形 20,848；大地图 draw 4 / 阴影 4，三角形 73,092；竖横屏相同 |
| 场景构建耗时（沙箱 CPU） | 宗门约 35 ms，大地图约 170 ms |
| 截图 | 竖屏 2 张 + 横屏 2 张，已自查 |

draw call 数字和 three.js 版（宗门 76–110、大地图 38–46）口径不同，只作参考：Godot 这里统计的是 3D 绘制次数，不含 UI。

## APK
- build/fukong-godot-proto-signed.apk：22,862,443 B（≈21.8 MiB），SHA-256 86536973bcf721bbb08c87bc88249ae9a823a84a18b439a4a5a54eddb979bb79
- 证书 SHA-256 2a32a3e3…0138909（release），v2 + v3；包名 com.fukong.xianmen.probe；权限 INTERNET、VIBRATE；minSdk 24 / targetSdk 36；仅 arm64-v8a
- 体积构成：引擎 so 19.4 MB（压缩后）+ classes.dex 1.8 MB + 内容约 1.0 MB。

## 未验证 / 已知问题
- **未实机验证**：没有在真机或模拟器上运行过，帧率、触控、精简引擎库与官方 libc++ 的兼容都未确认。
- 大地图颜色偏淡、雾感重，网格台阶明显；灯光和雾要在真机上再调。
- 浮岛和建筑合并成一个网格后，单个建筑不能单独隐藏/点选，阶段 2 做交互时要改成「静态合批 + 可交互建筑单独节点」或按区块合批。
- targetSdk 36（不用 Gradle 改不了）；沙箱无声卡，ALSA 报错与游戏无关。
- 合批后三角形数没有减少（与 three.js 版一样），降面要靠简化模型。

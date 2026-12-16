# 浮空仙门 · 离线造型与导出

[model.py](<model.py>) 是独立入口；[blender_scene.py](<blender_scene.py>) 只在 Blender 内运行。两款模型从数学曲面、扫掠截面、旋转体和分色网格生成，未引用游戏文件、网络素材、外部贴图或字体。生成阶段不联网，不安装包，不需显示器、GPU 或 DSH。

## 从项目根目录运行

Linux x86-64，实测 `/usr/bin/python3` 3.12.3。已在项目本地安装下述官方二进制；**不需要重复下载**。给每次任务准备一个独立、绝对路径、已存在的可写空目录（目录自身不能是符号链接，文件系统需支持硬链接）。第二参数省略时就是 `pavilion`。

```sh
set -eu
p=$(mktemp -d "$PWD/build/xm-blender-pavilion-XXXXXXXX")
/usr/bin/python3 -I -u tools/dsh-xianmen-studio/model.py "$p"
d=$(mktemp -d "$PWD/build/xm-blender-disciple-XXXXXXXX")
/usr/bin/python3 -I -u tools/dsh-xianmen-studio/model.py "$d" disciple
printf '仙亭目录：%s\n弟子目录：%s\n' "$p" "$d"
```

进程成功返回 0，stdout 最后一行为相对文件名、三角面数及循环时长的中文摘要。参数错误、非空目录、版本校验失败、超时或导出不合格返回非零，诊断写到 stderr。Blender 用 `-b --factory-startup --disable-autoexec -t 2`，Cycles 使用 CPU 5 采样与降噪；把 HOME、XDG 和临时路径设到输出目录内的临时子目录，校验完成后用不覆盖目标的硬链接逐个发布，清理临时目录。Blender 单次超时 300 秒；小内存机器请按顺序执行。

## 实测样例与文件契约

| 设计 | 工程及预览 | 主版 GLB | 独立移动 LOD GLB | 统计与 SHA-256 |
| --- | --- | --- | --- | --- |
| 听澜仙亭 | [pavilion.blend](<../../build/xm-blender-pavilion/pavilion.blend>) · [pavilion.png](<../../build/xm-blender-pavilion/pavilion.png>) | [pavilion.glb](<../../build/xm-blender-pavilion/pavilion.glb>) · 66,236 三角面，5,289,456 B | [pavilion_lod.glb](<../../build/xm-blender-pavilion/pavilion_lod.glb>) · 6,452 三角面，511,672 B | [stats.json](<../../build/xm-blender-pavilion/stats.json>) |
| 云岫弟子 | [disciple.blend](<../../build/xm-blender-disciple/disciple.blend>) · [disciple.png](<../../build/xm-blender-disciple/disciple.png>) | [disciple.glb](<../../build/xm-blender-disciple/disciple.glb>) · 10,222 三角面，777,592 B | [disciple_lod.glb](<../../build/xm-blender-disciple/disciple_lod.glb>) · 2,998 三角面，239,572 B | [stats.json](<../../build/xm-blender-disciple/stats.json>) |

- 仙亭：六角双檐，曲线起翘、分瓦脊、卷草金边、榫梁、赤柱、石阶与莲纹台座。六盏灯笼、两侧双尾绸带随风摆动，中央悬珠金环起伏。
- 弟子：原创小比例道袍人物，发冠、玉簪、耳坠、交领、束带和宽袖。转头、抬袖托珠和长发摆动是分件刚体动作，不是可重定向的人形骨架。
- 预览 800×800，地面只为接影；工程含摄影机和三点布光，不把背景板写入工程或 GLB。两版 GLB 均为 glTF 2.0、Y 向上、内嵌几何及三种 PBR 材质，颜色在 `COLOR_0`，不需解码扩展。Blender 中用材质预览或渲染查看分色。
- 两版动画均为 `Breeze-loop`，24 fps、0–96 帧、4 秒；末帧复制起始姿态。导入端需开启循环播放。移动版用较低采样重建曲面并精简装饰与材质批次，而非只改文件名；主版与 LOD 分开加载或按距离切换。仙亭网格图元 27→13，弟子 14→11；非真机性能数据。
- 入口核查 GLB 文件头、内嵌缓冲、三角面、材质和顶点色、实际动画采样时长、首尾闭合与中途运动，并要求 LOD 面数小于主版且不超过 10,000，文件更小。统计文件记录本次四个产物的字节数、摘要和两版动画及网格信息。不同导出不承诺二进制完全一致。

本次还在独立 Blender 进程重开两个工程并回读四个 GLB，复核摘要、三角面、材质、顶点色、0/25/96 帧对象变换；仙亭 9 个、弟子 5 个对象具有运动，首尾一致。见本地[验收日志](<../../build/xm-blender-check/roundtrip.log>)及[仙亭 LOD 回读预览](<../../build/xm-blender-check/pavilion_lod.png>)、[弟子 LOD 回读预览](<../../build/xm-blender-check/disciple_lod.png>)。无参数、相对路径、非空目录、目录不存在、未知类型和多余参数均实测返回 1。以上 build 样例及日志是本地产物，清理构建目录后不会随源码恢复。

## 仅在缺失时安装

官方 Blender **4.5.3 LTS**，Linux x64，构建 `67807e1800cc`。[发行目录](https://download.blender.org/release/Blender4.5/) · [官方 SHA-256 列表](https://download.blender.org/release/Blender4.5/blender-4.5.3.sha256)。以下命令仅适用于尚未安装的空目标，从项目根目录运行；先核对压缩包再解包，不更改系统 PATH 或软件包。

```sh
set -eu
mkdir -p build/xm-blender
(
  cd build/xm-blender
  test ! -e blender-4.5.3-linux-x64
  curl --retry 2 -fsSLo blender-4.5.3-linux-x64.tar.xz \
    https://download.blender.org/release/Blender4.5/blender-4.5.3-linux-x64.tar.xz
  echo '975c58fcb244273838534bba771e64ad87739216b0f9b39a888531a49a72d845  blender-4.5.3-linux-x64.tar.xz' | sha256sum -c -
  tar -xf blender-4.5.3-linux-x64.tar.xz
  echo '5e15447670804c855fef6033ac9b8fd82696b762095becf0df79b1c2f8034397  blender-4.5.3-linux-x64/blender' | sha256sum -c -
  HOME="$PWD" TMPDIR="$PWD" blender-4.5.3-linux-x64/blender --version
)
```

实测压缩包 377,397,328 B，官方摘要匹配；启动器每次额外校验可执行文件的 SHA-256，固定使用该本地版本，不回退到系统 Blender。
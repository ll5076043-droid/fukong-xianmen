# 素材许可登记（assets-license）

登记时间：2026-12-11（v24 / 7.2.0）。许可信息来自各素材页面的 License 字段，下载日期同；OpenGameArt（OGA）页面上的作者栏即署名来源。
CC0 = 公共领域献出，可商用、无需署名；仍在游戏「设置 → 关于」页致谢（res://audio/CREDITS.txt）。

## 音频（v24 新增）
| 游戏内文件 | 来源页面 | 原文件 | 作者 | 许可 | 处理 |
|---|---|---|---|---|---|
| audio/bgm_sect.ogg（宗门 BGM） | https://opengameart.org/content/orient-peace-valley | orien1_0.ogg（sha256 前缀 9d1f12c3c7dc52cd） | Tozan（OGA 作者栏；zwonky 仅为评论者） | CC0 | loudnorm -20 LUFS、淡入 1.5s/淡出 3s、OGG q1 |
| audio/bgm_map.ogg（大地图/战争 BGM） | https://opengameart.org/content/asianoriental2 | asianoriental2_0.ogg（ad7a04dca194d467） | tozan | CC0 | 同上 |
| audio/sfx_click.ogg | https://opengameart.org/content/interface-sounds | Audio/click_001.ogg | Kenney | CC0 | 峰值 -4dB、单声道、OGG q3 |
| audio/sfx_ach.ogg | 同上 | confirmation_002.ogg | Kenney | CC0 | 同上 |
| audio/sfx_upgrade.ogg | 同上 | confirmation_001.ogg | Kenney | CC0 | 同上 |
| audio/sfx_event.ogg | 同上 | glass_001.ogg | Kenney | CC0 | 同上 |
| audio/sfx_breakthrough.ogg | 同上 | maximize_005.ogg | Kenney | CC0 | 同上 |
| audio/sfx_open.ogg | 同上 | open_001.ogg | Kenney | CC0 | 同上 |
| audio/sfx_error.ogg | 同上 | error_005.ogg | Kenney | CC0 | 同上 |
| audio/sfx_build.ogg | https://opengameart.org/content/50-rpg-sound-effects | OGG/chop.ogg | Kenney | CC0 | 同上 |
| audio/sfx_war.ogg | 同上 | OGG/knifeSlice.ogg | Kenney | CC0 | 同上 |
| audio/sfx_trade.ogg | 同上 | OGG/handleCoins.ogg | Kenney | CC0 | 同上 |

Kenney 包内 License.txt / license.txt 原文均为 CC0 1.0（Creative Commons Zero）。
说明：两首 BGM 是「东方/国风」风格的合成器与民乐采样曲，不是严格意义的古琴+竹笛录音；OGA 上未找到可直接使用的 CC0 古琴曲。如需更贴近「古琴竹笛」，需用户指定或提供素材。

## 既有素材（v22 已在包内，已补登记）
| 路径 | 来源 | 许可 |
|---|---|---|
| fonts/wenkai.ttf | 霞鹜文楷 LXGW WenKai v1.530 Medium（https://github.com/lxgw/LxgwWenKai/releases/tag/v1.530，源文件 sha256 f4b8a34d…）子集：游戏源码与数据用到的全部字符 + GB2312 一级 3755 字 + 标点，共 4068 字；由 tools/make_font_subset.py 生成。按 OFL 保留字体名条款，子集家族名改为「Fukong Kai」 | SIL OFL 1.1，全文 fonts/OFL.txt；可商用、可随游戏分发，不得单独作为字体出售 |
| models/*.glb | 项目原创素材（README.md 注明，来自 art-assets/LICENSE-ASSETS.md，该文件不在本包内） | 项目自有；原始许可文件缺失，未能二次核对 |
| icon.svg | 项目自制图标 | 项目自有 |

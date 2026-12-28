# 浮空仙门 · Godot 4.7.2 重制版

修仙宗门经营游戏的 Godot 重制版（安卓竖屏，侧载安装）。原 three.js 版在 `threejs-v6` 分支。

## 当前版本
- 最新版本号与改动见 `notes/rounds.md` 末尾；游戏内「新内容」弹窗读 `GameUI.WHATS_NEW`。
- APK 放在 `apk-godot` 分支，每版一个文件夹 `vXXX-<版本名>`（大于 95 MB 拆成 `.partNN`，附 `SHA256.txt`），对应 tag 的 Release 写更新说明。

## 玩法概览
- 宗门：浮空主峰与副峰上营造、弟子执役修炼突破、炼丹炼器、守山之战、秘境远征、拓岛升阶。
- 九州：八大势力外交与战争、占州治理、凡人四方势力与江湖人物（两界互通）、供奉、州仙宫。
- 飞升之后：九重仙阶、域外魔劫三型（天魔 / 心魔 / 妖兽）、飞升弟子下界开分宗、仙阶深渊九层与遗宝、炼制法宝，终局「飞升天门」。
- 云端 AI（可选，自备密钥）：天道、史官、人物对话；离线时按本地规则照常运行。

## 目录
- `core/` 规则与场景脚本，`scenes/` 场景入口，`data/` 数据表，`models/`、`art/` 素材（来源与许可见 `models/CREDITS.txt`）。
- `tests/` 测试与截图脚本，`tools/run_all_tests.sh` 全量测试，`tools/export.sh` 导出 APK。
- `notes/rounds.md` 每版记录，`docs/` 设计文档；旧的报告与交接书在 `docs/archive/`。

## 构建
1. Godot 4.7.2 与安卓导出模板；签名文件放在仓库外，不入 Git。
2. 改 `export_presets.cfg` 的版本号与版本名，更新 `GameUI.WHATS_NEW`。
3. `bash tools/run_all_tests.sh` 全部通过后，`bash tools/export.sh` 生成 `build/fukong-godot-proto-signed.apk`。

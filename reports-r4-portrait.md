# reports-r4：人物近景精修与移动端分级（2026-12-16）

## 范围

接续第四轮人物近景任务：男女弟子脸部、发型、道袍和发饰精修；保持 65 骨骼、现有动作库与移动端 LOD 兼容；以同机位隔离预览、实装场景检查和回归测试验收。

## 已完成

- `tools/chars/finish_chars.gd`：离线修饰工具继续保留在角色烘焙链；加入独立鞋面拆分、领口贴颈、裙摆统一骨盆绑定、袖根收束、眉毛细修、男女发饰与材质写入。
- `tools/chars/build_chars.gd`：角色构建完成后调用离线修饰工具；手机启动时不构建几何。
- `models/chars/disciple_m.scn`、`models/chars/disciple_f.scn`：已替换为隔离环境验证过的烘焙结果；两者均为 65 骨、含 `Shoes`、`Robe`、`Hair`，各自单表面角色网格完整。
- `models/chars/mat_hair.tres`、`mat_skin_*.tres`、`models/chars/mat_locks.tres` 与 `robe.gdshader`：改善发丝、皮肤、发饰、领口、滚边、腰封和裙摆材质。
- `core/disciple_anim.gd`：近景/中景/远景骨骼采样与动作恢复规则保持；打坐时隐藏鞋面，起身恢复；远景使用真人比例剪影。
- `tests/v27_font_test.gd`：字体门禁改为只统计运行时源文本，跳过 GDScript 注释但保留字符串；避免设备名与注释汉字造成误报。
- `tools/run_all_tests.sh`、`tools/regression_native.py`：支持 `GODOT_EXE` 或 PATH 中的 Godot，避免固定不存在的 `$HOME/godot/godot` 路径。

## 验证证据

- Godot 4.5.1 本地：`tests/r3_chars_test.gd` → `R3: 46 checks, 0 fails`、`R3_CHARS_ALL_PASS`。
- Godot 4.5.1 本地：`tests/mobile_lod_test.gd` → `bone samples: 60 / 30 / 0`、`MOBILE_LOD_ALL_PASS`。
- Godot 4.5.1 本地：`tests/v27_font_test.gd` → `V27_FONT_SUMMARY 14 / 14`、`V27_FONT_ALL_PASS`。
- Godot 4.7.2 隔离离线回归：`build/xm-studio-RV8p80/test/report.md` → 含导入 44 项通过、0 项失败；包括 R3、移动端 LOD、字体门禁和 v23–v40 回归。
- 隔离角色结构检查：男女场景各 65 骨、`Shoes=true`、`Robe`/`Hair` 均有效。
- 隔离渲染：已使用同机位生成男女角色的正面、侧面、近景和动作序列；当前实装截图位于临时目录 `/tmp/xm-r4-current-DJ7lZf/`，其中 `currentfront.png`、`currentclose.png`、`currentside.png` 已人工检查。软件 OpenGL 渲染仅作同环境对照，不代表真机帧率。

## 未完成 / 未验证

- 未在真机或模拟器上验证外观、触控、帧率、GPU 纹理压缩和音频听感；本机无 `/dev/kvm`，模拟器冒烟仍不能运行。
- 旧交接书中的任务 6（真机验收）和任务 10（正式 AAB/Play App Signing、开发者信息定稿）仍需所有者设备、签名材料和开发者名称/邮箱；本批没有接触任何正式签名或 API Key。
- 退出时的 Godot `ObjectDB` / `resources still in use` 清理期诊断仍存在于部分旧测试；不影响本批通过标记，但应另立资源生命周期任务处理。
- 本批未提交 Git：工作区原本存在其他会话的共享源码改动，避免把未审阅改动混入第四轮提交；需在工作区冻结后按任务书单独分批提交。

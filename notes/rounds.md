# Plan B rounds log (Godot 4.7.2)

| ver | vc / name | branch / commit | what |
|---|---|---|---|
| v41 | 8.8.0 | r0-forward | R0 render/smooth: HDRI sky, SkyLook |
| v42 | 8.9.0 | r0-forward | R1 interaction: core/orbit.gd (goal smoothing, inertia, twist, focus_at, follow), core/sect_interact.gd (taps, long-press move, double-tap, ghost, menu, undo 12s) |
| v43 | 8.10.0 | r2-terrain a6b4fbf | R2a terrain.gdshader (ambientCG), path mask, core/flora.gd trees, Poly Haven flora |
| v44 | 8.11.0 | 8b00e53 | R2b-1 core/arch.gdshader (DetailMat.arch) textured procedural buildings |
| v45 | 8.12.0 | 5e66489 | R2b-2 core/glb_kit.gd: arena (zhuoyi0904), corridor (shineSUU) CC-BY GLBs; models/CREDITS.txt in settings |
| v46 | 8.13.0 | r3-chars 872b782 | R3 Quaternius UBC chars + UAL anims baked by tools/chars/build_chars.gd → models/chars; DiscipleAnim.use_chars |
| v47 | 8.14.0 | r4-defense 86a295e | R4 SectDefense + wolf.glb; diag logger |
| v48–v50 | 8.14.1–8.14.3 | | device grey-screen diagnosis |
| v51 | 8.14.4 | | ROOT CAUSE: deprecated Image.create absent on Android template → Image.create_empty. Never use deprecated APIs |
| v52 | 8.15.0 | r6-ui 0649ba3 | R6a UI frames/icons/thumbs (game-icons.net CC BY 3.0) |
| v53 | 8.16.0 | 6de7783 | R6b overview StatGrid, KindGrid, portraits |
| v54 | 8.17.0 | 1529e6a | R5a orb combo, crystal, auto layout, rune, aurora, guide page |
| v55 | 8.18.0 | 8f76469 | R5b PostFx shockwave + styles, shake, fireflies, lanterns, WhatsNew card |
| v56 | 8.18.1 | 7337518 | stutter fixes (owner: worse) |
| v57 | 8.18.2 | 43027f4 | reverted v56 render changes, kept warmup + Prof |
| v58 | 8.19.0 | 65d27b1 | R6c cloud headings, cards on all pages, GameUI.plain() |
| v59 | 8.20.0 | 23467b6 | 祈天, 重置存档, AI/talk cards |
| v60 | 8.21.0 | r7-beasts 738e9bd | 灵兽园 ArchGen _k_beast + SectPets animated 瑞兽 (Quaternius Stag CC0 → models/beasts/qilin.glb, core/qilin.gdshader), meditation tuck_feet, sword drop tip-down + trail + stick, frame_boss camera; tests/v60_beast_test.gd, v60_shots.gd |

Known open: robe self-shadow speckles, beast.gdshader untested on device, owner device fps data still owed.

## v61 vc61 8.22.0 (2026-12-15, commit c7a06a8, tag v61-8.22.0)
- 宗门长老（对照旧版 v6.9.4）：core/sect_elders.gd。大殿/传功殿/执法堂各一位，disciple_m 换长老袍色 + 银发 + 程序长须（BoneAttachment 头骨），Idle_FoldArms_Loop；弟子突破最近长老 Spell_Simple_Shoot→Idle_Loop 3 秒，境界≥4 全体。门前被挡换侧面/背面站。
- tests/v61_elders_test.gd (V61_ELDERS_ALL_PASS)，tests/v61_shots.gd。RUN_ALL_TESTS_PASS。APK 116,155,300 B。release id 482748403。apk-godot 733d1e7。

## v62 vc62 8.23.0 (2026-12-15, tag v62-8.23.0)
- 大地图八方首领：core/map_leaders.gd 替换 leader_*.glb 纯色低模雕像。骨架人物 30 m 巨像，TINTS[f+1] 道袍，Spell_Simple_Idle_Loop，面朝中央；站在势力第一块领地（REGION_AT 反查），覆灭/无地撤下。女：玄女宫、青丘；须：天剑、大周、散修（SectElders.add_beard）。
- tests/v62_leaders_test.gd (V62_LEADERS_ALL_PASS)，tests/v62_shots.gd。全套跑过一次仅 v27 字体失败（骼），改词后重跑相关测试通过。APK 116,159,547 B。
- 注意：map.gd NAMES 表与 defs FAC 顺序不一致（旧问题，未改）。

## v63 vc63 8.24.0 (2026-12-15, tag v63-8.24.0)
- 点弟子看详情：core/sect_interact.gd 跟随条升级为弟子卡（半身像、身份·境界·状态、修为条、悟性根骨性情志向、晋升/门人录/停止），0.5 s 刷新，位置 vs.y*0.3 避开目标栏。
- tests/v63_card_test.gd (V63_CARD_ALL_PASS)，tests/v63_shots.gd。RUN_ALL_TESTS_PASS。APK 116,163,643 B。
- 晋升按钮在测试存档里无可晋升弟子，按下流程未实测。

## v64 vc64 8.25.0 (2026-12-16, tag v64-8.25.0)
- 一统九州（复盘 B 方案，主人选定）：WorldExtended 治理上限 GOV_CAP 按宗门阶位 [1,3,5,7,9]；他派都城战局需 10（普通 6），攻都城守军 pow*0.8；同一州攻城间隔 0.5 九州日（存 W.x.scd）；占领不了显示原因 occupy_block。成就/目标 u3 三州归一、u6 六州归心、u9 一统九州（GOAL_ORDER 末尾 u9，点目标开九州页）；九州页顶部一统进度卡；占满弹结局「继续经营」，S.unified 存档。
- 对拍 three.js 的测试脚本设 WorldExtended.JS_COMPAT = true 回到旧规则。
- 机器人 WAR=1 UPG=1：2 阶 12 分钟拿 3 州，3 阶 43 分钟 5 州，4 阶 121 分钟 7 州，5 阶 171 分钟、174 分钟一统。阶位卡节奏，打仗本身不难（我方战力远超）。
- tests/v64_unify_test.gd (V64_UNIFY_ALL_PASS)，tests/v64_shots.gd。RUN_ALL_TESTS_PASS。APK 116,167,739 B。

## v65 vc65 8.25.1 群雄合纵（2026-12-16）
- 节奏 A：WorldExtended.coalition() = 0.2×(我方州数-2)，封顶 1.4；与我方交战的势力在攻城和战事日结（war_power）中加 coalition×我方战力。占到六州一次性「群雄合纵」：余下势力实力 ×1.3、好感 -20（W.x.coal）。JS_COMPAT 下全部关闭。
- 攻城按钮显示胜算，世界页一统卡显示合纵加成。
- 机器人 8h：3 州 25 分、5 州 46 分、7 州 126 分、9 州 183 分（v64 为 174 分）。打 6~7 州每州约 2~3 分钟，第 9 州约 9 分钟。主要门槛仍是宗门阶位（治理上限）。

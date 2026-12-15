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

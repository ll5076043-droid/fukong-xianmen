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

## R5 合入 + 御剑落地（2026-12-16，分支 r8-landing，未出 APK）
- 合入并行 R5 快照（基于 v59 工作树，提交 e606be6）：地面入岗起停、灵田播种/浇水/采收轮作、4.7.2 骨架路径补缺、远中近 LOD 60/30/0、AI 网络配置等。冲突两处：scenes/sect.gd（两边都保留），core/disciple_anim.gd（用 R5 的 _write_char，保留 v60 打坐收脚 tuck_feet，并让它同时收独立鞋面）。
- 御剑落地：飞行末端悬停在工位上方 LAND_H=0.45、水平速度归零；高度弧改 sin²（起落垂直速度为 0）；水平进度比高度晚起早停，起飞先拔高、落点上方先停再降。新状态 land（LAND_T 0.75 s）：前 60% 缓降并收前倾、边降边旋身向工位，接地放一圈灵光；之后收势 Idle_Loop、飞剑缩小收回；再进 settle（≥0.20 s、<8°）后开工。
- tests/r8_landing_test.gd（R8_LANDING_ALL_PASS）：真实宗门搬迁灵田触发两条路线（远飞 35.5、受阻短程 9.7），检查顺序 fly→land→settle→arrive、无高度跳变、无滑步回弹、软着陆、不低空穿建筑、落点不在他建筑、剑在降落中显示且开工前收回、片段顺序、站定时长、首帧面向、落地途中远景往返不错片段；同 bid 小挪仍步行。拍图 shots/r8-landing-20261216-godot472/（Xvfb + llvmpipe GL Compatibility，固定 60 Hz 模拟步长）。
- 观察：飞剑模型按旧简模 SCALE 1.3，配真人比例角色显得很长，未改，待主人定。

## v66 vc66 8.26.0 (2026-12-16) — R5 合并 + 御剑落地 + 闲置/转身
- R5 快照合入 v65（branch r8-landing → main）；land 模式（LAND_H/LAND_T/LAND_TOUCH）；SWORD_CHAR_K 0.5 飞剑按真人比例。
- _turn_step 限速 TURN_RATE 4 rad/s，>20° 原地踏步（Walk 0.7x），<6° 收；闲置 IDLE_SET 换姿势、40% 四顾。tests/r9_idle_test.gd R9_IDLE_ALL_PASS；r5_life/r8 settle 允许转身踏步。
- FukongAI AAR 按 R5 manifest 重编（usesCleartextTraffic=false），否则 export 网络策略检查失败。RUN_ALL_TESTS_PASS 65 步。tag v66-8.26.0，apk-godot 2409e5a。未实机验证。
- 下一项：小跑、台阶脚底接地、打坐过渡、行礼社交、炼丹采药、发丝衣摆、多人错峰。Crouch_Idle_Loop 在截图里看不出明显下蹲。

## v67 vc67 8.27.0 (2026-12-16) R5 小跑 + 脚底接地
- 走路按 Walk_Loop 实测步幅配速：WALK_SPEED 1.7→1.05，speed_scale = v/WALK_NATIVE(0.71)；以前约 2 倍打滑。
- 小跑：地面路程 > JOG_DIST 5 且非长老，巡航 JOG_SPEED 3.2，Jog_Fwd_Loop scale = v/JOG_NATIVE(4.0)，JOG_ON 1.6/JOG_OFF 1.35 滞回，起步走→跑→收回走。小跑后踢腿会把鞋甩出袍摆：小跑时 tuck_feet + 隐藏鞋。
- 脚底接地：core/foot_ground.gd（FootGround 读动画脚位、按 sect.ground 算偏移，下坡压胯，MAX_OFF 0.22 超出视为岛沿不修）+ 引擎 TwoBoneIK3D（LegIK）+ core/foot_ground_post.gd（还原脚掌朝向）。只近景 LOD、站/走/落地后开启；盘腿/跪/蹲/播种/采收/小跑关。
- 修饰器结果只在 skeleton_updated 时可读（之后骨架还原动画姿势），测试在信号里取脚位。
- tests/r10_gait_test.gd R10_GAIT_ALL_PASS（台阶单测 +0.120/-0.119，走→跑→走，支撑脚中位滑动 0.245），v34_anim/mobile_lod 阈值随新配速更新。shots ~/mcp_out/r10/{gait,step}。
- 已知：走路时后脚鞋面仍会露出袍摆（袍子蒙皮跟腿不够，v66 前就有），留给“发丝衣摆”轮修袍摆权重。宗门地面大多平，接地效果主要在坡和台阶边。
- tag v67-8.27.0, apk-godot v67-8.27.0/, sha256 85ca3eda…aab0a, 115,586,629 bytes。未实机验证。

## v68 vc68 8.28.0 (2026-12-17) R5 打坐过渡
- core/disciple_anim.gd: 入坐 = 对正朝向时站定(Idle) → Crouch_Idle_Loop(SIT_CROUCH 0.55s, blend 0.35) → Meditate_Loop(blend 0.5)。sit_t 只在 arrive+meditates()+非战斗+不转身时累加。
- 起身: _go() 遇到已坐下的弟子先进 mode "rise"(RISE_T 0.95s: Crouch 0.45s → Idle)，原地不动，完后按最新 rise_to 出发；起身中再换目标只更新 rise_to。
- tests/r11_sit_test.gd R11_SIT_ALL_PASS（搬走打坐建筑触发：坐>蹲>站>赶路>站定>蹲>坐，起身不位移，赶路不坐姿）。全套 RUN_ALL_TESTS_PASS。
- APK 115,590,725 B sha256 759732de…1853；apk-godot v68-8.28.0/。未实机验证。下一项 R5：行礼/社交。

## v69 vc69 8.29.0 (2026-12-17) R5 行礼/社交
- 素材库无行礼片段：tools/bake_bow.gd 以 Idle_Loop 为底，解析两骨 IK 合手于胸前 + 腰背前躬，烘焙 models/chars/anim_bow.res（Bow 2.2s 不循环），char_assets() 并入 _char_lib。预览 tests/r12_bow_shots.gd。
- disciple_anim: _social_scan 每 0.5s：闲着(idle/arrive/rank<2/冷却过)的弟子，ELDER_R 3.2 内有长老→转向长老行礼；两人相距 SOC_R 2.4→相对转身、Bow、交谈 3–7s（一人 Idle_Talking，一人 FoldArms/Yes），结束冷却 SOC_COOL 25–50s 后散开；被派差事/对方离开/开战即作罢。
- tests/r12_social_test.gd R12_SOCIAL_ALL_PASS（拆修炼位/产业让 7 人闲下：3 对行礼、1 次向长老行礼）。r3_chars 豁免 Bow 循环检查。全套 RUN_ALL_TESTS_PASS。
- APK 115,619,475 B sha256 95cbdcec…e4c8；apk-godot v69-8.29.0/。未实机验证。下一项 R5：炼丹采药。

## v70 vc70 8.30.0 (2026-12-17) R5 炼丹采药
- 炼丹房：ALCH_CYCLE 抓药 PickUp_Table 1.6 → 投药 Interact 2.0 → 催火 Spell_Simple_Idle_Loop 4.2 → 看火 Crouch_Idle_Loop 2.9；两位丹师按工位错开半轮；丹师面朝门前大鼎 furnace_mouth()（ArchGen._k_alchemy 鼎位）；催火鼎口火星、投药青烟（仅近景，_emit 新增 size）。
- 灵田：收完一茬 _start_carry 抱药 Walk_Carry_Loop 走到田边 CARRY_D 1.4 放下（PickUp_Table）再空手走回（carry_t，先转身再迈步），挡路则跳过。
- tests/r13_alchemy_test.gd；r5_life 加搬运检查；r9_idle/v34_anim 对搬运放宽。未实机验证。

## v71 vc71 8.31.0 (2026-12-17) — R5 发丝衣摆
- core/cloth_sway.gd ClothSway：每角色弹簧阻尼（K 46, C 8.5），输入根节点局部速度/加速度/转向；VEL_DRAG 0.05 速度后飘、ACC_GAIN 0.022 起停滞后回弹、TURN_GAIN 外甩，MAX_OFF 0.22。写 Robe/Hair 实例参数 sway。只在近景；进出近景 reset。
- robe.gdshader：sway×skirt² 位移 + 下摆略抬；mat_locks：发尾按高度加权摆动。
- 后脚鞋：mat_shoe 改 ShaderMaterial，ClothSway.feet 按 ball 骨前后差（BALL_GAP 0.3，或抬脚 LIFT_Y 0.15 且落后 LIFT_GAP 0.1）把袍后那只鞋整只丢片元；站姿一前一后时也隐后脚。近景+中景。
- tests/r14_cloth_test.gd R14_CLOTH_ALL_PASS；截图台 tests/r14_cloth_shots.gd（CLIP/VIEW/G/N/MOVE/PROFILE=stop/NOCLOTH）。
- 全套测试通过。未实机验证。下一项 R5：多人错峰。

## v72 vc72 8.32.0 (2026-12-17) R5 多人错峰 — R5 全部完成
- core/disciple_anim.gd：sync 里一批（≥STAGGER_BATCH 3）老面孔同时换岗时进 _depart 排队：go_to/go_plan/go_wait，按种子 stagger_of 0.15–1.92 s（长老 +0.45，上限 STAGGER_MAX 2.4），等待期间保持旧差事，动身才换 act/plan；单人改派、新进场、开打立即走；_go 清排队。
- pace_of：每人步速 ±PACE_SPREAD 0.1（长老 ×0.93），动画 speed_scale 跟实际速度走，不打滑。
- _lanes：行人 LANE_R 1.5 内互相让侧道（迎面都靠右），偏移 ≤LANE_MAX 0.38，sin 包络两端归零，到达清除。
- 片段起始相位改为 种子+片段名 散列。
- tests/r15_crowd_test.gd（R15_CROWD_ALL_PASS）；r5_life 加 settle_departures；v34 job_replan 认 go_plan。全套 RUN_ALL_TESTS_PASS。
- commit 68a446a(+uid 454c764)，tag v72-8.32.0，apk-godot 4db9a0d v72-8.32.0/（3 段）。APK sha256 e02da382…f694。未实机验证。

## v73 vc73 8.33.0 (2026-12-18) owner screenshot fixes
- Bottom bar floated at 1280 on 20:9 phones: GameUI.design_size()/canvas_for() now return the expand canvas (720×1600 on 1080×2400); GameHud.layout uses it (base size when window orientation mismatches).
- Weather: WX_EVERY 150 s (JS_COMPAT keeps 45; sim_gd.gd sets JS_COMPAT); SkyLook wx_fade WX_FADE 10 s (overcast/dim no longer jump).
- Birds: SectScenery spawns skinned white-stork ×3 + great-egret ×2 (vinish.dev CC BY 4.0, models/birds/), Fly/Glide alternate (FLAP 3.2 / GLIDE 4.5, climb = Fly), bank into turn, low quality shows 3. Old crane MultiMesh hidden fallback.
- Day length (90 s/day) NOT changed: S["day"] drives daily limits/bells/commerce/AI → balance; asked owner.
- tests/r16_sky_ui_test.gd, shots tests/r16_shots.gd. Commit 59166c0, tag v73-8.33.0, apk-godot e60afa7. sha256 35ec65af…

## v74 (8.34.0, vc74, 2026-12-18) — owner: 树、灵气建模太差，天气渲染与光影不好
- Trees: tevy.dev CC0 real trees (cherry-blossom; european-beech, plane-tree, sugar-maple) in models/trees/*_lod0/1.glb. Flora.real_tree merges GLB parts into one ArrayMesh (height TREE_H 4.4/6.0, base at origin), REAL_LEAF_SHADER (wind sway from COLOR, normal map, backlight, lift). lod0 for building trees, lod1 for SectProps MultiMesh. proc_tree_mesh kept as fallback.
- 灵气: core/orb_look.gd OrbLook (fresnel flow core, swirl billboard halo, orbiting CPU motes; low quality drops motes). sect.gd _sync_orbs uses it.
- Weather: SectFx near camera-following rain streaks (RAIN_SHADER velocity-aligned, wind slant) + far rain sheet; soft snow flakes with sway near/far; storm lightning (flash_curve double pulse DirectionalLight + jagged bolt ribbon). SkyLook: rain/mist fog pulls in (fog_depth 170→38 / 900→300), cooler fog, ambient -28%, storm exposure -16%.
- Clear-day lighting unchanged (asked owner which part bothers).
- tests/r17_scene_test.gd (R17_SCENE_ALL_PASS); r2_terrain/v36_props tree asserts updated. Shots tests/r17_shots.gd (WX=rain|snow|storm). Font lacks 榉 → 水青冈.
- commit 3b6f4e8, tag v74-8.34.0, apk-godot 0a78526 v74-8.34.0/ (4 parts), 153,739,893 B, sha256 519bb751…. 未实机验证.

## v75 vc75 8.35.0 (2026-12-18, tag v75-8.35.0, apk-godot v75-8.35.0/ 4 parts, sha 187dffc7…)
- Owner approved option A (6-min day). core/day_clock.gd DayClock: sim still 90 s/sim-day (all rules, oracle parity); visible day = K=4 sim days (K=1 when JS_COMPAT). Sky day_frac, HUD clock, day stamps (vd), durations (dur / dur_cn / fix_text on world event body+options), NPC per-day caps ×K (AiController.lim, per_day), AI call stats keyed on visible day, Codex years by visible day, tourney/script "next" now shown as time left (_left).
- Clear-day light: ambient −16% + sky-blue tint, sun cap +0.35, warmer sun colour, shadow_opacity 0.92 (0.65 storm), shadow_blur 1.4/2.0.
- Tests: tests/r18_day_test.gd R18_DAY_ALL_PASS; codex/ai_controller/v27_hud updated; full suite pass (ui_render run alone GL pass).

## v76 vc76 8.36.0 (2026-12-18, tag v76-8.36.0, apk-godot v76-8.36.0/)
- Owner approved: factions on visible sky-islands, bigger/more islands, characters travel. core/world_isles.gd WorldIsles (8 region isles at 215–300 m by REG direction, home-faction camp style buildings, owner banners/labels re-sync each 1 s), core/isle_traffic.gd IsleTraffic (pool 10 sword flyers + trail; missions out/back, x_visit in/out, envoys by relation, war trios).
- SectSim.load_data grows peaks (GROW_R main 3 / others 2, gap 6, trims spikes + off-ground corners via IslandGen.ground_at); JS_COMPAT keeps 516 tiles. 929 tiles.
- SectScenery isles 10→22 (two rings). Orbit far 900.
- Fix: SectElders/MapLeaders used raw scn instantiate → no skinning on 4.7 (bind pose); now DiscipleAnim.instantiate_character.
- Tests: tests/r19_world_test.gd; fragile layout tests updated (r13 LOD refresh, mobile_lod ramp, v26 ISLE_N, v34 ratio, r15 reached). Shots tests/r19_shots.gd.

## v77 vc77 8.37.0 (2026-12-19, tag v77-8.37.0, apk-godot v77-8.37.0/)
- Owner approved continent + said buildings/models crude and monotonous. core/mainland.gd Mainland: 2600 m baked terrain (tools/bake_mainland.gd → models/mainland/land.res + forest.res meta xf; rebake after changing height/_plan), rivers, water plane, 1400 far pines (ArchGen "mainland_tree", ~126 tris), 8 cities at CITY_R 300 (g_palace, g_tower corners/front, g_paifang, house ring, ArchGen walls), owner flags. SkyLook sea shader `gaps` (alpha holes), Mainland sets 0.9.
- Sketchfab batch 2 (CC-BY, assets/sketchfab2, models/glb2, credits in models/CREDITS.txt): GlbKit g_ kinds (w=1 normalized, flat strips ground planes). Skipped: forbidden (white), courtyard_palace (blob), pagoda2, city_gate (white wall).
- WorldIsles STYLE now GLB per camp; isle trees far pines. sect.gd variant_of: dorm 3-way, gate/shanmen paifang alt, hall tier2 g_estate.
- APK 205 MB. tests/r20_land_test.gd; shots tests/r20_shots.gd. v32 test updated for variants.
- Next: character variety (v78).

## v78 vc78 8.38.0 (2026-12-19, tag v78-8.38.0, apk-godot v78-8.38.0/)
- Owner: "多一些建筑，看看有没有开源的类似游戏和素材". Found: Seahill Buildings (itch, CC0, 90 Chinese GLB in 5 ages), vinish.dev Chinese Buildings (12, CC BY), 3dassets.dev Imperial China pack (63, CC0, KHR_mesh_quantization → dequantized copy in assets/cn3d_dq via local gltf-transform at /workspace/work/gtx; flat colours, not used yet), MistyLake Wuxia Inn / Teahouse (free, no redistribution, 170k–240k tris, not used), EH98 sample. Open-source xianxia games: none with reusable 3D assets.
- GlbKit: sh_<kind>_age<N> → models/seahill, vn_<name> → models/vinish_cn; merged meshes baked to models/glbkit/*.res (tools/bake_glbkit.gd; rerun after changing variants/sets); Seahill textures deduped to models/seahill_tex (md5) and remapped in bake; export excludes models/seahill/*, glb2/*.glb, vinish_cn/*.glb; new textures VRAM compressed. APK 185 MB.
- sect.gd VARIANTS for 13 kinds (age by level), hall: proc / sh_town_center / vn_palace-hall. Mainland cities: 4 vn gate towers, 2 house rings, landmarks, outskirts. Isle STYLE 6–7 each.

## v79 vc79 8.39.0 (2026-12-19, tag v79-8.39.0, apk-godot v79-8.39.0/)
- Owner said 可以 to decorating the sect with the 3dassets.dev Imperial China CC0 props. SectView.PROPS / DORM_PROPS (per-kind [model, width m, x, z in half-footprint units, yaw]) placed as Prop_* children of Building_ markers; GlbKit cz_ prefix → models/cn3d (dequantized GLBs, excluded from export, baked). Dropped the low-poly plum tree and rockery (they clashed with the realistic scene). tests/r21_props_test.gd; r20_shots prop_* close-ups. APK 185.7 MB.

## v80 vc80 8.40.0 (2026-12-19, tag v80-8.40.0, apk-godot v80-8.40.0/)
- Owner approved code-built character variety. core/char_dress.gd CharDress: pick(key,g,r) deterministic (palette 4/rank, pattern 0-3, hair style 0-3 per gender, back sword, belt jade/gourd, height 0.95-1.05); dress() sets Robe instance uniforms (+ new `pattern` in robe.gdshader) and BoneAttachment3D meshes Dress_Hair (Head), Dress_Sword (spine_03), Dress_Belt (pelvis), built with SurfaceTool on a cull_disabled copy of mat_locks (vertex alpha 0 = coloured metal/jade/silk). Female base hair already has twin buns, so female style 0 adds nothing. DiscipleAnim._paint calls CharDress.dress; char_xf scales by br.hk. Elders unchanged. tests/r22_dress_test.gd, shots tests/r22_shots.gd; r3 height tolerance 0.08.

## v81 vc81 8.41.0 (2026-12-19, tag v81-8.41.0)
- More building styles in sect.gd VARIANTS: dorm + vn_courtyard-house, vn_round-earthen-ring-house; shanmen + vn_city-gate-tower; library/chuangong + g_estate; bell + sh:watch_tower; lingguan/alchemy + vn_hexagonal-garden-pavilion; law + g_tower; mine sh:mining_camp; forge sh:siege_workshop. Rebaked glbkit. cz_ palace buildings (ceremonial_hall, gate_tower, pavilions) rejected: flat pale untextured look. g_painter/g_store/g_teahouse rejected (island bases).
- CharDress.accessorize(): elders (hair 4 = crown only, belt, pattern), map leaders (crown, jade, cloud hem); isle flyers get full dress(). r22 test extended (elder_crown, variants_baked). tests/r23_shots.gd.

## v82 vc82 8.42.0 (2026-12-19, tag v82-8.42.0)
- Lions: cz_guardian_lion_pair (blocky) removed; sf_komainu = "Lion-dog (Komainu, from Yasui-konpiragu Kyoto)" by Yu (FFT_kedar), CC BY 4.0, Sketchfab 4k GLB → weld + simplify 0.1 (~15k tris pair) + 1024 textures → models/sf/komainu_pair.glb. Credited in models/CREDITS.txt. (Dr. Lim "Chinese Guardian Lion" scan rejected: it's a head on a table.) Sketchfab downloads: API needs OAuth (session cookie rejected, curl hits WAF) → use browser session "sketchfab" pressing DOWNLOAD; file lands in /workspace/web/downloads.
- core/build_tint.gd BuildTint: per-building-id albedo multipliers by material name (roof/ridge, plaster/wall/brick, pillar/red*), cached duplicated materials; applied to GlbKit variant buildings in sect.gd.
- APK +8.8 MB.

## v83 vc83 8.43.0 (2026-12-21, tag v83-8.43.0)
- core/arch.gdshader: instance uniforms roof_tint / wall_tint / wood_tint, applied via the shader's w_roof / w_plaster / w_wood weights (only when detail_on, i.e. not on low quality).
- BuildTint.apply_inst(gi, id) sets them from the same ROOF/WALL/PILLAR palettes; sect.gd ArchGen branch uses it (StandardMaterial GlbKit meshes still use BuildTint.apply). Test r22 proc_tint.
- No new assets; APK size unchanged.

## v84 vc84 8.44.0 (2026-12-21, tag v84-8.44.0)
- Owner 2026-12-21: APK size unlimited, make it finer.
- Hair colour: mat_locks.tres instance uniform hair_tint; CharDress.HAIR_TINTS (5, weighted), pick()["hcol"], set_hair_tint (Hair + Dress_Hair/Mesh); accessorize copies Hair's tint to new bun. Elders untouched (silver).
- Komainu re-made at simplify 0.4 (~52k tris pair) + 2048 textures (8.6 MB glb). APK 212 MB (+17 MB).
- Note: Seahill (256 px) and vinish (≤512 px) textures are native size, not downscaled by us.

## v85 vc85 8.45.0 (2026-12-21, tag v85-8.45.0)
- Owner asked: bigger map; land under the floating isles should use real geography; look at code-made games on GitHub (refs in notes/geo-refs.md).
- tools/geo/build_geo.py: NOAA ETOPO1 (ERDDAP etopo180 csv, stride 2 = 2 arc-min, kept in /workspace/work/assets/dem) → 512² equidistant grid centred 113.6E 34.7N ±1300 km → models/geo/height.bin, river.bin (river influence), rivers.json. Priority-flood fill with random tie-break + flood-parent routing in flats (organic rivers), D8 on slopes, flow accumulation, river threshold 380 cells.
- core/geo.gd (Geo): height_m, river, moisture, color, zhou_km (禹贡 positions, REG order 雍冀青梁豫徐荆扬兖), rivers().
- map.gd: SIZE 220→650 (2600 km), N 260, CENTERS computed from Geo (static var), sea edge falloff, region tint inside 九州, camera target (-40,0,10).
- mainland.gd: 1 unit = 1 km, N 360, VZ 0.045, real heights, river carving, cities at real zhou positions, forest by moisture (2600). Rebaked models/mainland.
- WorldIsles.isle_layout direction from Geo (distance unchanged).
- export include_filter adds models/geo/*.bin, *.json. APK 215 MB.
- Shots via tests/r24_geo_shots.gd (PART=map|sect; sect part slow ~3 min under llvmpipe, RSS ~2.9 GB; don't run with other Godot jobs).

## v86 vc86 8.46.0 (2026-12-22, tag v86-8.46.0)
- Owner: terrain must be fine/real, buildings across terrain (taken as towns/villages following terrain; no rule change), sect must be big like novel sects (approved: main peak + satellite peaks + bridges).
- DEM: ETOPO1 1 arc-min via ERDDAP (two lat halves) → /workspace/work/assets/dem/etopo1_cn.npz. build_geo.py now takes the npz, G=1024, writes albedo.png + normal.png 4096 (ASTC high quality, .import hand-written). pip install numpy scipy pillow first (sandbox loses them).
- Geo.land_material(normal_strength): StandardMaterial albedo+normal, vertex colour multiplies (map region tints, mainland field stripes). Mainland N 400 with UV+tangents; map N 400, mist ring hides square edge; GEO_NAMES 17 山川 labels.
- Mainland villages (90 clusters, river plains) + 36 mountain temples, MultiMesh per GlbKit kind.
- core/sect_peaks.gd SectPeaks: stone pillar peaks around island 0 (inner gaps avoiding the 5 buildable peaks + outer ring of 7), halls on top, pines, SectDeco chain bridges (2). Island 0 depth_scale 1.9. SectScenery near isles moved to 185–255.
- APK 258 MB. Export took >20 min first time (4096 ASTC import); never pkill -f with a pattern that matches your own shell.

## v87 vc87 8.47.0 (2026-12-22, tag v87-8.47.0)
- Owner approved enlarging sect (rule change): GROW_R [9,4,4,4,4], extra pass drops grown tiles within 3 of another peak; main island 253->735 tiles, total 1455. Sect cam max_d 300. Head-on lane giving earlier (LANE_R 3.0, LANE_RATE 2.2) since r15 failed with new layout.

## v88 vc88 8.48.0 (2026-12-22, tag v88-8.48.0)
- Owner asked to drop the small decorative floating isles: SectScenery.ISLE_N 22 -> 0 (WorldIsles 八州 and SectPeaks kept).

## v101 (in progress 2026-12-26) owner f4d794f4
Ask: no bridges between isles; level-up choice = unlock new isle OR enlarge selected isle; own scene shows no other factions; visit others via map teleport, camera follows a disciple; each faction distinct clothes + buildings; fairy-isle feel, short undersides, varied terrain per isle, isles big enough.
Plan/done:
- [x] IslandGen: THEMES palettes (theme arg), shallow lens underside + stalactites.
- [x] sect.gd: no Bridges; WorldIsles/IsleTraffic not built in sect; SectIsleDecor rim decor per theme; SectSim.isle_theme.
- [x] SectPeaks: column -> short floating isle (depth 0.8r), no PeakBridges, extra isles r 22-28.
- [x] GROW_R others 7.
- [ ] level_up grants S.isle_pick; cmds pick_isle / grow_isle; S.xt extra tiles; UI card.
- [ ] scenes/visit.gd + FactionLook (8 factions: buildings, roof tint, robe palette, headwear); map entry 传送观摩.
- [ ] fix tests referencing sect.world_isles / bridges.

## v102 (in progress 2026-12-26) — owner 69b29780「大陆事件发展和浮岛接轨，形成完整运行的世界」
- core/mainland_life.gd (MainlandLife, child of Mainland): reads world only. Armies per W.wars (att column 40 marching src→camp 95 m before tgt city, def 24 guards at gate, 6 banners), puff on score change, war on player → march to HOME under sect; siege smoke (core/smoke.gdshader) at cities with region war; caravans between nearest city pairs (1 or 2 by pros, stop at war); villagers circling village_pts; mission flyers (sect ↔ target city / mountain, hover on stay); envoys for evq x_visit (3 flyers home city → SECT_GATE); branch halls (br) outside city gates.
- Figures: tools/bake_figures.gd → models/mainland/fig_*.res + horse_walk*.res (CPU-skinned poses, ~930 tris, vertex colour a=1 robe → INSTANCE_CUSTOM). core/figure.gdshader. Compat renderer multiplies COLOR by instance colour: MultiMesh use_colors + white instance colour required.
- core/mainland_view.gd (MainlandView in sect): 九州传闻 rumor bar for chron kinds war/ally/peace/dis/tiandao, 去看看 dives camera (bound → 1300, tilt -16); 回到宗门 button; back key leaves; main.go("dive:<r>") + world region page button 下到云海看此州.
- Tests tests/r33_life_test.gd (31 checks), shots tests/r33_shots.gd.

## v103 (2026-12-26) — owner d470ed49 + 96f1acd8: 浮岛修仙者 / 大陆凡人武者 两界互通，天道随机派 NPC 事件，每个 NPC 不同性格；云海小字标注
- core/realms.gd (Realms, runtime.realms, world.realms; only not JS_COMPAT; own RNG; state W.x.rm v1): 9 regions × 4 mortal powers (gov/wu/biao/shang, pow/fav) with heads, 12 wanderers, 16 faction cultivators (首徒/长老); 14 traits (b/g/k/a/p/c values + voice). step() every 0.5 day: travel, one _act (log, 35% to chron "npc"), knock() every ≥2.5 days with persona-weighted chance → rm_seek/challenge/tribute/beast/trade/feud/cult events (event_defs sys, body via WorldVisits.build_body → realms.build_body, choice hook "rm" → realms.apply: fav/pow/recruit as NPC with profile pers/orig). AI narration via ai.call_json when cloud 天道 ready.
- AiController npc_of/situ for realm NPCs; disciple situ uses profile pers/orig/asp. Talk list adds knocking + HOME + selected region NPCs. World page card RealmPeople (powers, people, 江湖近闻, 交谈).
- MainlandLife: travelers crowd, gate folk crowd, cloud tags (Label3D font 18, pixel 0.00045, fixed, no depth, max 14, hidden under clouds).
- Tests tests/r34_realms_test.gd (39), shots tests/r34_shots.gd.

## v104 (2026-12-26) — owner 99d12d1a "可以": 凡人势力强弱影响宗门供奉收入
- Realms.tribute_of(r)/pay_tribute(): player-owned regions pay daily stone = Σ pow × max(0,fav)% × 0.2 (war halves), capped like branch income; avg fav < -30 → unrest: no tribute, prosperity -1/day, occasional note. Paid once per day in step() (S.rm.pd, trib, trib_sum). _fav on a power head moves that power's fav by half. UI line in RealmPeople card. r34 test now 47.

## v105 (2026-12-26) — owner 2ad14b7c "可以": 九州人口
- Realms.pops() (S.rm.pop {r: 万人}, lazily init from sites/danger/pros), grow_pop() daily before tribute: +0.1% + (pros-50)/50×0.4% (×(1-pop/400) when positive), war -1.5%, disaster -0.8%; popd = yesterday delta. pop_k = clamp(pop/100, 0.4, 2) multiplies tribute and rm_seek weights. rm_beast ignore −3% pop, talisman −1%. UI line in RealmPeople; AI situ mentions region pop. r34 test 52.

## v106 (2026-12-27) — owner 182bcc6d "可以": 村镇兴衰
- Realms.settlements() S.rm.bld {r: h built, up upgraded, ru ruined}; grow_towns() daily: targets h=clamp(pop/150,0.3,1), up=clamp((pros-50)/40)*clamp(pop/120); +0.02/+0.015 per day when no war; war ru+0.06, disaster +0.02, peace -0.025 (pros>=35). Beast pop loss adds ruin. town_word() → UI "乡野" line.
- Mainland villages: 14 slots each (inner 5-9 + outer ring), per-slot MultiMesh in base/up/ruin sets (VIL_UP map, slot 0 → sh_market_age4 when up>0.7), ruin = squashed tilted charcoal override; apply_villages(st) via MainlandLife._town_state (also villager n scaled by pop_k and ruin, smoke columns ≤12). Tests r33 (+5) r34 (+4), shots tests/r35_shots.gd.

## v107 (2026-12-27) — owner 15b81b82 "全都修" (loop audit fixes)
- WorldExtended.end_landless_wars() called from WorldVisits.world_tick (not JS_COMPAT): any war with a landless non-player side ends (relation floor -30, chron). Fixes 豫州 war=1 forever.
- Realms: relief(r) (cost 300+100L stone,150 wood; ru-0.3, pros+8, pop+1.5%, fav+6, karma+1; 3-day gap), build_palace(r) (L>=4, owned, no war; costs 4000/1500/50, 7000/2500/100, 12000/4000/180; +10 rep/day/level, tribute ×(1+0.5lv), settlement targets +, pop growth +0.1%/lv); tribute overflow → rep (5:1). Commands relief/palace; UI buttons on RealmPeople card. MainlandLife._palace_state temple model outside city (sh_temple_age3..5).
- SectSim: market buys wood with spare stone (1.5:1, ≤0.5×tr_m/s) when wood < max(30% cap, next level wood cost).
- Bot playtest (10h): wars end 0, all pros ~100, palaces all lv3 by ~265 min, tribute total 5315 (was 695); after ~4.5h resources cap again (content end). 3→4 still ~70 min in bot (bot greedy upgrades eat wood).

## v108 (2026-12-27) — owner d15d3ed1 "可以" (post-ascension long line)
- SectSim 仙阶 xj 0..9 (S.xj): xj_up costs rep 10000×(t+1) + 80% of stone/wood/herb caps + 60% pill cap; each +20% caps, ascended output ×(1+0.1xj). Cmd xianjie; UI line under 举宗飞升.
- Realms 域外魔劫 (st.mj {n,t,r,str,d0}): first 8 days after ascension, then every 10–16 days on a random non-home region; daily ru+0.06, pop-1.2%, pros-3, no tribute; leaves after 8 days. suppress (pill 30+10n, stone 800+200n; chance(player_power×(1+0.15xj), 600+260n)); win rep 600+150n, pill 20+5n, karma+2. World page MojieCard.
- Save bug fixed: isle_pick/xt/grow were never saved (since v101). SaveData now writes data.gx {isle_pick, xt, grow, xj} (not JS_COMPAT).
- Bot 14h: xj 6 by 732 min (rep gate ~2h per tier), 33 魔劫 suppressed, late odds ~20–40%.

## v109 (2026-12-27) — owner 9e63276f "可以" (魔潮 visuals)
- MainlandLife v109 section: Mojie node (rift billboard core/rift.gdshader at city+190, miasma column smoke tint purple, 5 purple-fire smokes, Crowd MoMen 30 (fig walk, core/mojie_fig.gdshader), MoWolves 16 (models/mainland/mo_wolf0-3.res baked by `ONLY=wolf tools/bake_figures.gd` from models/beasts/wolf.glb Gallop), MoDragon (beast_jiao_dragon, 60 m)). Strike: Realms mj.win set on win -> 10 flyers via _upd_flyers, white flash at 0.62 of STRIKE_T 9 s, rift closes.
- smoke.gdshader gained fire_col uniform (default orange). Tests r33 +5 (43/43). Shots tests/r36_shots.gd.

## v110 (2026-12-27) — owner 2f574fd3 "测试一下 ai 的功能"
- Live test tests/ai_live2_test.gd (env FUKONG_AI_KEY/BASE/MODEL/EXTRA; via /workspace/work/relay.py 8791 → api.megaseek.dev, egress injects key; relay now HTTP/1.1 chunked — Godot HTTPRequest read 0 bytes from the HTTP/1.0 close-delimited relay).
- Fixes: offline_reply realm branch (was crash n["d"]); npc_apply realm relation → Realms._fav with daily caps; OUT["realm"]; AiSse/normalize_provider fall back to tool_calls arguments (MegaSeek sometimes answers that way); _schema_line cap match by key (delta: swallowed a: → faction.relation lacked a); norm_actions reads action name from text/title.
- Live results: 11/11 pass; latency 6–54 s per call (provider), occasional 429 "free path unavailable".

## v111 (2026-12-27) — owner d43c673b "继续" (AI live test round 2)
- tests/ai_live3_test.gd: leader peace/ally, merchant bargain + deal_exec, disciple, leader visit (m.visit), lowCost+non-stream, auto 40 days.
- Fixes: _chat serialized via _inflight (provider 429 concurrent limit; single _chat_id); retry 429 ×2 (2 s, 5 s), 502/503/504 ×1; budget day = real date (was game day → no limit at speed); offline merchant honours named good.
- MegaSeek free tier very unstable at 22:00 CST: many 504 "upstream request deadline exceeded" at 15 s and 429.

## v112 (2026-12-28) — owner ecc718d0 "全做" (approved 4 late-game items 01:43)
- Realms.MJ_KIND tian/xin/yao (m.k; first always tian, no repeat); costs/chance/rewards per kind; yao moves every 2 days (_near_region); xin drains in-sect xp 3%/day.
- Realms 分宗 st.fz {r:{lead,realm,lv,d0}}: cmds branch/branch_up, FZ_REALM 4, max 1+xj/3, branch_daily tribute 120*lv*pop_k + repair + recruit /12d; halves mojie damage, +10%/lv chance. UI on RealmPeople card. MainlandLife._fz_state (hall + 4 jade banners).
- WorldExpedition.DEEP 9 layers: exp_start(seeds, deep) deep<=xj, fare 1000k, diff ×(1+k), power ×(1+0.1xj); first clear relic (W.x.deepRelic; has_relic int-compare); exp_state/return keys only when deep (JS parity).
- MainlandLife._guest_walk: knocking + x_visit delegation walk gate→hall door (sect ground), GuestWalk crowd.
- Tests r37_late_test.gd (new gtest), r33/r34 extended, bot playtest does branch+deep (14h: xj 7, 31 mojie, 3 branches, 7 relics).

## v113 (2026-12-28) — owner a3ebf971 "点击每个有名的 NPC 显示详细信息和跟随他的视角"
- sect.npc_points()/npc_pos(key): elders (elder:<i>), MainlandLife.guest_pts (realm npc id / envoy f<i>), trav_pts (road travelers, only while mview.viewing). pick_at returns {"kind":"npc","key"}.
- SectInteract.start_follow_npc / npc_card / talk_followed; follow card reuses FollowBar (CardTalk button; roster/xp/promote hidden for npcs); auto stop when target gone.
- Test tests/r38_npc_follow_test.gd (gtest), shots tests/r38_shots.gd.

## v114 (2026-12-28) — owner 050bb038 "按照你的优化方案" (my review of owner plan v112)
- G1: Realms.pay_tribute cap = sim.res_cap("stone"); SectSim.FABAO hu/zhen (cmd fabao, needs forge; zm_until saved in gx); FZ_COST + herb; deep supplies herb 100k + pill 10k.
- G2: ach xj3 mj1 fz1 dp3 dp6 xj9 dp9 tm (SectSim._late_ach, not JS_COMPAT), GOAL_ORDER extended, S.tianmen + GameUI.show_tianmen.
- G3: SectSim.realm_gate 化神 4阶 / 渡劫 5阶 (not JS_COMPAT); disciple card hint.
- A1: AiController fast opts for npc chat (18 s, queue ≤8 s, fewer retries), breaker (_fail_streak ≥2 → 3 min trip), status_line on AI page, lastErr recorded.
- C3: GameRuntime.take_popup; G5: bot deep_stat per layer; R1: README rewritten, 36 reports/handoffs → docs/archive (dup v22 removed); build.sh comment.
- Not done (by my review): texture exclusion (glbkit materials reference glb2/3/4 textures), quality tiers, balance.json, file splits, G4.

## v115 (2026-12-28) — owner cbcdc4f9 "可以开始" (render plan part 1 + part 2 items 1, 4)
- SkyLook: SKY_KEYS/KEYS retimed, KEYS carry night "n" (one timeline); SUN_PATH + moon fixed at night-HDR moon (55°,150°), sun fades to 0 at el -1 then moon (MOON_E 0.45); night ambient 2.2→1.65, exposure ×1.12 at night; sea light_dir/col/glint lerp by night; WX_FADE 10→35; GRADE per-time saturation/contrast.
- SunShafts (core/sun_shafts.gd): 7 additive cards along light axis, golden-hour only, off on low quality.
- ContactAO (core/contact_ao.gd): alpha quad under every building (1.25× footprint) and tree; blend_mul rendered black in compat → blend_mix.
- sect_vfx aurora uses continuous night. Test tests/r39_light_test.gd (16), shots tests/r39_shots.gd.
- Not done (owner later): 4096 shadow map, reflection probe, Forward+. Model AO maps: only 17/982 materials have one (already on).

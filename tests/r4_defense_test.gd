extends SceneTree
## R4 守山实战测试：godot --headless --path . --script res://tests/r4_defense_test.gd
## 开战入口（菜单试炼 / 灵兽潮选项）、冷却、波次与妖王、点屏剑气、天雷 / 万剑归宗 / 护山阵 / 撤阵、
## 弟子出剑、阵柱放电、灵兽动作、胜负结算（对照 three.js 公式）、界面与清理。
var fails := 0
var n := 0


func ok(name: String, c: bool, info := "") -> void:
	n += 1
	if c:
		print("PASS ", name)
	else:
		fails += 1
		print("FAIL ", name, " ", info)


func _init() -> void:
	call_deferred("run")


func frames(k: int) -> void:
	for i in k:
		await process_frame


func steps(df: SectDefense, k: int) -> void:
	for i in k:
		df.step(1.0 / 30.0)


func boot(scen: String) -> Node:
	SaveData.dir = "/tmp/r4-test/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string(scen))
	rt.running = false
	main.go("sect")
	await frames(3)
	return main


func run() -> void:
	# ---- 素材 ----
	# v119：BeastKit 妖兽（Sketchfab 骨骼动画）
	var cred := FileAccess.get_file_as_string("res://models/CREDITS.txt")
	for kind in BeastKit.KINDS:
		var bk := BeastKit.make(kind, Color.WHITE)
		var ap: AnimationPlayer = bk["ap"]
		var roles_ok := ap != null
		for role in ["run", "idle", "atk", "hit", "die"]:
			var c := str(BeastKit.KINDS[kind][role])
			if c != "" and not ap.has_animation(c):
				roles_ok = false
		ok("beast_clips_" + kind, roles_ok)
		ok("beast_overlay_" + kind, not (bk["mis"] as Array).is_empty() and ((bk["mis"] as Array)[0] as MeshInstance3D).material_overlay is ShaderMaterial)
		ok("credits_" + kind, cred.contains("raid_%s.glb" % kind))
		(bk["node"] as Node).free()
	ok("beast_overlay_shader", load("res://core/beast_overlay.gdshader") is Shader)

	var main: Node = await boot("res://tests/scen/s2_full.json")
	var rt: GameRuntime = main.runtime
	var ui: GameUI = main.ui
	var sect: Node = main._cur
	var df: SectDefense = sect.defense
	ok("defense_node", df != null)
	df.paused = true

	# ---- 入口：灵兽潮事件里有「亲自坐镇守山」 ----
	var ev := {"id": "beast", "uid": 9901, "n": rt.state["disciples"].size()}
	var modes: Array = []
	for c in ui.commands.sect_event_choices(ev):
		modes.append(c["mode"])
	ok("event_choice_defend", "defend" in modes, str(modes))
	ok("event_first_unchanged", modes[0] != "defend")
	rt.sim.event_payloads.append(ev)
	var r: Dictionary = ui.execute("sect_event", {"uid": 9901, "mode": "defend"})
	ok("event_defend_ok", r.get("ok", false), str(r))
	ok("event_removed", not rt.sim.event_payloads.has(ev))
	await frames(2)
	ok("started_from_event", df.active)
	ok("hud_hidden", ui.hud == null or not ui.hud.visible)
	ok("ui_layer", df.ui_layer != null and df.ui_layer.get_child(0).get_node_or_null("Bar") != null)
	ok("waves_lvl", df.waves == (3 if int(rt.state["level"]) >= 3 else 2))
	ok("gate_formula", is_equal_approx(df.gate_max, float(ui.commands.defend_gate_max())))
	ok("second_start_blocked", not ui.commands.defend_request("event").get("ok", true))
	df.finish(false, true)
	df.close_result()
	ok("hud_back", ui.hud == null or ui.hud.visible)

	# ---- 菜单试炼 + 120 秒冷却 ----
	ui.commands.defend_last = -1e9
	r = ui.execute("defend", {"from": "menu"})
	ok("menu_ok", r.get("ok", false), str(r))
	await frames(2)
	ok("menu_started", df.active)
	var r2: Dictionary = ui.commands.defend_request("menu")
	ok("menu_cooldown", not r2.get("ok", true))

	# ---- 波次 / 灵兽 ----
	steps(df, 30)
	ok("spawned", df.beasts.size() >= 1, str(df.beasts.size()))
	var e0: Dictionary = df.beasts[0]
	ok("leap_stage0", int(e0["stage"]) == 0)
	steps(df, 45)
	ok("landed", int(e0["stage"]) == 1)
	var land_ok := true
	for e in df.beasts:
		if int(e["stage"]) == 1:
			var p: Vector3 = (e["node"] as Node3D).global_position
			if absf(p.y - sect.ground(p.x, p.z)) > 0.05:
				land_ok = false
	ok("on_ground", land_ok)
	var ap0: AnimationPlayer = e0["ap"]
	ok("beast_anim_playing", ap0.is_playing(), ap0.current_animation)
	ok("beast_material", ((e0["mis"] as Array)[0] as MeshInstance3D).material_overlay is ShaderMaterial)
	ok("beast_kind", BeastKit.KINDS.has(str(e0["kind"])))
	# v119：按宗门阶数混编，妖王按阶数换模样（只换模样）
	var lv0 := int(rt.state["level"])
	rt.state["level"] = 1
	var kinds1 := {}
	for q in 40:
		kinds1[df.pick_kind(false)] = true
	ok("kinds_lv1_wolf_only", kinds1.keys() == ["wolf"], str(kinds1.keys()))
	ok("boss_lv1_wolf", df.pick_kind(true) == "wolf")
	rt.state["level"] = 4
	var kinds4 := {}
	for q in 200:
		kinds4[df.pick_kind(false)] = true
	ok("kinds_lv4_mixed", kinds4.has("wolf") and kinds4.has("crow") and kinds4.has("golem"), str(kinds4.keys()))
	ok("boss_lv4_ape", df.pick_kind(true) == "ape")
	rt.state["level"] = 6
	ok("boss_lv6_golem", df.pick_kind(true) == "golem")
	rt.state["level"] = lv0
	ok("hp_scaled", float(e0["mh"]) >= 34.0)

	# ---- 弟子御剑 ----
	var anim: DiscipleAnim = sect.anim
	ok("anim_combat_flag", anim.combat == df)
	var fired := false
	var shoot_clip := false
	for i in 120:
		df.step(1.0 / 30.0)
		if not df.projs.is_empty():
			fired = true
		for k in anim.brains:
			var br: Dictionary = anim.brains[k]
			if br.has("shoot_t") and anim.clip_of(br) == "Spell_Simple_Shoot":
				shoot_clip = true
	ok("disciples_fire", fired)
	ok("disciple_shoot_clip", shoot_clip)

	# ---- 点屏剑气 ----
	var tgt: Dictionary = df.nearest(df.target(), 999.0)
	if not tgt.is_empty():
		var cam: Camera3D = sect.interact.cam
		var sp := cam.unproject_position((tgt["node"] as Node3D).global_position + Vector3(0, 0.5 * float(tgt["sc"]), 0))
		var hp0 := float(tgt["hp"])
		df.tap_cd = 0.0
		ok("tap_consumed", df.tap(sp))
		ok("tap_damage", float(tgt["hp"]) < hp0, "%f -> %f" % [hp0, float(tgt["hp"])])
		ok("tap_sword_drop", df.drops.size() >= 1)
		var hp1 := float(tgt["hp"])
		df.tap(sp)
		ok("tap_cooldown", is_equal_approx(float(tgt["hp"]), hp1))
	else:
		ok("tap_target", false, "no beast")

	# ---- 技能 ----
	var res: Dictionary = rt.state["res"]
	res["qi"] = 10.0
	ok("thunder_needs_qi", not df.cast("thunder"))
	res["qi"] = 500.0
	var k0 := df.kills
	var lv := int(rt.state["level"])
	ok("thunder_cast", df.cast("thunder"))
	ok("thunder_cost", is_equal_approx(float(res["qi"]), 470.0 + (df.kills - k0) * (4 + lv)), str(res["qi"]))
	ok("thunder_cd", is_equal_approx(float(df.sk_cd["thunder"]), 8.0))
	ok("thunder_again_blocked", not df.cast("thunder"))
	var decal := false
	for c in df.get_children():
		if c is Decal:
			decal = true
	ok("scorch_decal", decal)
	ok("hitstop", df._hitstop > 0.0)
	steps(df, 30)
	var q0 := float(res["qi"])
	ok("swords_cast", df.cast("swords"))
	ok("swords_cost", is_equal_approx(float(res["qi"]), q0 - 80.0), str(res["qi"]))
	steps(df, 2)
	ok("swords_fly", df.projs.size() >= 1 or df._pending.size() >= 1)
	var has_trail := false
	for p in df.projs:
		for c in (p["node"] as Node).get_children():
			if c is GPUParticles3D:
				has_trail = true
	ok("gpu_trail", has_trail or df.projs.is_empty())
	var has_arr := rt.actions.count_building("pillar") > 0 or rt.actions.count_building("shield") > 0
	df.gate_hp = df.gate_max * 0.5
	ok("array_rule", df.cast("array") == has_arr)
	if has_arr:
		ok("array_heal", is_equal_approx(df.gate_hp, df.gate_max * 0.65))
		ok("array_cd", is_equal_approx(float(df.sk_cd["array"]), 25.0))

	# ---- 打到底：赢 ----
	var stats: Dictionary = rt.state["stats"]
	var def0 := int(stats.get("def", 0))
	var stone0 := float(res["stone"])
	var guard := 0
	var saw_boss_node := false
	while df.active and guard < 12000:
		df.gate_hp = df.gate_max
		df.step(1.0 / 30.0)
		guard += 1
		for e in df.beasts:
			if e["boss"]:
				saw_boss_node = true
		if guard % 15 == 0:
			for e in df.beasts:
				if float(e["hp"]) > 0.0 and int(e["stage"]) >= 1:
					df.hurt(e, 60.0)
					break
	ok("win_finished", not df.active, "guard %d" % guard)
	ok("win_result", df.result.get("win", false), str(df.result))
	ok("boss_wave", df.boss == (int(rt.state["level"]) >= 2) and saw_boss_node == df.boss)
	ok("def_stat", int(stats.get("def", 0)) == def0 + 1)
	ok("kill_stat", int(stats.get("kill", 0)) >= df.kills and df.kills > 0)
	ok("win_stone", float(res["stone"]) > stone0)
	var L := float(rt.state["level"])
	var gard := rt.actions.count_building("beast")
	var exp_st := int(round((120.0 + 70.0 * L + df.kills * 8.0) * (1.0 + 0.25 * gard)))
	ok("win_formula", int(df.result.get("stone", 0)) == exp_st, "%d vs %d" % [int(df.result.get("stone", 0)), exp_st])
	ok("result_panel", df.ui_layer != null and df.ui_layer.get_child(0).get_node_or_null("Result") != null)
	ok("cleanup_beasts", df.beasts.is_empty() and df.projs.is_empty())
	ok("anim_combat_off", anim.combat == null)
	df.close_result()
	ok("result_closed", df.ui_layer == null)

	# ---- 失守 ----
	ui.commands.defend_last = -1e9
	ui.execute("defend", {"from": "menu"})
	await frames(2)
	steps(df, 120)
	var wood0 := float(res["wood"])
	df.gate_hp = 0.5
	guard = 0
	while df.active and guard < 4000:
		df.step(1.0 / 30.0)
		guard += 1
	ok("lose_finished", not df.active)
	ok("attack_telegraph", df.tel_count > 0, str(df.tel_count))
	ok("lose_result", not df.result.get("win", true) and not df.result.get("fled", true), str(df.result))
	ok("lose_wood", float(res["wood"]) <= wood0)
	df.close_result()

	# ---- 撤阵 ----
	ui.commands.defend_last = -1e9
	ui.execute("defend", {"from": "menu"})
	await frames(2)
	ok("flee_cast", df.cast("flee"))
	ok("flee_result", df.result.get("fled", false))
	df.close_result()
	ok("meta_cleared", not rt.get_meta("defend_active", false))

	# ---- 没有弟子不能开 ----
	var saved: Array = rt.state["disciples"]
	rt.state["disciples"] = []
	ok("no_disciples", not ui.commands.defend_request("event").get("ok", true))
	rt.state["disciples"] = saved

	print("R4 %d checks, %d fail" % [n, fails])
	if fails == 0:
		print("R4_DEFENSE_ALL_PASS")
	quit(0 if fails == 0 else 1)

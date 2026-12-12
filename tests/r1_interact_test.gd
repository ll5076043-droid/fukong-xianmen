extends SceneTree
## R1 场景交互测试：godot --headless --path . -s res://tests/r1_interact_test.gd
var main: Node
var fails := 0


func ok(name: String, c: bool, info := "") -> void:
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


func touch(idx: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = pos
	e.pressed = pressed
	root.push_input(e)


func drag(idx: int, pos: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = pos
	e.relative = rel
	root.push_input(e)


func run() -> void:
	SaveData.dir = "/tmp/r1-int/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	main = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	ok("import", rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json")))
	rt.running = false
	main.go("sect")
	await frames(4)
	var sect: Node = main._cur
	var it: SectInteract = sect.interact
	var cam: Orbit = root.get_viewport().get_camera_3d()
	ok("interact_exists", it != null and cam != null and cam.external_input)
	main.ui.close()
	await frames(2)
	var vs := root.get_viewport().get_visible_rect().size

	# ---- 1 镜头：目标值平滑逼近 ----
	cam.snap_goals()
	var d0 := cam.dist
	cam.zoom_by(0.5)
	await frames(1)
	ok("zoom_smooth_not_instant", cam.dist < d0 and cam.dist > d0 * 0.5 + 0.5, "%f" % cam.dist)
	for i in 60:
		await process_frame
	ok("zoom_converges", absf(cam.dist - cam.goal_dist()) < 0.5, "%f vs %f" % [cam.dist, cam.goal_dist()])
	ok("auto_pitch_flatter_when_near", cam.pitch > -45.0, "%f" % cam.pitch)
	# 惯性：拖动后松手还会继续滑
	var t0 := cam.goal_target()
	var c := vs * 0.5
	touch(0, c, true)
	await frames(1)
	for i in 6:
		drag(0, c + Vector2(-30 * (i + 1), 0), Vector2(-30, 0))
		await frames(1)
	touch(0, c + Vector2(-180, 0), false)
	await frames(1)
	var t1 := cam.goal_target()
	await frames(10)
	var t2 := cam.goal_target()
	ok("pan_moved", t1.distance_to(t0) > 1.0, str(t1 - t0))
	ok("pan_inertia_glides", t2.distance_to(t1) > 0.3, str(t2 - t1))
	await frames(60)
	var t3 := cam.goal_target()
	await frames(5)
	ok("inertia_decays", cam.goal_target().distance_to(t3) < 0.2)
	# 双指扭转：两指绕中点转 → yaw 变
	var y0 := cam.goal_yaw()
	touch(0, c + Vector2(-100, 0), true)
	touch(1, c + Vector2(100, 0), true)
	await frames(1)
	var ang := 0.0
	for i in 5:
		ang += 0.08
		var p0 := c + Vector2(-100, 0).rotated(ang)
		drag(0, p0, Vector2.ZERO)
		await frames(1)
	touch(0, c, false)
	touch(1, c, false)
	await frames(2)
	ok("twist_rotates", absf(cam.goal_yaw() - y0) > 8.0, "%f" % (cam.goal_yaw() - y0))

	# ---- 2 屏幕 → 地面 ----
	var hall: Dictionary = {}
	for b in rt.state["buildings"]:
		if b["type"] == "hall":
			hall = b
	cam.focus_at(sect.building_info(int(hall["id"]))["pos"], 50.0)
	await frames(90)
	var hp: Vector3 = sect.building_info(int(hall["id"]))["pos"]
	var hs := cam.unproject_position(hp + Vector3.UP * 0.3)
	var g: Vector3 = sect.screen_to_ground(hs)
	ok("screen_to_ground_hits", g != Vector3.INF and Vector2(g.x, g.z).distance_to(Vector2(hp.x, hp.z)) < 2.5, str(g) + " vs " + str(hp))
	ok("screen_to_ground_sky_miss", sect.screen_to_ground(Vector2(vs.x * 0.5, 2)) == Vector3.INF)

	# ---- 3 点建筑 → 选中光圈 + 场景菜单 ----
	it.tap(hs)
	await frames(3)
	ok("tap_selects_building", it.selected_id == int(hall["id"]), str(it.selected_id))
	ok("ring_visible", it._ring.visible)
	ok("menu_visible", it.menu.visible)
	ok("menu_no_demolish_for_hall", not (it.menu_btns["demolish"] as Button).visible)
	ok("menu_near_building", it.menu.position.distance_to(hs) < 260.0, str(it.menu.position) + " " + str(hs))
	# 点空地关菜单
	it.tap(Vector2(vs.x * 0.5, 4))
	await frames(2)
	ok("tap_empty_closes", not it.menu.visible and it.selected_id == -1)

	# ---- 4 虚影建造 ----
	rt.state["res"]["stone"] = 99999.0
	rt.state["res"]["wood"] = 99999.0
	var n0: int = rt.state["buildings"].size()
	var stone0: float = rt.state["res"]["stone"]
	main.ui.hud.pick_kind("field")
	await frames(3)
	ok("pick_kind_starts_ghost", it.mode == "place" and it._ghost != null and main.ui.placing)
	ok("sheet_closed_while_placing", not main.ui.sheet.visible)
	ok("buildbar_hidden_while_placing", not main.ui.hud.buildbar.visible)
	ok("ghost_starts_valid", it.ghost_ok, it.ghost_reason)
	ok("place_bar_visible", it.place_bar.visible)
	var tile0 := it.ghost_tile
	# 拖虚影到别处
	var gp := cam.unproject_position(it._ghost.global_position + Vector3.UP * 1.5)
	it._press(gp)
	ok("press_grabs_ghost", it._drag_ghost)
	it._drag(gp + Vector2(70, 50))
	it._release(gp + Vector2(70, 50))
	await frames(2)
	ok("drag_moves_ghost", it.ghost_tile != tile0, str(it.ghost_tile))
	# 放到大殿上应该红
	var htile := Vector2i(int(hall["x"]), int(hall["z"]))
	it._set_ghost_tile(htile)
	ok("ghost_red_on_overlap", not it.ghost_ok and it.ghost_reason == "与建筑重叠", it.ghost_reason)
	ok("confirm_blocked_when_red", not it.confirm_place())
	it._set_ghost_tile(it._nearest_ok(htile))
	ok("nearest_ok_finds_spot", it.ghost_ok, it.ghost_reason)
	it.rotate_ghost()
	ok("rotate_ghost", it.ghost_rot == 1)
	var want := it.ghost_tile
	ok("confirm_places", it.confirm_place())
	await frames(3)
	ok("building_added", rt.state["buildings"].size() == n0 + 1)
	var nb: Dictionary = rt.state["buildings"].back()
	ok("placed_at_ghost", Vector2i(nb["x"], nb["z"]) == want and int(nb["rot"]) == 1 and nb["type"] == "field")
	ok("cost_paid", rt.state["res"]["stone"] < stone0)
	ok("ghost_gone", it.mode == "" and it._ghost == null and not main.ui.placing)
	await frames(2)
	ok("undo_bar_shows", it.undo_bar.visible and main.ui.commands.undo_kind() == "place")
	# ---- 5 撤销 ----
	main.ui.execute("undo", {})
	await frames(3)
	ok("undo_removes", rt.state["buildings"].size() == n0)
	ok("undo_refunds", absf(rt.state["res"]["stone"] - stone0) < 0.01)
	ok("undo_once", main.ui.commands.undo_kind() == "")
	# 取消摆放
	it.begin_place("field")
	it.cancel_place()
	ok("cancel_place", it.mode == "" and rt.state["buildings"].size() == n0)

	# ---- 6 长按搬迁 ----
	var mv: Dictionary = {}
	for b in rt.state["buildings"]:
		if b["type"] != "hall" and int(rt.sim.B[b["type"]]["s"]) == 1:
			mv = b
			break
	var mid := int(mv["id"])
	var mp: Vector3 = sect.building_info(mid)["pos"]
	cam.focus_at(mp, 40.0)
	await frames(90)
	var ms := cam.unproject_position(mp + Vector3.UP * 0.2)
	ok("pick_building_at", sect.pick_at(ms).get("id", -1) == mid or sect.pick_at(ms).get("kind", "") == "disciple", str(sect.pick_at(ms)))
	if sect.pick_at(ms).get("kind", "") == "building":
		it.long_press(ms)
	else:
		it.begin_move(mid)
	await frames(2)
	ok("long_press_move_mode", it.mode == "move" and it.move_id == int(sect.pick_at(ms).get("id", mid)))
	mid = it.move_id
	mv = rt.actions.find_building(mid)
	ok("original_hidden", not (sect._bld_nodes[mid][0] as Node3D).visible)
	var old_t := Vector2i(mv["x"], mv["z"])
	it._set_ghost_tile(old_t)
	ok("own_spot_ok_when_moving", it.ghost_ok, it.ghost_reason)
	it._set_ghost_tile(it._nearest_ok(old_t + Vector2i(3, 0)))
	var dest := it.ghost_tile
	ok("move_confirm", it.confirm_place())
	await frames(3)
	mv = rt.actions.find_building(mid)
	ok("moved", Vector2i(mv["x"], mv["z"]) == dest, str(Vector2i(mv["x"], mv["z"])) + " " + str(dest))
	ok("moved_visible", (sect._bld_nodes[mid][0] as Node3D).visible)
	main.ui.execute("undo", {})
	await frames(2)
	mv = rt.actions.find_building(mid)
	ok("undo_move", Vector2i(mv["x"], mv["z"]) == old_t)

	# ---- 7 菜单升级 / 拆除 + 撤销拆除 ----
	it.select_building(mid)
	var lv0 := int(mv["lvl"])
	it._menu_action("upgrade")
	await frames(2)
	ok("menu_upgrade", int(rt.actions.find_building(mid)["lvl"]) == lv0 + 1)
	it.select_building(mid)
	var n1: int = rt.state["buildings"].size()
	it._menu_action("demolish")
	await frames(2)
	ok("menu_demolish", rt.state["buildings"].size() == n1 - 1)
	main.ui.execute("undo", {})
	await frames(2)
	ok("undo_demolish", rt.state["buildings"].size() == n1 and not rt.actions.find_building(mid).is_empty())
	it.select_building(mid)
	it._menu_action("detail")
	await frames(2)
	ok("menu_detail_opens_sheet", main.ui.sheet.visible and main.ui.page == "build")
	main.ui.close()

	# ---- 8 跟随弟子 ----
	var seed := -1.0
	for d in rt.state["disciples"]:
		if not d.get("away", false):
			seed = float(d["seed"])
			break
	await frames(3)
	it.start_follow(seed)
	await frames(80)
	var dp: Vector3 = sect.anim.pos_of(seed)
	ok("follow_on", it.following() and it.follow_bar.visible)
	ok("follow_tracks", Vector2(cam.target.x, cam.target.z).distance_to(Vector2(dp.x, dp.z)) < 2.5, str(cam.target) + " " + str(dp))
	# 拖动镜头取消跟随
	touch(0, c, true)
	drag(0, c + Vector2(40, 0), Vector2(40, 0))
	touch(0, c + Vector2(40, 0), false)
	await frames(2)
	ok("drag_cancels_follow", not it.following())

	# ---- 9 双击拉近 ----
	cam.focus_at(hp, 70.0)
	await frames(90)
	var hs2 := cam.unproject_position(hp)
	it._double_tap(hs2)
	await frames(90)
	ok("double_tap_zooms_in", cam.dist < 35.0, "%f" % cam.dist)
	it._double_tap(cam.unproject_position(cam.goal_target()))
	await frames(90)
	ok("double_tap_again_zooms_out", cam.dist > 50.0, "%f" % cam.dist)

	# ---- 10 换场景：钩子清掉 ----
	main.go("map")
	await frames(3)
	ok("map_no_place_hook", not main.ui.place_hook.is_valid() and not main.ui.placing)
	main.go("sect")
	await frames(3)
	ok("sect_hook_back", main.ui.place_hook.is_valid())
	print("R1_INTERACT_ALL_PASS" if fails == 0 else "R1_INTERACT_FAILED count=%d" % fails)
	quit(0 if fails == 0 else 1)
